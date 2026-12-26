import CoreAudio
import Foundation

enum DeviceType: String, Equatable {
    case speaker
    case earbuds
    case headphones
    case display
    case usb
    case airplay

    var sfSymbol: String {
        switch self {
        case .speaker: return "laptopcomputer"
        case .earbuds: return "airpodspro"
        case .headphones: return "headphones"
        case .display: return "display"
        case .usb: return "cable.connector"
        case .airplay: return "airplayaudio"
        }
    }
}

struct OutputDevice: Identifiable, Equatable {
    /// CoreAudio device UID
    let id: String
    let audioDeviceID: AudioObjectID
    /// Raw CoreAudio device name
    let name: String
    /// Formatted display name (e.g. "MacBook Neo Speakers" for built-in speaker)
    let displayName: String
    let type: DeviceType
    let codecLabel: String
    let batteryPercent: Int?
    let isBuiltIn: Bool
    let isBuiltInSpeaker: Bool
    var trim: Float = 1.0
    var offsetMs: Int = 0
    let supportsHardwareVolume: Bool

    var shortName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = trimmed.split(separator: " ").first {
            return String(first)
        }
        return trimmed
    }

    var isBluetooth: Bool {
        codecLabel == "Bluetooth" || codecLabel == "AAC"
    }

    static func == (lhs: OutputDevice, rhs: OutputDevice) -> Bool {
        lhs.id == rhs.id &&
        lhs.audioDeviceID == rhs.audioDeviceID &&
        lhs.name == rhs.name &&
        lhs.displayName == rhs.displayName &&
        lhs.type == rhs.type &&
        lhs.codecLabel == rhs.codecLabel &&
        lhs.batteryPercent == rhs.batteryPercent &&
        lhs.isBuiltIn == rhs.isBuiltIn &&
        lhs.isBuiltInSpeaker == rhs.isBuiltInSpeaker &&
        abs(lhs.trim - rhs.trim) < 0.001 &&
        lhs.offsetMs == rhs.offsetMs &&
        lhs.supportsHardwareVolume == rhs.supportsHardwareVolume
    }
}

struct SyncSettings: Equatable {
    var isEnabled: Bool = false
    var syncedUIDs: [String] = []
    var trims: [String: Float] = [:]
    var offsetsMs: [String: Int] = [:]
}
