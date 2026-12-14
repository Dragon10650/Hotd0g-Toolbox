import UIKit

final class DashboardViewController: UIViewController {
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let modules = ToolboxModuleKind.allCases

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Hotd0g Toolbox"
        view.backgroundColor = ToolboxTheme.background
        overrideUserInterfaceStyle = .dark

        _ = Hotd0gEngine.shared.initializeEngine()
        configureTableView()
    }

    private func configureTableView() {
        tableView.backgroundColor = ToolboxTheme.background
        tableView.separatorColor = UIColor(white: 0.16, alpha: 1.0)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "ModuleCell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func openModule(_ kind: ToolboxModuleKind) {
        let vc: UIViewController
        switch kind {
        case .dashboard:
            vc = CompatibilityDetailViewController()
        case .tendiesManager:
            vc = TendiesManagerViewController()
        case .mobileGestaltEditor:
            vc = MobileGestaltEditorViewController()
        case .passcodeCustomizer:
            vc = PasscodeCustomizerViewController()
        case .preferencesEditor:
            vc = PreferencesEditorViewController()
        case .fileManager:
            vc = FileManagerBrowserViewController(
                initialPath: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!.path
            )
        case .appDataManager:
            vc = AppDataManagerViewController()
        case .backupRestore:
            vc = BackupRestoreViewController()
        case .settings:
            vc = ToolboxSettingsViewController()
        }
        navigationController?.pushViewController(vc, animated: true)
    }
}

extension DashboardViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int { 2 }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if section == 0 {
            let engine = Hotd0gEngine.shared
            return "\(engine.osVersionString) • \(engine.architectureName) • \(engine.lastInitializationMessage)"
        }
        return "Модули инструментов"
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? 1 : modules.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "ModuleCell", for: indexPath)
        var config = UIListContentConfiguration.subtitleCell()
        config.textProperties.color = ToolboxTheme.textPrimary
        config.secondaryTextProperties.color = ToolboxTheme.textSecondary

        if indexPath.section == 0 {
            let report = Hotd0gEngine.shared.generateCompatibilityReport()
            config.text = "Состояние Hotd0g: \(report.exploitActive ? "Активен" : "Ограниченный режим")"
            config.secondaryText = report.warnings.first ?? "Проверка совместимости выполнена"
            config.image = UIImage(systemName: "checkmark.shield.fill")
            config.imageProperties.tintColor = report.exploitActive ? ToolboxTheme.accentOrange : ToolboxTheme.accentCrimson
        } else {
            let mod = modules[indexPath.row]
            config.text = mod.title
            config.secondaryText = "Статус: \(mod.availability.rawValue)"
            config.image = UIImage(systemName: mod.sfSymbol)
            config.imageProperties.tintColor = (indexPath.row % 2 == 0) ? ToolboxTheme.accentOrange : ToolboxTheme.accentCrimson
        }

        cell.backgroundColor = ToolboxTheme.cardSurface
        cell.contentConfiguration = config
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            navigationController?.pushViewController(CompatibilityDetailViewController(), animated: true)
        } else {
            openModule(modules[indexPath.row])
        }
    }
}