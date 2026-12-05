import SwiftUI
import PitchLogic

/// L-630 (D-65) — the Library's stand-in for an import sheet that was put
/// away. It carries the progress of an import that keeps running, and it
/// keeps an outcome that arrived out of sight (finished, failed) on screen
/// until the human opens it — an import is never dropped silently.
///
/// The decisions and the words are PitchLogic's `ImportContinuation` (tested
/// on Linux); this view only draws them.
struct ImportBannerView: View {
    @ObservedObject var model: ImportModel
    /// Brings the import sheet back (to its progress, or to its outcome).
    let show: () -> Void

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Token.Spacing.s2) {
                // The state of the import is ONE VoiceOver stop; [Show] is
                // its own control.
                VStack(alignment: .leading, spacing: Token.Spacing.s1) {
                    headline
                    if case .running = model.importBanner {
                        ProgressView(value: model.progress?.fraction ?? 0)
                            .progressViewStyle(.linear)
                            .tint(Color.pnAccent)
                        Text(progressLine)
                            .font(Token.Fonts.numeric)
                        Text(ImportContinuationCopy.bannerRunningDetail)
                            .foregroundStyle(Color.pnTextSecondary)
                    }
                    if case .failed(let error) = model.phase {
                        Text(error.title)
                            .foregroundStyle(Color.pnTextSecondary)
                    }
                }
                .font(Token.Fonts.caption)
                .multilineTextAlignment(.leading)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(spokenLabel)

                Button(ImportContinuationCopy.showTitle, action: show)
                    .font(Token.Fonts.caption)
                    .fontWeight(.semibold)
                    .accessibilityHint(ImportContinuationCopy.showHint)
            }
            .listRowBackground(Color.pnSurfaceElevated)
        }
    }

    // MARK: - Pieces

    private var headline: some View {
        let banner = model.importBanner
        return Label {
            Text(ImportContinuationCopy.bannerTitle(banner))
                .font(Token.Fonts.body)
                .fontWeight(.semibold)
        } icon: {
            Image(systemName: iconName(banner))
                .font(.title3)
                .foregroundStyle(iconTint(banner))
                .accessibilityHidden(true)
        }
    }

    private func iconName(_ banner: ImportContinuation.Banner) -> String {
        switch banner {
        case .none, .running: return "square.and.arrow.down"
        case .finished: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private func iconTint(_ banner: ImportContinuation.Banner) -> Color {
        switch banner {
        case .none, .running: return Color.pnAccent
        case .finished: return Color.inTune
        case .failed: return Color.octaveWarn
        }
    }

    /// The percent is the engine's own progress — this view measures nothing.
    private var progressLine: String {
        ImportContinuationCopy.bannerProgress(
            percent: Int((model.progress?.fraction ?? 0) * 100),
            stage: (model.progress?.stage ?? .decoding).displayTitle)
    }

    private var spokenLabel: String {
        let banner = model.importBanner
        var parts = [ImportContinuationCopy.bannerTitle(banner)]
        if case .running = banner {
            parts.append(progressLine)
            parts.append(ImportContinuationCopy.bannerRunningDetail)
        }
        if case .failed(let error) = model.phase {
            parts.append(error.title)
        }
        return parts.joined(separator: ". ")
    }
}

// MARK: - ImportModel in PitchLogic's terms (L-630)

extension ImportModel {

    /// The import's phase in the platform-neutral terms the banner rule
    /// speaks. Running and cancelling are both "alive".
    var continuationOutcome: ImportContinuation.Outcome {
        switch phase {
        case .running, .cancelling: return .running
        case .completed: return .finished
        case .failed: return .failed
        case .idle, .setup: return .gone
        }
    }

    /// What the Library says while the import sheet is put away (D-65).
    var importBanner: ImportContinuation.Banner {
        ImportContinuation.banner(
            outcome: continuationOutcome,
            title: setupTitle,
            hidden: isImportHidden)
    }
}
