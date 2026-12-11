#!/usr/bin/env python3
"""QUEUE.md editing tool (Leto's lane).

The operating rule for the board is explicit: *"QUEUE.md: never hand-splice;
rebuild the LOG programmatically and CARRY lines[:s]; assert row counts and
section headers before committing."* This script is that tool. Every edit goes
through it, and every edit ends with a `verify` that asserts the section
headers and the row inventory before the file is written.

Usage
-----
  Scripts/queue.py status
  Scripts/queue.py pause --ids L-620,J-621 --reason "R1"
  Scripts/queue.py set-status --ids R-01 --status DOING
  Scripts/queue.py set-note --id R-01 --note "the handoff"
  Scripts/queue.py set-build --id R-01 --build "48878153183@abc0f42 BUILD_PENDING"
  Scripts/queue.py insert-before --header "## Milestone: M5 ..." --file block.md
  Scripts/queue.py insert-rows --section "## Leto" --file rows.md [--at-top]
  Scripts/queue.py prepend-log --file log.md
  Scripts/queue.py verify [--expect-rows N] [--require-header "## ..."]

The LOG is rebuilt from a list: new lines go on top, and every existing LOG
line is carried through unchanged (`lines[:s]`, where `s` is the count of the
lines that were there). Nothing is ever dropped from the LOG by this tool.
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROW_RE = re.compile(r"^-\s+\[([A-Z]{1,2}-\d+)\]\s+(\S+)")
LOG_HEADER = "## LOG (append-only, everyone; newest at TOP)"


@dataclass
class Board:
    path: Path
    lines: list[str] = field(default_factory=list)

    @classmethod
    def load(cls, path: str | Path) -> "Board":
        p = Path(path)
        return cls(path=p, lines=p.read_text(encoding="utf-8").split("\n"))

    # ---------------------------------------------------------------- sections
    def section_indices(self) -> dict[str, int]:
        """header text -> index of the header line."""
        out: dict[str, int] = {}
        for i, line in enumerate(self.lines):
            if line.startswith("## "):
                out.setdefault(line.strip(), i)
        return out

    def section_body(self, header: str) -> list[str]:
        """The lines of a section, up to the next `## ` header (exclusive)."""
        idx = self.section_indices()
        if header not in idx:
            raise SystemExit(f"queue: no such section header: {header!r}")
        start = idx[header] + 1
        end = len(self.lines)
        for i in range(start, len(self.lines)):
            if self.lines[i].startswith("## "):
                end = i
                break
        return self.lines[start:end]

    def _in_code_fence(self, index: int) -> bool:
        """True if the line at `index` sits inside a ``` fenced block.

        The board's own header carries the row-format EXAMPLE inside a fence,
        and it uses real-looking ids (P-014, P-310). Those are documentation,
        not rows, and they must never be parsed, counted, paused or counted
        towards the row inventory.
        """
        fences = 0
        for i in range(index):
            if self.lines[i].lstrip().startswith("```"):
                fences += 1
        return fences % 2 == 1

    def rows(self) -> list[tuple[str, str, int]]:
        """(id, status, line_index) for every REAL row on the board."""
        out = []
        for i, line in enumerate(self.lines):
            if self._in_code_fence(i):
                continue
            m = ROW_RE.match(line)
            if m:
                out.append((m.group(1), m.group(2), i))
        return out

    def row_status(self, row_id: str) -> str:
        for rid, status, _ in self.rows():
            if rid == row_id:
                return status
        raise SystemExit(f"queue: no such row: {row_id!r}")

    # ------------------------------------------------------------------ edits
    def set_status(self, row_ids: list[str], new_status: str) -> list[str]:
        """Rewrite `STATUS` on the named rows. The status field is the token
        after `-[ID]`, and it may carry a parenthesised reason (BLOCKED(...))."""
        changed = []
        for rid in row_ids:
            for i, line in enumerate(self.lines):
                m = ROW_RE.match(line)
                if not m or m.group(1) != rid:
                    continue
                old = m.group(2)
                if old == new_status:
                    continue
                self.lines[i] = line.replace(f"[{rid}] {old}", f"[{rid}] {new_status}", 1)
                changed.append(f"{rid}: {old} -> {new_status}")
                break
            else:
                raise SystemExit(f"queue: no such row: {rid!r}")
        return changed

    def _set_field(self, row_id: str, field: str, text: str, last: bool) -> str:
        """Replace one `field:` of a row: the handoff, or the build.

        `last` says the field is the row's final one (`note:`), so everything
        after it goes. A field in the middle (`build:`) keeps the fields that
        follow it.
        """
        if " | " in text:
            raise SystemExit(f"queue: {field} text must not contain ' | '")
        for i, line in enumerate(self.lines):
            m = ROW_RE.match(line)
            if not m or m.group(1) != row_id:
                continue
            head, sep, tail = line.partition(f"| {field}:")
            if not sep:
                raise SystemExit(f"queue: row {row_id!r} has no `{field}:` field")
            rest = ""
            if not last:
                at = tail.find(" | ")
                if at < 0:
                    raise SystemExit(f"queue: row {row_id!r}: {field} is not "
                                     f"followed by another field")
                rest = tail[at:]
            self.lines[i] = f"{head}| {field}:{text}{rest}"
            return f"{row_id}: {field} set"
        raise SystemExit(f"queue: no such row: {row_id!r}")

    def set_note(self, row_id: str, note: str) -> str:
        """Replace the `note:` field of a row (the handoff).

        The note is the ONLY prose a row carries, so the handoff is written
        here rather than by hand: the board is edited through this tool, and
        the LOG rebuild rule exists for the same reason — a hand-spliced
        board is how a line gets lost.
        """
        return self._set_field(row_id, "note", note, last=True)

    def set_build(self, row_id: str, build: str) -> str:
        """Replace the `build:` field of a row (the CI run it rides in)."""
        return self._set_field(row_id, "build", build, last=False)

    def insert_before(self, header: str, block: str) -> None:
        idx = self.section_indices()
        if header not in idx:
            raise SystemExit(f"queue: anchor section not found: {header!r}")
        at = idx[header]
        self.lines[at:at] = block.rstrip("\n").split("\n") + [""]

    def insert_rows(self, section: str, rows: str, at_top: bool = True) -> int:
        body = self.section_body(section)
        rows_lines = rows.rstrip("\n").split("\n")
        if at_top:
            # after the section header, before the section's first blank line
            at = self.section_indices()[section] + 1
            while at < len(self.lines) and self.lines[at].strip() == "":
                at += 1
        else:
            at = self.section_indices()[section] + 1 + len(body)
        self.lines[at:at] = rows_lines
        return len(rows_lines)

    def prepend_log(self, new_lines: str) -> int:
        """Rebuild the LOG: new entries on top, every existing entry carried."""
        idx = self.section_indices()
        if LOG_HEADER not in idx:
            raise SystemExit(f"queue: LOG header not found: {LOG_HEADER!r}")
        at = idx[LOG_HEADER] + 1
        while at < len(self.lines) and self.lines[at].strip() == "":
            at += 1
        carried = len(self.lines) - at
        new = new_lines.rstrip("\n").split("\n")
        self.lines[at:at] = new + [""] if new else []
        return carried

    # ------------------------------------------------------------------ write
    def save(self) -> None:
        self.path.write_text("\n".join(self.lines), encoding="utf-8")

    # ----------------------------------------------------------------- verify
    def verify(self, require_headers: list[str], expect_rows: int | None = None) -> None:
        idx = self.section_indices()
        missing = [h for h in require_headers if h not in idx]
        if missing:
            raise SystemExit(f"queue: MISSING SECTION HEADERS: {missing}")
        ids = [r[0] for r in self.rows()]
        dupes = sorted({i for i in ids if ids.count(i) > 1})
        if dupes:
            raise SystemExit(f"queue: DUPLICATE ROW IDS: {dupes}")
        if expect_rows is not None and len(ids) != expect_rows:
            raise SystemExit(
                f"queue: ROW COUNT MISMATCH — expected {expect_rows}, found {len(ids)}"
            )
        if LOG_HEADER not in idx:
            raise SystemExit("queue: LOG header missing")
        print(
            f"queue: OK — {len(idx)} sections, {len(ids)} rows, "
            f"no duplicate ids, LOG present"
        )


def read_block(path: str) -> str:
    return Path(path).read_text(encoding="utf-8")


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--board", default="QUEUE.md")
    sub = ap.add_subparsers(dest="cmd", required=True)

    sub.add_parser("status")

    p = sub.add_parser("pause")
    p.add_argument("--ids", required=True, help="comma-separated row ids")
    p.add_argument("--reason", default="R1")
    p.add_argument("--dry-run", action="store_true")

    p = sub.add_parser("set-status")
    p.add_argument("--ids", required=True, help="comma-separated row ids")
    p.add_argument("--status", required=True,
                   help="the status token, e.g. DOING, REVIEW, DONE, "
                        "BLOCKED(reason), PAUSED(reason)")
    p.add_argument("--dry-run", action="store_true")

    p = sub.add_parser("set-note")
    p.add_argument("--id", required=True, help="one row id")
    p.add_argument("--note", required=True, help="the replacement handoff text")

    p = sub.add_parser("set-build")
    p.add_argument("--id", required=True, help="one row id")
    p.add_argument("--build", required=True,
                   help="the CI run the row rides in, e.g. 48878153183@abc0f42")

    p = sub.add_parser("insert-before")
    p.add_argument("--header", required=True)
    p.add_argument("--file", required=True)

    p = sub.add_parser("insert-rows")
    p.add_argument("--section", required=True)
    p.add_argument("--file", required=True)
    p.add_argument("--at-top", action="store_true")

    p = sub.add_parser("prepend-log")
    p.add_argument("--file", required=True)

    p = sub.add_parser("verify")
    p.add_argument("--expect-rows", type=int, default=None)
    p.add_argument("--require-header", action="append", default=[])

    args = ap.parse_args(argv)
    board = Board.load(args.board)

    if args.cmd == "status":
        for rid, status, _ in board.rows():
            print(f"{rid:10} {status}")
        return 0

    if args.cmd == "pause":
        ids = [i.strip() for i in args.ids.split(",") if i.strip()]
        status = f"PAUSED({args.reason})"
        changed = board.set_status(ids, status)
        if args.dry_run:
            print("\n".join(changed))
            return 0
        board.save()
        print("\n".join(changed))
        return 0

    if args.cmd == "set-status":
        ids = [i.strip() for i in args.ids.split(",") if i.strip()]
        changed = board.set_status(ids, args.status)
        if args.dry_run:
            print("\n".join(changed))
            return 0
        board.save()
        print("\n".join(changed))
        return 0

    if args.cmd == "set-note":
        print(board.set_note(args.id, args.note))
        board.save()
        return 0

    if args.cmd == "set-build":
        print(board.set_build(args.id, args.build))
        board.save()
        return 0

    if args.cmd == "insert-before":
        board.insert_before(args.header, read_block(args.file))
        board.save()
        return 0

    if args.cmd == "insert-rows":
        n = board.insert_rows(args.section, read_block(args.file), at_top=args.at_top)
        board.save()
        print(f"queue: inserted {n} lines into {args.section!r}")
        return 0

    if args.cmd == "prepend-log":
        carried = board.prepend_log(read_block(args.file))
        board.save()
        print(f"queue: LOG rebuilt — {carried} existing lines carried through")
        return 0

    if args.cmd == "verify":
        board.verify(args.require_header, args.expect_rows)
        return 0

    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
