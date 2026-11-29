import SwiftUI

/// What the app found when checking for a newer version.
public struct UpdatePrompt: Equatable, Identifiable, Sendable {
    public var id: String { "\(version)-\(isForced)-\(isDevTest)" }
    public var version: String
    public var destinationURL: URL
    public var isForced: Bool
    /// True only when opened from the Dev section in Settings, so the
    /// developer can dismiss a force-update preview without force-quitting.
    public var isDevTest: Bool

    public init(version: String, destinationURL: URL, isForced: Bool, isDevTest: Bool = false) {
        self.version = version
        self.destinationURL = destinationURL
        self.isForced = isForced
        self.isDevTest = isDevTest
    }
}

/// Sheet shown when a newer version of NestZone is available.
///
/// When `prompt.isForced` is true, swipe-to-dismiss is disabled and no "Later"
/// button is offered. Tapping Update opens TestFlight (for TestFlight installs)
/// or the App Store (for App Store installs).
struct UpdateAvailableSheet: View {
    let prompt: UpdatePrompt
    let onUpdate: () -> Void
    let onDismiss: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            Spacer(minLength: 12)

            ZStack {
                Circle()
                    .fill(theme.accent.opacity(0.16))
                    .frame(width: 96, height: 96)
                Image(systemName: prompt.isForced ? "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90" : "arrow.down.app.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.accentText)
            }
            .glassEffect(.regular.tint(theme.accent.opacity(0.14)), in: .circle)

            VStack(spacing: 8) {
                Text(prompt.isForced ? L10n.updateForceTitle : L10n.updateAvailableTitle)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                Text(prompt.isForced ? L10n.updateForceMessage(prompt.version) : L10n.updateAvailableMessage(prompt.version))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 12)

            VStack(spacing: 10) {
                PrimaryButton(
                    ReleaseCheck.isTestFlight ? L10n.updateOpenTestFlight : L10n.updateOpenAppStore,
                    symbol: "arrow.up.forward.app.fill",
                    action: onUpdate
                )

                if !prompt.isForced {
                    Button(action: onDismiss) {
                        Text(L10n.updateLater)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondaryText)
                            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.pressable)
                } else if prompt.isDevTest {
                    Button(action: onDismiss) {
                        Text(L10n.settingsDevDismissPreview)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondaryText)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .padding(Metrics.screenPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Backdrop(tint: theme.accent))
        .presentationDetents([.medium])
        .presentationDragIndicator(prompt.isForced ? .hidden : .visible)
        .interactiveDismissDisabled(prompt.isForced)
    }
}
