import Foundation
import UIKit

struct PasscodeThemePreset: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var primaryHex: String
    var accentHex: String
    var fontName: String
    var animationStyle: String
    var lockScreenNote: String
}

final class PasscodeService {
    static let shared = PasscodeService()
    private init() {}

    func catalogPresets() -> [PasscodeThemePreset] {
        [
            PasscodeThemePreset(
                id: UUID(),
                name: "Hotd0g Ember",
                primaryHex: "#0B0B0D",
                accentHex: "#FF4D1A",
                fontName: ".SFUI-Rounded",
                animationStyle: "Spring Subtle",
                lockScreenNote: "Локальный пресет оформления (без вмешательства в Secure Enclave/Face ID)"
            ),
            PasscodeThemePreset(
                id: UUID(),
                name: "Crimson Graphite",
                primaryHex: "#121215",
                accentHex: "#E11D48",
                fontName: "Menlo",
                animationStyle: "Linear Crisp",
                lockScreenNote: "Локальный пресет оформления (без вмешательства в Secure Enclave/Face ID)"
            )
        ]
    }

    func savePreset(_ preset: PasscodeThemePreset) throws -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("PasscodePresets", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let out = dir.appendingPathComponent("\(preset.name.replacingOccurrences(of: " ", with: "_")).plist")
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml
        let data = try encoder.encode(preset)
        try data.write(to: out, options: .atomic)
        return out
    }
}