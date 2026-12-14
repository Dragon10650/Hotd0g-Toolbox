import Foundation
import UIKit

struct GestaltEntry: Identifiable, Codable, Equatable {
    let key: String
    var valueDescription: String
    let category: String
    let isHardwareSensitive: Bool
    var id: String { key }
}

final class MobileGestaltService {
    static let shared = MobileGestaltService()
    private init() {}

    func defaultEntries() -> [GestaltEntry] {
        [
            GestaltEntry(key: "haptics-supported", valueDescription: "true", category: "Display & Haptics", isHardwareSensitive: true),
            GestaltEntry(key: "DeviceSupportsDynamicIsland", valueDescription: "unknown", category: "Display & Haptics", isHardwareSensitive: true),
            GestaltEntry(key: "MarketingDeviceName", valueDescription: UIDevice.current.name, category: "Device Identity", isHardwareSensitive: false),
            GestaltEntry(key: "ArtworkDeviceSubType", valueDescription: "2556", category: "Display & Haptics", isHardwareSensitive: false)
        ]
    }

    func diff(original: [GestaltEntry], modified: [GestaltEntry]) -> [(key: String, before: String, after: String)] {
        let origMap = Dictionary(uniqueKeysWithValues: original.map { ($0.key, $0.valueDescription) })
        return modified.compactMap { item in
            let before = origMap[item.key] ?? "<none>"
            guard before != item.valueDescription else { return nil }
            return (key: item.key, before: before, after: item.valueDescription)
        }
    }

    func exportConfiguration(_ entries: [GestaltEntry], to url: URL) throws {
        let data = try PropertyListSerialization.data(
            fromPropertyList: entries.map { ["key": $0.key, "value": $0.valueDescription, "category": $0.category] },
            format: .xml,
            options: 0
        )
        try data.write(to: url, options: .atomic)
    }
}
