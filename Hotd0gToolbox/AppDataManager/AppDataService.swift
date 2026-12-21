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

        let containersRoot = "/private/var/mobile/Containers/Data/Application"
        let engine = Hotd0gEngine.shared

        private func isReadableOrListable(_ status: [String: Any]) -> Bool {
        let readable = ((status["readable"] as? NSNumber)?.intValue ?? 0) != 0
        let listable = ((status["listable"] as? NSNumber)?.intValue ?? 0) != 0
        return readable || listable
    }

        private func canonicalPath(_ rawPath: String) -> String {
            let trimmed = (rawPath as NSString).standardizingPath
            if trimmed == "/var/mobile" { return "/private/var/mobile" }
            if trimmed.hasPrefix("/var/mobile/") {
                return "/private" + trimmed
            }
            return trimmed
        }
            
        var status = engine.inspectPath(containersRoot)
        if !isReadableOrListable(status) {
            _ = engine.grantAccess(path: containersRoot, route: .bookmark)
            status = engine.inspectPath(containersRoot)
        }

        var rawEntries: [[String: Any]] = []
        if isReadableOrListable(status) {
            let listRes = engine.listHotd0gPath(containersRoot)
            rawEntries = (listRes["entries"] as? [[String: Any]]) ?? []
            Hotd0gLogStore.shared.append("APPDATA list count=\(rawEntries.count) errno=\(listRes["errnoValue"] ?? 0)")
        } else {
            Hotd0gLogStore.shared.append("APPDATA root locked errno=\(status["errnoValue"] ?? 1)")
            return result
        }

        let displayNamesByBundleID = loadInstalledAppNames(engine: engine)
        var seenPaths = Set([canonicalPath(ownRoot)])

        for dict in rawEntries {
            let uuid = (dict["name"] as? String) ?? ""
            guard !uuid.isEmpty, !uuid.hasPrefix(".") else { continue }

            let cPath = canonicalPath((dict["path"] as? String) ?? ((containersRoot as NSString).appendingPathComponent(uuid)))
            guard seenPaths.insert(cPath).inserted else { continue }

            let resolvedName = resolveAppName(
                containerPath: cPath,
                uuid: uuid,
                engine: engine,
                namesByBundleID: displayNamesByBundleID
            )

            let readable = ((dict["readable"] as? NSNumber)?.intValue ?? 0) != 0
            result.append(
                AppContainerSummary(
                    name: resolvedName,
                    rootPath: cPath,
                    documentsPath: (cPath as NSString).appendingPathComponent("Documents"),
                    libraryPath: (cPath as NSString).appendingPathComponent("Library"),
                    isAccessible: readable
                )
            )
        }

        return result.sorted { lhs, rhs in
            if lhs.rootPath == ownRoot { return true }
            if rhs.rootPath == ownRoot { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func resolveAppName(
        containerPath: String,
        uuid: String,
        engine: Hotd0gEngine,
        namesByBundleID: [String: String]
    ) -> String {
        let metaPath = (containerPath as NSString).appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
        if let data = try? Data(contentsOf: URL(fileURLWithPath: metaPath)),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           let bundleID = plist["MCMMetadataIdentifier"] as? String,
           let appName = namesByBundleID[bundleID], !appName.isEmpty {
            return appName
        }
        return "container - \(uuid)"
    }

    private func loadInstalledAppNames(engine: Hotd0gEngine) -> [String: String] {
        let bundlesRoot = "/private/var/containers/Bundle/Application"
        let listRes = engine.listHotd0gPath(bundlesRoot)
        guard let bundles = listRes["entries"] as? [[String: Any]] else { return [:] }

        let fm = FileManager.default
        var map: [String: String] = [:]

        for entry in bundles {
            let bName = (entry["name"] as? String) ?? ""
            guard !bName.isEmpty else { continue }
            let bPath = (entry["path"] as? String) ?? ((bundlesRoot as NSString).appendingPathComponent(bName))
            guard let subItems = try? fm.contentsOfDirectory(atPath: bPath) else { continue }

            for item in subItems where item.hasSuffix(".app") {
                let infoPath = ((bPath as NSString).appendingPathComponent(item) as NSString).appendingPathComponent("Info.plist")
                guard let info = NSDictionary(contentsOfFile: infoPath) as? [String: Any],
                      let bundleID = info["CFBundleIdentifier"] as? String else { continue }
                let title = (info["CFBundleDisplayName"] as? String)
                    ?? (info["CFBundleName"] as? String)
                    ?? (item as NSString).deletingPathExtension
                map[bundleID] = title
            }
        }
        return map
    }
}
