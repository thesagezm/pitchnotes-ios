import SwiftUI
import PitchLogic

// LongOperationProgressView (L-618) — the ONE progress affordance every long
// operation in the app renders.
//
// THE HUMAN'S RULE (item 9): "a proces that takes some time should show the
// progress indicator whether download, import, processing etc". Every screen
// that runs a long operation renders THIS view over `LongOperationProgress`
// (PitchLogic) — so no screen can invent its own spinner, forget the
// disabled-while-running rule, or draw a bar that jumps backwards.
//
// DETERMINATE vs INDETERMINATE (the honesty rule): an operation that reports
// a fraction gets the linear bar; an operation that cannot say how far along
// it is gets the SPINNER — never a bar frozen at 0%, which reads as "stuck"
// when the truth is "working, no number yet".
struct LongOperationProgressView: View {

    /// The running operation's state (PitchLogic's `LongOperationProgress`).
    let progress: LongOperationProgress

    var body: some View {
        VStack(alignment: .leading, spacing: Token.Spacing.s1) {
            bar
            HStack(alignment: .firstTextBaseline, spacing: Token.Spacing.s2) {
                Text(progress.title)
                    .font(Token.Fonts.caption)
                    .fontWeight(.semibold)
                Spacer()
                if let fraction = progress.fraction {
                    Text(LongOperationCopy.percent(fraction))
                        .font(Token.Fonts.numeric)
                        .foregroundStyle(Color.pnTextSecondary)
                }
            }
            if let detail = progress.detail {
                Text(detail)
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
        }
        .padding(.vertical, Token.Spacing.s1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(progress.title)
        .accessibilityValue(progress.fraction.map { LongOperationCopy.percent($0) }
                            ?? "in progress")
    }

    @ViewBuilder
    private var bar: some View {
        if let fraction = progress.fraction {
            ProgressView(value: fraction)
                .progressViewStyle(.linear)
                .tint(Color.pnAccent)
        } else {
            // Indeterminate: the honest spinner (a bar frozen at 0% would
            // read as "stuck", which is a different claim).
            ProgressView()
        }
    }
}
