import Foundation

struct FileEntry: Identifiable {
    let id = UUID()
    let name: String
    let path: String
    let isDirectory: Bool
    let size: Int64
    let modificationDate: Date?
    let isReadable: Bool
    let isWritable: Bool
}

final class FileSystemService {
    static let shared = FileSystemService()
    private let fm = FileManager.default
    private init() {}

    func listDirectory(at path: String) throws -> [FileEntry] {
        guard Hotd0gExploitShim.canAccessDirectoryPath(path, writable: false) else {
            throw AppError.permissionDenied(path: path)
        }
        let url = URL(fileURLWithPath: path)
        let names = try fm.contentsOfDirectory(atPath: path)
        return try names.map { name in
            let itemURL = url.appendingPathComponent(name)
            let attrs = try fm.attributesOfItem(atPath: itemURL.path)
            let isDir = (attrs[.type] as? FileAttributeType) == .typeDirectory
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            let modDate = attrs[.modificationDate] as? Date
            return FileEntry(
                name: name,
                path: itemURL.path,
                isDirectory: isDir,
                size: size,
                modificationDate: modDate,
                isReadable: Hotd0gExploitShim.canAccessDirectoryPath(itemURL.path, writable: false),
                isWritable: Hotd0gExploitShim.canAccessDirectoryPath(itemURL.path, writable: true)
            )
        }.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func copyItem(from sourcePath: String, to destinationPath: String) throws {
        try SafetyGuardService.shared.validateSafeWrite(to: destinationPath)
        let srcURL = URL(fileURLWithPath: sourcePath)
        let dstURL = URL(fileURLWithPath: destinationPath)
        guard fm.fileExists(atPath: sourcePath) else {
            throw AppError.fileNotFound(path: sourcePath)
        }
        if fm.fileExists(atPath: destinationPath) {
            try fm.removeItem(at: dstURL)
        }
        try fm.copyItem(at: srcURL, to: dstURL)
    }

    func moveItem(from sourcePath: String, to destinationPath: String) throws {
        try SafetyGuardService.shared.validateSafeWrite(to: destinationPath)
        let srcURL = URL(fileURLWithPath: sourcePath)
        let dstURL = URL(fileURLWithPath: destinationPath)
        guard fm.fileExists(atPath: sourcePath) else {
            throw AppError.fileNotFound(path: sourcePath)
        }
        if fm.fileExists(atPath: destinationPath) {
            try fm.removeItem(at: dstURL)
        }
        try fm.moveItem(at: srcURL, to: dstURL)
    }
}