import SwiftUI

struct OutputSectionView: View {
    @ObservedObject var viewModel: MixerViewModel
    let theme: VoloTheme

    var body: some View {
        let isMultiSync = viewModel.activeSyncCount >= 2

        VStack(spacing: 0) {
            // Summary Header Button
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.outputDrawerOpen.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(theme.accentSoft)
                            .frame(width: 32, height: 32)
                        Image(systemName: isMultiSync ? "point.3.connected.trianglepath.dotted" : (viewModel.currentOutputDevice?.type.sfSymbol ?? "laptopcomputer"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(theme.accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(headerTitle(isMultiSync: isMultiSync))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                            .lineLimit(1)

                        headerMeta(isMultiSync: isMultiSync)
                    }

                    Spacer()

                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(theme.textSecondary)
                        .rotationEffect(.degrees(viewModel.outputDrawerOpen ? 180 : 0))
                        .animation(.easeInOut(duration: 0.2), value: viewModel.outputDrawerOpen)
                }
                .padding(10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Expandable Output & Multi-Bluetooth Sync Drawer
            if viewModel.outputDrawerOpen {
                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 0.5)

                VStack(alignment: .leading, spacing: 8) {
                    // Sync Listening Toggle Row
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Sync Listening (Multi-Bluetooth)")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(theme.textPrimary)
                            Text("Share audio across 2+ earbuds or speakers")
                                .font(.system(size: 10))
                                .foregroundColor(theme.textSecondary)
                        }
                        Spacer()
                        MacToggleSwitch(
                            isOn: viewModel.syncSettings.isEnabled,
                            accent: theme.accent,
                            trackBg: theme.trackBg,
                            trackBorder: theme.trackBorder
                        ) {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                                viewModel.setSyncMode(!viewModel.syncSettings.isEnabled)
                            }
                        }
                    }
                    .padding(.vertical, 2)

                    if let err = viewModel.syncErrorMessage {
                        Text(err)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(theme.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.orangeSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }

                    // Active Sync Pulse Strip
                    if isMultiSync {
                        HStack(spacing: 8) {
                            SyncWaveDots(color: theme.green)
                            Text("Synced Listening Active • Drift Compensation ON")
                                .font(.system(size: 10.2, weight: .medium))
                                .foregroundColor(theme.green)
                            Spacer()
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(theme.greenSoft)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(theme.green.opacity(0.28), lineWidth: 0.5)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    // Real Output Devices List
                    VStack(spacing: 6) {
                        ForEach(viewModel.devices) { device in
                            deviceRow(device)
                        }
                    }

                    // Connect Nearby Device -> Opens Bluetooth Settings
                    Button {
                        viewModel.openBluetoothSettings()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Connect Nearby Bluetooth Device")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundColor(theme.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6.5)
                        .background(theme.cardBg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(theme.cardBorder, style: StrokeStyle(lineWidth: 0.8, dash: [4, 3]))
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .padding(.top, 8)
            }
        }
        .background(theme.cardBg)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.cardBorder, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func headerTitle(isMultiSync: Bool) -> String {
        if isMultiSync {
            return "Synced • \(viewModel.activeSyncCount) Devices"
        }
        return viewModel.currentOutputDevice?.displayName ?? "\(viewModel.macModelName) Speakers"
    }

    @ViewBuilder
    private func headerMeta(isMultiSync: Bool) -> some View {
        if isMultiSync {
            HStack(spacing: 5) {
                Text("Multi-BT")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(theme.green)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(theme.greenSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                Text(viewModel.syncedDevices.map(\.shortName).joined(separator: " + "))
                    .font(.system(size: 10.5))
                    .foregroundColor(theme.textSecondary)
                    .lineLimit(1)
            }
        } else {
            let dev = viewModel.currentOutputDevice
            HStack(spacing: 5) {
                Text(dev?.codecLabel ?? "Built-in")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(theme.textSecondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(theme.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                if let bat = dev?.batteryPercent {
                    Text("• \(bat)% Battery")
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundColor(theme.textSecondary)
                } else {
                    Text("• \(viewModel.macModelName) Internal")
                        .font(.system(size: 10.5))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private func deviceRow(_ device: OutputDevice) -> some View {
        let isSelected = viewModel.syncSettings.isEnabled
            ? viewModel.syncSettings.syncedUIDs.contains(device.id)
            : viewModel.singleOutputUID == device.id

        return VStack(spacing: 7) {
            Button {
                if viewModel.syncSettings.isEnabled {
                    viewModel.toggleDeviceInSync(uid: device.id)
                } else {
                    viewModel.selectSingleOutput(uid: device.id)
                }
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        if viewModel.syncSettings.isEnabled {
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .stroke(isSelected ? theme.accent : theme.textTertiary, lineWidth: 1.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                        .fill(isSelected ? theme.accent : .clear)
                                )
                                .frame(width: 15, height: 15)
                        } else {
                            Circle()
                                .stroke(isSelected ? theme.accent : theme.textTertiary, lineWidth: 1.5)
                                .background(Circle().fill(isSelected ? theme.accent : .clear))
                                .frame(width: 15, height: 15)
                        }
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }

                    Image(systemName: device.type.sfSymbol)
                        .font(.system(size: 11))
                        .foregroundColor(isSelected ? theme.accent : theme.textSecondary)
                        .frame(width: 15)

                    Text(device.displayName)
                        .font(.system(size: 11.8, weight: .medium))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(1)

                    Spacer()

                    HStack(spacing: 4) {
                        Text(device.codecLabel)
                            .font(.system(size: 9.2, weight: .medium))
                            .foregroundColor(theme.textSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(theme.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 4))

                        if let bat = device.batteryPercent {
                            Text("\(bat)%")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundColor(theme.textSecondary)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Sync Trim & Offset Micro-Sliders
            if viewModel.syncSettings.isEnabled && isSelected {
                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 0.5)

                VStack(spacing: 5) {
                    HStack(spacing: 8) {
                        Text("Trim")
                            .font(.system(size: 10))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 34, alignment: .leading)

                        Slider(
                            value: Binding(
                                get: { Double(device.trim) },
                                set: { viewModel.setDeviceTrim(uid: device.id, trim: Float($0)) }
                            ),
                            in: 0...1
                        )
                        .controlSize(.mini)
                        .tint(theme.accent)

                        Text("\(Int((device.trim * 100).rounded()))%")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 34, alignment: .trailing)
                    }

                    HStack(spacing: 8) {
                        Text("Offset")
                            .font(.system(size: 10))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 34, alignment: .leading)

                        Slider(
                            value: Binding(
                                get: { Double(device.offsetMs) },
                                set: {
                                    let snapped = Int((($0 / 5.0).rounded()) * 5.0)
                                    viewModel.setDeviceOffset(uid: device.id, offsetMs: snapped)
                                }
                            ),
                            in: -40...40
                        )
                        .controlSize(.mini)
                        .tint(theme.accent)

                        Text("\(device.offsetMs > 0 ? "+" : "")\(device.offsetMs)ms")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 38, alignment: .trailing)
                    }
                }
            }
        }
        .padding(8)
        .background(isSelected ? theme.accentSoft : theme.cardBg)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isSelected ? theme.accent.opacity(0.65) : .clear, lineWidth: 0.6)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct MacToggleSwitch: View {
    let isOn: Bool
    let accent: Color
    let trackBg: Color
    let trackBorder: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? accent : trackBg)
                    .overlay(
                        Capsule()
                            .stroke(isOn ? Color.clear : trackBorder, lineWidth: 0.6)
                    )
                    .frame(width: 34, height: 19)

                Circle()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.32), radius: 2, y: 1)
                    .frame(width: 15, height: 15)
                    .padding(2)
            }
            .animation(.spring(response: 0.24, dampingFraction: 0.8), value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Toggle Sync Listening")
    }
}

private struct SyncWaveDots: View {
    let color: Color
    @State private var animate = false

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<3, id: \.self) { idx in
                Capsule()
                    .fill(color)
                    .frame(width: 3, height: animate ? 9 : 3.5)
                    .opacity(animate ? 1.0 : 0.5)
                    .animation(
                        .easeInOut(duration: 0.55)
                            .repeatForever(autoreverses: true)
                            .delay(Double(idx) * 0.16),
                        value: animate
                    )
            }
        }
        .frame(height: 10)
        .onAppear { animate = true }
    }
}
