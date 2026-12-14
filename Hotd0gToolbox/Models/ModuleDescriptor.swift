import Foundation

enum ToolboxModuleKind: Int, CaseIterable {
    case dashboard
    case tendiesManager
    case mobileGestaltEditor
    case passcodeCustomizer
    case preferencesEditor
    case fileManager
    case appDataManager
    case backupRestore
    case settings

    var title: String {
        switch self {
        case .dashboard: return "1. Dashboard"
        case .tendiesManager: return "2. Tendies Manager"
        case .mobileGestaltEditor: return "3. MobileGestalt Editor"
        case .passcodeCustomizer: return "4. Passcode Customizer"
        case .preferencesEditor: return "5. Preferences Editor"
        case .fileManager: return "6. File Manager"
        case .appDataManager: return "7. App Data Manager"
        case .backupRestore: return "8. Backup & Restore"
        case .settings: return "9. Settings"
        }
    }

    var sfSymbol: String {
        switch self {
        case .dashboard: return "flame.fill"
        case .tendiesManager: return "photo.on.rectangle.angled"
        case .mobileGestaltEditor: return "cpu"
        case .passcodeCustomizer: return "lock.shield"
        case .preferencesEditor: return "slider.horizontal.3"
        case .fileManager: return "folder.fill.badge.gearshape"
        case .appDataManager: return "externaldrive.fill"
        case .backupRestore: return "clock.arrow.circlepath"
        case .settings: return "gearshape.2.fill"
        }
    }

    var availability: ModuleAvailability {
        let report = Hotd0gEngine.shared.generateCompatibilityReport()
        switch self {
        case .dashboard, .passcodeCustomizer, .backupRestore, .settings:
            return .ready
        case .tendiesManager, .mobileGestaltEditor, .preferencesEditor, .fileManager, .appDataManager:
            return report.exploitActive ? .ready : .limited
        }
    }
}