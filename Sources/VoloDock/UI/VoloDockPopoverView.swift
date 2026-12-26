import SwiftUI

struct VoloDockPopoverView: View {
    @ObservedObject var viewModel: MixerViewModel
    let onReplayIntro: () -> Void

    private var theme: VoloTheme {
        VoloTheme(isDark: viewModel.isDarkMode)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            headerBar

            Rectangle()
                .fill(theme.divider)
                .frame(height: 0.5)

            // Scrollable Body
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 10) {
                    // 1. Current Output Card + Expandable Sync Listening Drawer
                    OutputSectionView(viewModel: viewModel, theme: theme)

                    // 2. Master Output Card
                    masterOutputCard

                    // Permission Banner if CoreAudio Process Tap requires System Audio Recording permission
                    if viewModel.permissionDenied {
                        permissionBanner
                    }

                    // 3. Active Apps Section Header
                    HStack {
                        Text("ACTIVE APPS")
                            .font(.system(size: 10.5, weight: .semibold))
                            .tracking(0.6)
                            .foregroundColor(theme.textSecondary)
                        Spacer()
                        Text("Double-click slider for 100%")
                            .font(.system(size: 9.8))
                            .foregroundColor(theme.textTertiary)
                    }
                    .padding(.horizontal, 2)
                    .padding(.top, 2)

                    if viewModel.apps.isEmpty {
                        emptyAppsCard
                    } else {
                        VStack(spacing: 8) {
                            ForEach(viewModel.apps) { app in
                                let isSoloed = viewModel.soloedAppID == app.id
                                let isSilenced = viewModel.soloedAppID != nil && !isSoloed
                                AppMixerCardView(
                                    app: app,
                                    isSoloed: isSoloed,
                                    isSilenced: isSilenced,
                                    effectiveGain: viewModel.effectiveGain(for: app),
                                    devices: viewModel.devices,
                                    syncCount: viewModel.activeSyncCount,
                                    theme: theme,
                                    onVolumeChange: { vol in
                                        viewModel.setAppVolume(id: app.id, volume: vol)
                                    },
                                    onToggleMute: {
                                        viewModel.toggleAppMute(id: app.id)
                                    },
                                    onToggleSolo: {
                                        viewModel.toggleAppSolo(id: app.id)
                                    },
                                    onRouteDevice: { uid in
                                        viewModel.routeApp(id: app.id, to: uid)
                                    }
                                )
                            }
                        }
                    }
                }
                .padding(12)
            }
            .frame(maxHeight: 520)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 0.5)

            // Footer
            footerBar
        }
        .frame(width: 372)
        .background(VisualEffectBackground(material: .popover, blendingMode: .behindWindow))
        .background(theme.popoverBg)
        .environment(\.colorScheme, viewModel.isDarkMode ? .dark : .light)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 6) {
            VoloDockMiniIcon()
                .frame(width: 20, height: 20)

            Text("VoloDock")
                .font(.system(size: 14, weight: .bold))
                .tracking(-0.2)
                .foregroundColor(theme.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Text("Zero-Driver")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundColor(theme.textSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 2)
                .background(theme.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 5))

            if viewModel.isDuckingActive {
                Text("Auto-Ducking")
                    .font(.system(size: 9.2, weight: .semibold))
                    .foregroundColor(theme.orange)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 2)
                    .background(theme.orangeSoft)
                    .clipShape(Capsule())
            }

            Spacer()

            // Auto-Ducking Quick Toggle
            Button {
                viewModel.toggleAutoDucking()
            } label: {
                Image(systemName: viewModel.autoDuckingEnabled ? "waveform.badge.mic" : "mic.slash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(viewModel.autoDuckingEnabled ? theme.green : theme.textTertiary)
                    .frame(width: 24, height: 24)
                    .background(viewModel.autoDuckingEnabled ? theme.greenSoft : theme.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .help(viewModel.autoDuckingEnabled ? "Auto-Ducking ON (click to disable)" : "Auto-Ducking OFF (click to enable)")

            // Replay Opening Animation
            Button(action: onReplayIntro) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(theme.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .help("Replay VoloDock Opening Animation")

            // Theme Toggle
            Button {
                viewModel.isDarkMode.toggle()
            } label: {
                Image(systemName: viewModel.isDarkMode ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(theme.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .help(viewModel.isDarkMode ? "Switch to Light Mode" : "Switch to Dark Mode")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Master Output

    private var masterOutputCard: some View {
        VStack(spacing: 7) {
            HStack {
                Text("MASTER OUTPUT")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundColor(theme.textSecondary)
                Spacer()
                Button {
                    viewModel.toggleMasterMute()
                } label: {
                    Text(viewModel.masterMuted ? "Muted" : "\(Int((viewModel.masterVolume * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundColor(viewModel.masterMuted ? theme.red : theme.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Click to toggle Master Mute")
            }

            ControlCenterSlider(
                value: viewModel.masterVolume,
                effectiveDisplayValue: viewModel.masterVolume,
                maxValue: 1.0,
                isMuted: viewModel.masterMuted,
                isSilenced: false,
                peakLevel: 0,
                rightCaption: viewModel.masterMuted ? "Muted" : "Output",
                showMidpointTick: false,
                theme: theme,
                onChange: { vol in
                    viewModel.setMasterVolume(vol)
                }
            )
        }
        .padding(10)
        .background(theme.cardBg)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.cardBorder, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Permission Banner & Empty State

    private var permissionBanner: some View {
        HStack(spacing: 9) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 14))
                .foregroundColor(theme.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Allow System Audio Recording")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
                Text("Required by macOS for zero-driver per-app volume taps.")
                    .font(.system(size: 9.8))
                    .foregroundColor(theme.textSecondary)
            }

            Spacer()

            Button("Open") {
                viewModel.openAudioRecordingSettings()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)
            .tint(theme.orange)
        }
        .padding(10)
        .background(theme.orangeSoft)
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(theme.orange.opacity(0.35), lineWidth: 0.6)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private var emptyAppsCard: some View {
        VStack(spacing: 8) {
            Image(systemName: viewModel.isSoundCheckPlaying ? "waveform" : "speaker.wave.2")
                .font(.system(size: 20))
                .foregroundColor(viewModel.isSoundCheckPlaying ? theme.accent : theme.textTertiary)

            Text(viewModel.isSoundCheckPlaying ? "Playing Sound Check" : "No apps playing audio")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(theme.textPrimary)

            Text("Play music, video, or a call in any app and it will appear here automatically.")
                .font(.system(size: 10.5))
                .foregroundColor(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)

            Button {
                viewModel.toggleSoundCheck()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: viewModel.isSoundCheckPlaying ? "stop.fill" : "play.fill")
                        .font(.system(size: 9.5))
                    Text(viewModel.isSoundCheckPlaying ? "Stop Sound Check" : "Play Sound Check")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 5.5)
                .background(viewModel.isSoundCheckPlaying ? theme.red : theme.accent)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(theme.cardBg)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.cardBorder, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Button("Reset All") {
                viewModel.resetAll()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(theme.textSecondary)

            Spacer()

            Text("Core Audio Tap • \(viewModel.activeTapCount) active")
                .font(.system(size: 10))
                .monospacedDigit()
                .foregroundColor(theme.textTertiary)

            Spacer()

            Button("Quit") {
                viewModel.quitApp()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(theme.textSecondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
    }
}

/// Compact VoloDock squircle icon used inside the popover header.
struct VoloDockMiniIcon: View {
    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 512.0
            let bg = RoundedRectangle(cornerRadius: 115 * s, style: .continuous)
                .path(in: CGRect(origin: .zero, size: size))
            ctx.clip(to: bg)
            ctx.fill(
                bg,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 30 / 255, green: 36 / 255, blue: 49 / 255),
                        Color(red: 15 / 255, green: 18 / 255, blue: 25 / 255)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            var v = Path()
            v.move(to: CGPoint(x: 136 * s, y: 136 * s))
            v.addLine(to: CGPoint(x: 256 * s, y: 382 * s))
            v.addLine(to: CGPoint(x: 376 * s, y: 136 * s))
            ctx.stroke(
                v,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 34 / 255, green: 211 / 255, blue: 238 / 255),
                        Color(red: 168 / 255, green: 85 / 255, blue: 247 / 255),
                        Color(red: 251 / 255, green: 146 / 255, blue: 60 / 255)
                    ]),
                    startPoint: CGPoint(x: 100 * s, y: 100 * s),
                    endPoint: CGPoint(x: 420 * s, y: 160 * s)
                ),
                style: StrokeStyle(lineWidth: 74 * s, lineCap: .round, lineJoin: .round)
            )
            // Small knob pill
            var kCtx = ctx
            kCtx.translateBy(x: 194 * s, y: 248 * s)
            kCtx.rotate(by: .degrees(-24.8))
            let knob = RoundedRectangle(cornerRadius: 18 * s, style: .continuous)
                .path(in: CGRect(x: -40 * s, y: -18 * s, width: 80 * s, height: 36 * s))
            kCtx.fill(knob, with: .color(.white))
        }
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.6)
        )
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
