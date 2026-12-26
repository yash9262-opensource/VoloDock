import AppKit
import CoreAudio
import Foundation

struct ActiveAudioApp: Identifiable, Equatable {
    let id: String
    let pid: pid_t
    let bundleID: String
    let name: String
    let icon: NSImage
    var processObjectIDs: [AudioObjectID]
    var isPlaying: Bool
    var volume: Float = 1.0
    var isMuted: Bool = false
    var outputDeviceUID: String? = nil
    var peakLevel: Float = 0.0
    var isDucked: Bool = false
    let isCommunicationApp: Bool

    static let communicationBundleIDs: Set<String> = [
        "com.hnc.Discord",
        "com.hnc.DiscordPTB",
        "com.hnc.DiscordCanary",
        "us.zoom.xos",
        "com.apple.FaceTime",
        "com.microsoft.teams2",
        "com.microsoft.teams",
        "com.tinyspeck.slackmacgap",
        "com.webex.meetingmanager",
        "net.whatsapp.WhatsApp",
        "ru.keepcoder.Telegram"
    ]

    static func == (lhs: ActiveAudioApp, rhs: ActiveAudioApp) -> Bool {
        lhs.id == rhs.id &&
        lhs.pid == rhs.pid &&
        lhs.bundleID == rhs.bundleID &&
        lhs.name == rhs.name &&
        lhs.processObjectIDs == rhs.processObjectIDs &&
        lhs.isPlaying == rhs.isPlaying &&
        abs(lhs.volume - rhs.volume) < 0.001 &&
        lhs.isMuted == rhs.isMuted &&
        lhs.outputDeviceUID == rhs.outputDeviceUID &&
        abs(lhs.peakLevel - rhs.peakLevel) < 0.002 &&
        lhs.isDucked == rhs.isDucked &&
        lhs.isCommunicationApp == rhs.isCommunicationApp
    }
}
