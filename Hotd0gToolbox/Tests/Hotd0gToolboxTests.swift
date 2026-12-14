import XCTest
@testable import Hotd0gToolbox

final class Hotd0gToolboxTests: XCTestCase {
    func testIntegrityVerifierSHA256() throws {
        let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent("sample_\(UUID().uuidString).txt")
        let content = Data("hotd0g-integrity-test".utf8)
        try content.write(to: tmpURL)
        defer { try? FileManager.default.removeItem(at: tmpURL) }

        let hash = try IntegrityVerifier.sha256Hex(for: tmpURL)
        XCTAssertEqual(hash.count, 64)
        XCTAssertTrue(try IntegrityVerifier.verifyFile(tmpURL, expectedSHA256: hash))
    }

    func testSafetyGuardBlocksSystemPath() {
        XCTAssertThrowsError(try SafetyGuardService.shared.validateSafeWrite(to: "/System/Library/CoreServices/test.plist"))
    }

    func testMobileGestaltDiff() {
        let orig = [GestaltEntry(key: "MarketingDeviceName", valueDescription: "iPhone", category: "Device", isHardwareSensitive: false)]
        let mod = [GestaltEntry(key: "MarketingDeviceName", valueDescription: "Hotd0g Device", category: "Device", isHardwareSensitive: false)]
        let diff = MobileGestaltService.shared.diff(original: orig, modified: mod)
        XCTAssertEqual(diff.count, 1)
        XCTAssertEqual(diff.first?.before, "iPhone")
        XCTAssertEqual(diff.first?.after, "Hotd0g Device")
    }

    func testBackupAndRestoreRoundtrip() throws {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let target = docs.appendingPathComponent("test_pref_\(UUID().uuidString).plist")
        try PreferencesService.shared.writePlistDictionary(["Theme": "Dark"], to: target)
        defer { try? FileManager.default.removeItem(at: target) }

        try PreferencesService.shared.writePlistDictionary(["Theme": "Modified"], to: target)
        guard let latestBackup = BackupService.shared.listBackups().first else {
            XCTFail("Ожидалась резервная копия")
            return
        }
        let restored = try BackupService.shared.restoreBackup(id: latestBackup.id)
        XCTAssertGreaterThanOrEqual(restored, 1)
        let dict = try PreferencesService.shared.readPlistDictionary(at: target)
        XCTAssertEqual(dict["Theme"] as? String, "Dark")
    }
}