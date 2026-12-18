import Foundation

struct AppContainerSummary: Identifiable {
    let id = UUID()
    let name: String
    let rootPath: String
    let documentsPath: String
    let libraryPath: String
    let isAccessible: Bool
}

final class AppDataService {
    static let shared = AppDataService()
    private init() {}

    func discoverContainers() -> [AppContainerSummary] {
        let fm = FileManager.default
        let ownDocs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!.path
        let ownLib = fm.urls(for: .libraryDirectory, in: .userDomainMask).first!.path
        let ownRoot = (ownDocs as NSString).deletingLastPathComponent

        var result: [AppContainerSummary] = [
            AppContainerSummary(
                name: "Hotd0gToolbox (Own Sandbox)",
                rootPath: ownRoot,
                documentsPath: ownDocs,
                libraryPath: ownLib,
                isAccessible: true
            )
        ]

        var seenPaths = Set(result.map { $0.rootPath })

        // 1. Пробуем /private/var/mobile/Containers/Data/Application
        let containersRoot = "/private/var/mobile/Containers/Data/Application"
        let engine = Hotd0gEngine.shared
        if !Hotd0gExploitShim.canAccessDirectoryPath(containersRoot, writable: false) {
            _ = engine.grantAccess(path: containersRoot, route: .bookmark)
        }

        var uuidNames: [String] = []
        if Hotd0gExploitShim.canAccessDirectoryPath(containersRoot, writable: false),
           let uuids = try? fm.contentsOfDirectory(atPath: containersRoot) {
            uuidNames = uuids
        } else {
            let listRes = engine.listHotd0gPath(containersRoot)
            if let rawEntries = listRes["entries"] as? [[String: Any]] {
                uuidNames = rawEntries.compactMap { $0["name"] as? String }
            }
        }

        for uuid in uuidNames.prefix(50) {
            let cPath = (containersRoot as NSString).appendingPathComponent(uuid)
            guard seenPaths.insert(cPath).inserted else { continue }
            result.append(
                AppContainerSummary(
                    name: "Container \(uuid)",
                    rootPath: cPath,
                    documentsPath: (cPath as NSString).appendingPathComponent("Documents"),
                    libraryPath: (cPath as NSString).appendingPathComponent("Library"),
                    isAccessible: Hotd0gExploitShim.canAccessDirectoryPath(cPath, writable: false)
                )
            )
        }

        // 2. Fallback: контейнеры/папки из Mobile Documents через hd_list
        let mobileDocsRoot = "/private/var/mobile/Library/Mobile Documents"
        let docsRes = engine.listHotd0gPath(mobileDocsRoot)
        if let rawEntries = docsRes["entries"] as? [[String: Any]] {
            for dict in rawEntries {
                let name = (dict["name"] as? String) ?? ""
                guard !name.isEmpty, !name.hasPrefix(".") else { continue }
                let cPath = (dict["path"] as? String) ?? ((mobileDocsRoot as NSString).appendingPathComponent(name))
                guard seenPaths.insert(cPath).inserted else { continue }
                let readable = ((dict["readable"] as? NSNumber)?.intValue ?? 1) != 0
                result.append(
                    AppContainerSummary(
                        name: name,
                        rootPath: cPath,
                        documentsPath: cPath,
                        libraryPath: mobileDocsRoot,
                        isAccessible: readable
                    )
                )
            }
        }

        return result
    }
}
