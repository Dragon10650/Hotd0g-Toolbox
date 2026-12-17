import UIKit

final class DashboardViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private struct ToolItem {
        let title: String
        let subtitle: String
        let makeController: () -> UIViewController
    }

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var items: [ToolItem] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Hotd0g Toolbox"
        view.backgroundColor = ToolboxTheme.background
        view.overrideUserInterfaceStyle = .dark

        items = [
            ToolItem(
                title: "Совместимость Hotd0g",
                subtitle: "hd_connect, hd_identity, маршруты grant / fid / photos",
                makeController: { CompatibilityDetailViewController() }
            ),
            ToolItem(
                title: "File Manager",
                subtitle: "Навигация, hd_list, hd_read, бэкапы, копирование, перемещение, правка и удаление",
                makeController: { FileManagerBrowserViewController() }
            ),
            ToolItem(
                title: "Tendies Manager",
                subtitle: "Пакеты .tendies для PosterBoard",
                makeController: { TendiesManagerViewController() }
            ),
            ToolItem(
                title: "MobileGestalt Editor",
                subtitle: "Записи конфигурации MobileGestalt",
                makeController: { MobileGestaltEditorViewController() }
            ),
            ToolItem(
                title: "Passcode Customizer",
                subtitle: "Темы и пресеты экрана пароля",
                makeController: { PasscodeCustomizerViewController() }
            ),
            ToolItem(
                title: "Preferences Editor",
                subtitle: "Редактор .plist в разрешённых директориях",
                makeController: { PreferencesEditorViewController() }
            ),
            ToolItem(
                title: "App Data Manager",
                subtitle: "Обнаруженные контейнеры приложений",
                makeController: { AppDataManagerViewController() }
            ),
            ToolItem(
                title: "Backup & Restore",
                subtitle: "Сохранённые резервные копии",
                makeController: { BackupRestoreViewController() }
            ),
            ToolItem(
                title: "Settings",
                subtitle: "Состояние движка и параметры ОС",
                makeController: { ToolboxSettingsViewController() }
            )
        ]

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = ToolboxTheme.background
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "ToolCell")

        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "ToolCell", for: indexPath)
        let item = items[indexPath.row]
        var config = cell.defaultContentConfiguration()
        config.text = item.title
        config.textProperties.color = ToolboxTheme.textPrimary
        config.textProperties.font = .systemFont(ofSize: 16, weight: .semibold)
        config.secondaryText = item.subtitle
        config.secondaryTextProperties.color = .secondaryLabel
        config.secondaryTextProperties.font = .systemFont(ofSize: 12)
        cell.contentConfiguration = config
        cell.backgroundColor = ToolboxTheme.cardSurface
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let vc = items[indexPath.row].makeController()
        navigationController?.pushViewController(vc, animated: true)
    }
}
