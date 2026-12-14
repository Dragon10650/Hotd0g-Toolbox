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

        var result = [
            AppContainerSummary(
                name: "Hotd0gToolbox (Own Sandbox)",
                rootPath: ownRoot,
                documentsPath: ownDocs,
                libraryPath: ownLib,
                isAccessible: true
            )
        ]

        let containersRoot = "/private/var/mobile/Containers/Data/Application"
        if Hotd0gExploitShim.canAccessDirectoryPath(containersRoot, writable: false),
           let uuids = try? fm.contentsOfDirectory(atPath: containersRoot) {
            for uuid in uuids.prefix(50) {
                let cPath = (containersRoot as NSString).appendingPathComponent(uuid)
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
        }
        return result
    }
}