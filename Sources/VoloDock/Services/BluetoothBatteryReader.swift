import Foundation
import IOKit
import IOBluetooth

final class BluetoothBatteryReader {
    static let shared = BluetoothBatteryReader()

    private var cachedLevels: [String: Int] = [:]
    private var lastFetch: Date = .distantPast
    private let cacheTTL: TimeInterval = 8.0

    private init() {}

    /// Returns a best-effort battery percentage (0...100) for a Bluetooth audio device matching `deviceName`.
    func batteryPercent(for deviceName: String) -> Int? {
        if Date().timeIntervalSince(lastFetch) > cacheTTL {
            refreshCache()
        }

        let target = normalize(deviceName)
        guard !target.isEmpty else { return nil }

        if let exact = cachedLevels[target] {
            return exact
        }

        for (key, level) in cachedLevels where !key.isEmpty {
            if target.contains(key) || key.contains(target) {
                return level
            }
        }
        return nil
    }

    func refreshCache() {
        lastFetch = Date()
        var results: [String: Int] = [:]

        // 1. Scan IORegistry AppleDeviceManagementHIDEventService for modern Bluetooth/AirPods battery info
        var iterator: io_iterator_t = 0
        if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &iterator) == KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            var service = IOIteratorNext(iterator)
            while service != 0 {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }

                guard let product = readStringProperty(service, key: "Product") else { continue }
                if let pct = readBatteryPercent(service) {
                    results[normalize(product)] = pct
                }
            }
        }

        // 2. Scan IOBluetoothDevice paired & connected devices for headset/earbuds battery keys
        if let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] {
            for device in paired where device.isConnected() {
                guard let name = device.name, !name.isEmpty else { continue }
                let key = normalize(name)
                if results[key] != nil { continue }

                // Check common private/public battery keys via KVC safely if present
                let selectors = [
                    "batteryPercentCombined",
                    "batteryPercentSingle",
                    "batteryPercentLeft",
                    "batteryPercentRight"
                ]
                var readings: [Int] = []
                for selName in selectors {
                    let sel = NSSelectorFromString(selName)
                    if device.responds(to: sel), let imp = device.method(for: sel) {
                        typealias Getter = @convention(c) (AnyObject, Selector) -> UInt8
                        let fn = unsafeBitCast(imp, to: Getter.self)
                        let val = Int(fn(device, sel))
                        if val > 0 && val <= 100 {
                            if selName == "batteryPercentCombined" || selName == "batteryPercentSingle" {
                                readings = [val]
                                break
                            }
                            readings.append(val)
                        }
                    }
                }
                if !readings.isEmpty {
                    let minLevel = readings.min()!
                    results[key] = minLevel
                }
            }
        }

        cachedLevels = results
    }

    private func readBatteryPercent(_ service: io_registry_entry_t) -> Int? {
        let keys = [
            "BatteryPercentCombined",
            "BatteryPercent",
            "BatteryPercentSingle"
        ]
        for key in keys {
            if let num = readIntProperty(service, key: key), num > 0 && num <= 100 {
                return num
            }
        }
        let left = readIntProperty(service, key: "BatteryPercentLeft")
        let right = readIntProperty(service, key: "BatteryPercentRight")
        let valid = [left, right].compactMap { $0 }.filter { $0 > 0 && $0 <= 100 }
        return valid.min()
    }

    private func readStringProperty(_ service: io_registry_entry_t, key: String) -> String? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? String
    }

    private func readIntProperty(_ service: io_registry_entry_t, key: String) -> Int? {
        if let num = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? NSNumber {
            return num.intValue
        }
        return nil
    }

    private func normalize(_ str: String) -> String {
        str.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
