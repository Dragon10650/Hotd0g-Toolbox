import Foundation
import CryptoKit

enum IntegrityVerifier {
    static func sha256Hex(for fileURL: URL) throws -> String {
        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func verifyFile(_ fileURL: URL, expectedSHA256: String) throws -> Bool {
        let actual = try sha256Hex(for: fileURL)
        guard actual.lowercased() == expectedSHA256.lowercased() else {
            throw AppError.integrityCheckFailed(expected: expectedSHA256, actual: actual)
        }
        return true
    }
}