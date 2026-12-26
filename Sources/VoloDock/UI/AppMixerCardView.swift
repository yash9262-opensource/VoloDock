import SwiftUI

struct AppMixerCardView: View {
    let app: ActiveAudioApp
    let isSoloed: Bool
    let isSilenced: Bool
    let effectiveGain: Float
    let devices: [OutputDevice]
    let syncCount: Int
    let theme: VoloTheme
    let onVolumeChange: (Float) -> Void
    let onToggleMute: () -> Void
    let onToggleSolo: () -> Void
    let onRouteDevice: (String?) -> Void

    private var routedDevice: OutputDevice? {
        guard let uid = app.outputDeviceUID else { return nil }
        return devices.first(where: { $0.id == uid })
    }

    var body: some View {
        let effectivelyMuted = app.isMuted || isSilenced

        VStack(spacing: 8) {
            // Top Row: App Icon, Name, Badges, Action Buttons
            HStack(spacing: 9) {
                ZStack(alignment: .bottomTrailing) {
                    Image(nsImage: app.icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)

                    if app.isPlaying {
                        Circle()
                            .fill(theme.green)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().stroke(theme.popoverBg, lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                    }
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(app.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                            .lineLimit(1)

                        if app.isDucked {
                            Text("Ducked")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(theme.orange)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(theme.orangeSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }

                    if let dev = routedDevice {
                        Text("→ \(dev.displayName)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(theme.accent)
                            .lineLimit(1)
                    }
                }

                Spacer()

                // Mute, Solo, Route Buttons
                HStack(spacing: 4) {
                    Button(action: onToggleMute) {
                        Image(systemName: app.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 25, height: 23)
                            .foregroundColor(app.isMuted ? .white : theme.textSecondary)
                            .background(app.isMuted ? theme.red : theme.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .help(app.isMuted ? "Unmute \(app.name)" : "Mute \(app.name)")

                    Button(action: onToggleSolo) {
                        Image(systemName: "headphones")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 25, height: 23)
                            .foregroundColor(isSoloed ? .white : theme.textSecondary)
                            .background(isSoloed ? theme.orange : theme.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .help(isSoloed ? "Unsolo \(app.name)" : "Solo \(app.name)")

                    Menu {
                        Button {
                            onRouteDevice(nil)
                        } label: {
                            HStack {
                                Text(syncCount >= 2 ? "Sync Group (\(syncCount) Devices)" : "System Default")
                                if app.outputDeviceUID == nil {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }

                        Divider()

                        ForEach(devices) { dev in
                            Button {
                                onRouteDevice(dev.id)
                            } label: {
                                HStack {
                                    Text(dev.displayName)
                                    if app.outputDeviceUID == dev.id {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 25, height: 23)
                            .foregroundColor(routedDevice != nil ? theme.accent : theme.textSecondary)
                            .background(routedDevice != nil ? theme.accentSoft : theme.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 25, height: 23)
                    .help("Route \(app.name) Output")
                }
            }

            // Control Center Pill Slider (0% – 200% Boost)
            ControlCenterSlider(
                value: app.volume,
                effectiveDisplayValue: effectiveGain,
                maxValue: 2.0,
                isMuted: app.isMuted,
                isSilenced: isSilenced,
                peakLevel: effectivelyMuted ? 0 : app.peakLevel,
                rightCaption: nil,
                showMidpointTick: true,
                theme: theme,
                onChange: onVolumeChange
            )
        }
        .padding(10)
        .background(theme.cardBg)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.cardBorder, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .opacity(isSilenced ? 0.52 : 1.0)
        .animation(.easeOut(duration: 0.18), value: isSilenced)
    }
}
