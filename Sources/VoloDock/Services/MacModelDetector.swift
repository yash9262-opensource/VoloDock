import Foundation
import IOKit

final class MacModelDetector {
    static let shared = MacModelDetector()

    let modelName: String
    let modelIdentifier: String

    private init() {
        let identifier = Self.readSysctlString("hw.model") ?? "Mac"
        self.modelIdentifier = identifier
        self.modelName = Self.detectMarketingModelName(identifier: identifier)
    }

    /// Formats the display name for a built-in speaker device using the user's own Mac model name.
    func builtInSpeakerDisplayName(rawCoreAudioName: String) -> String {
        let trimmed = rawCoreAudioName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        // Preserve external wired headphones/headsets plugged into the 3.5mm jack
        if lower.contains("headphone") || lower.contains("headset") {
            return trimmed.isEmpty ? "External Headphones" : trimmed
        }

        // If CoreAudio already reports the exact marketing model name (e.g. "MacBook Neo Speakers"), use it
        if !trimmed.isEmpty && lower.contains(modelName.lowercased()) {
            return trimmed
        }

        // For generic internal speaker names or empty strings, show "<Model Name> Speakers"
        let genericNames: Set<String> = [
            "",
            "internal speakers",
            "built-in output",
            "built-in speakers",
            "speakers",
            "mac speakers",
            "macbook speakers"
        ]
        if genericNames.contains(lower) || lower.contains("built-in") || lower.contains("internal") {
            return "\(modelName) Speakers"
        }

        return trimmed
    }

    private static func detectMarketingModelName(identifier: String) -> String {
        // 1. Primary: system_profiler SPHardwareDataType -> "Model Name: MacBook Neo"
        if let profilerName = readSystemProfilerModelName(), !profilerName.isEmpty {
            return profilerName
        }

        // 2. Fast fallback: IOPlatformExpertDevice "product-name"
        if let ioProductName = readIOPlatformProductName(), !ioProductName.isEmpty {
            let cleaned = ioProductName.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleaned.lowercased().hasPrefix("mac") || cleaned.lowercased().hasPrefix("imac") {
                // Strip trailing model identifiers like "MacBookPro18,3" -> map below
                if !cleaned.contains(",") && !cleaned.contains(where: { $0.isNumber }) {
                    return cleaned
                }
            }
        }

        // 3. Fallback: sysctl hw.model mapping
        return mapModelIdentifier(identifier)
    }

    private static func readSystemProfilerModelName() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPHardwareDataType"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let output = String(data: data, encoding: .utf8) else {
                return nil
            }
            for line in output.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("Model Name:") {
                    let value = trimmed.dropFirst("Model Name:".count).trimmingCharacters(in: .whitespaces)
                    if !value.isEmpty {
                        return value
                    }
                }
            }
        } catch {
            return nil
        }
        return nil
    }

    private static func readIOPlatformProductName() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        guard let cfData = IORegistryEntryCreateCFProperty(service, "product-name" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data else {
            return nil
        }
        let trimmedData = cfData.prefix(while: { $0 != 0 })
        return String(data: trimmedData, encoding: .utf8)
    }

    private static func readSysctlString(_ key: String) -> String? {
        var size: Int = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(key, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    private static func mapModelIdentifier(_ id: String) -> String {
        let lower = id.lowercased()
        if lower.hasPrefix("macbookair") { return "MacBook Air" }
        if lower.hasPrefix("macbookpro") { return "MacBook Pro" }
        if lower.hasPrefix("macbook") { return "MacBook" }
        if lower.hasPrefix("imac") { return "iMac" }
        if lower.hasPrefix("macmini") { return "Mac mini" }
        if lower.hasPrefix("macstudio") { return "Mac Studio" }
        if lower.hasPrefix("macpro") { return "Mac Pro" }
        if lower.hasPrefix("mac17,5") { return "MacBook Neo" }
        return "Mac"
    }
}
