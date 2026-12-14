#!/usr/bin/env python3
"""Export dettato's transcriber to ONNX (CPU) and prove the parity against PyTorch.

This is the R-07 spike. Upstream: github.com/kobimusic/dettato (Apache-2.0 CODE,
TIER B WEIGHTS per D-45). The upstream checkout is imported, NOT copied: the
export re-implements the three pieces of the forward pass that PyTorch's ONNX
exporter cannot express (the banded pitch mix, the axial attention, the GRU's
bfloat16 branch) with ONNX-friendly equivalents, and the graph starts AFTER
the HCQT front end (torch.stft has no ONNX equivalent), so the front end and
the peak picker are ported natively instead.

Usage:
    python export_dettato_onnx.py --dettato-src /path/to/dettato/src \
        --audio /path/to/16k-or-any.wav --out /path/to/dettato-transcriber.onnx \
        --record /path/to/record.json
"""
from __future__ import annotations

import argparse
import json
import math
import os
import pathlib
import sys
import time


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dettato-src", required=True, help="path to the upstream src/ (contains dettato/)")
    ap.add_argument("--audio", help="a wav to run the parity on (any rate; resampled to 16 kHz)")
    ap.add_argument("--out", required=True, help="where to write the .onnx")
    ap.add_argument("--record", help="where to write the JSON record")
    ap.add_argument("--opset", type=int, default=17)
    ap.add_argument("--seconds", type=float, default=8.0, help="how much audio to feed (one window)")
    ap.add_argument("--skip-ort", action="store_true")
    args = ap.parse_args()

    sys.path.insert(0, str(pathlib.Path(args.dettato_src).parent))
    import numpy as np
    import torch

    from dettato import hub
    from dettato.transcriber.frontend import HCQT, N_KEYS, SR
    from dettato.transcriber.model import AxialAttn, LaneGRU, LaneNet, PitchMix

    # ------------------------------------------------------------------ export-friendly forward passes
    def pitchmix_forward(self, x):
        """The same maths as upstream's einsum, expressed as matmuls ONNX can hold.

        upstream: y[b,c,t,i] = sum_j W[c,i,j] x[b,c,t,j], W[c,i,j] = sum_k taps[c,k] S[k,i,j]
        """
        K, P, _ = self.S.shape
        C = self.taps.shape[0]
        W = (self.taps.to(x.dtype) @ self.S.to(x.dtype).reshape(K, P * P)).reshape(C, P, P)
        B, _, T, _ = x.shape
        x2 = x.permute(1, 3, 0, 2).reshape(C, P, B * T)          # C, P_in, B*T
        y = torch.bmm(W, x2).reshape(C, P, B, T)                   # C, P_out, B, T
        return y.permute(2, 0, 3, 1)                              # B, C, T, P

    def attn_forward(self, x):
        """scaled_dot_product_attention, written out (ONNX has no SDPA op that ORT takes for this pattern)."""
        B, C, T, P = x.shape
        if self.axis == "time":
            s = x.permute(0, 3, 2, 1).reshape(B * P, T, C)
        else:
            s = x.permute(0, 2, 3, 1).reshape(B * T, P, C)
        h = self.ln(s)
        N, L, _ = h.shape
        qkv = self.qkv(h).view(N, L, 3, self.heads, C // self.heads).permute(2, 0, 3, 1, 4)
        q, k, v = qkv[0], qkv[1], qkv[2]
        mask = None
        if self.axis == "time":
            q, k = self.rope(q), self.rope(k)
        else:
            mask = self.rel_bias[:, self.rel_idx[:L, :L]].to(q.dtype)[None]
        att = (q @ k.transpose(-1, -2)) * (1.0 / math.sqrt(q.shape[-1]))
        if mask is not None:
            att = att + mask
        a = torch.softmax(att, dim=-1)
        a = a @ v                                                   # (N, H, L, D), as SDPA returns
        o = self.out(a.transpose(1, 2).reshape(N, L, C)) * self.gamma
        if self.axis == "time":
            o = o.view(B, P, T, C).permute(0, 3, 2, 1)
        else:
            o = o.view(B, T, P, C).permute(0, 3, 1, 2)
        return x + o

    def gru_forward(self, x):
        """The CPU branch of upstream's GRU (the bfloat16 branch is CUDA-only)."""
        B, C, T, P = x.shape
        s = x.permute(0, 3, 2, 1).reshape(B * P, T, C)
        h, _ = self.gru(self.ln(s).float())
        o = self.out(h.to(s.dtype))
        return x + o.view(B, P, T, C).permute(0, 3, 2, 1)

    PitchMix.forward = pitchmix_forward
    AxialAttn.forward = attn_forward
    LaneGRU.forward = gru_forward

    class SpecToHeads(torch.nn.Module):
        """The network from the HCQT output to the six head maps (the front end is excluded)."""

        def __init__(self, net: LaneNet):
            super().__init__()
            self.net = net

        def forward(self, spec):
            net = self.net
            h = net.stem(spec)
            if net.n_lanes < h.shape[3]:
                h = h[:, :, :, :net.n_lanes]
            skip, T = h, h.shape[2]
            h = net.down(h)
            for layer in net.layers:
                h = layer(h)
            h = net.up_norm(h.repeat_interleave(2, dim=2)[:, :, :T] + skip)
            for layer in net.refine:
                h = layer(h)
            h = h[:, :, :, :N_KEYS]
            o = net.head(h)
            return {n: o[:, i] for i, n in enumerate(net.head_names)}

    # ------------------------------------------------------------------ the model
    cfg = hub.load_config("transcriber")
    net = LaneNet(**cfg["model"])
    net.load_state_dict(hub.load_state("transcriber"))
    net.eval()

    # ------------------------------------------------------------------ the input
    front = HCQT(n_fft=cfg["model"]["n_fft"], harmonics=cfg["model"]["harmonics"],
                 extra_nffts=cfg["model"]["extra_nffts"]).eval()
    rec = {"opset": args.opset, "torch": torch.__version__}

    spec = None
    if args.audio:
        from dettato.audio import load as load_audio
        audio = load_audio(args.audio).at(SR)
        n = int(args.seconds * SR)
        audio = audio[:n]
        if len(audio) < n:
            audio = np.pad(audio, (0, n - len(audio)))
        with torch.no_grad():
            spec = front(torch.from_numpy(audio)[None])
        rec["audio"] = {"path": str(args.audio), "seconds": args.seconds,
                        "samples_16k": int(n), "spec_shape": list(spec.shape)}
    else:
        # a synthetic spec of the right shape, for a shape-only export check
        spec = torch.zeros(1, front.n_channels, 800, 288)
        rec["audio"] = None

    model = SpecToHeads(net).eval()

    # ------------------------------------------------------------------ the torch reference
    with torch.no_grad():
        t0 = time.time()
        ref = model(spec)
        rec["torch_seconds"] = round(time.time() - t0, 3)

    # ------------------------------------------------------------------ the export
    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    names = list(ref.keys())
    torch.set_num_threads(max(1, min(4, os.cpu_count() or 1)))
    # no_grad: the legacy exporter otherwise keeps the whole autograd graph of the
    # traced window alive (the attention matrices alone are >100 MB each), and this
    # box has ~1.3 GB free while the human's own build runs.
    with torch.no_grad():
        torch.onnx.export(
            model,
            (spec,),
            str(out),
            input_names=["spec"],
            output_names=names,
            opset_version=args.opset,
            do_constant_folding=True,
            dynamo=False,
        )
    rec["onnx_bytes"] = out.stat().st_size

    import onnx
    m = onnx.load(str(out))
    onnx.checker.check_model(m)
    rec["onnx_nodes"] = len(m.graph.node)
    rec["onnx_opset"] = [{"domain": o.domain, "version": o.version} for o in m.opset_import]
    rec["onnx_ops_used"] = sorted({n.op_type for n in m.graph.node})

    # ------------------------------------------------------------------ the ORT parity
    if not args.skip_ort and args.audio:
        import onnxruntime as ort

        so = ort.SessionOptions()
        so.intra_op_num_threads = 4
        so.log_severity_level = 3
        sess = ort.InferenceSession(str(out), so, providers=["CPUExecutionProvider"])
        feeds = {"spec": spec.numpy()}
        t0 = time.time()
        got = sess.run(None, feeds)
        rec["ort_seconds"] = round(time.time() - t0, 3)
        rec["ort_provider"] = sess.get_providers()
        per = {}
        worst = 0.0
        for name, g in zip(names, got):
            r = ref[name].numpy()
            d = np.abs(r - g)
            scale = float(np.abs(r).max()) or 1.0
            per[name] = {
                "max_abs_diff": float(d.max()),
                "mean_abs_diff": float(d.mean()),
                "max_rel_diff": float(d.max() / scale),
                "ref_max": scale,
            }
            worst = max(worst, per[name]["max_rel_diff"])
        rec["per_head"] = per
        rec["worst_max_rel_diff"] = worst
        rec["parity_pass"] = bool(worst < 1e-3)

    if args.record:
        pathlib.Path(args.record).write_text(json.dumps(rec, indent=2))
    print(json.dumps({k: v for k, v in rec.items() if k != "per_head"}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
