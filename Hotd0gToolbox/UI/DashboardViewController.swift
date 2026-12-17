import UIKit

final class DashboardViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private struct ToolItem {
        let title: String
        let subtitle: String
        let iconName: String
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
                iconName: "checkmark.shield",
                makeController: { CompatibilityDetailViewController() }
            ),
            ToolItem(
                title: "Файловый менеджер",
                subtitle: "Навигация, hd_list, hd_read, бэкапы, копирование, перемещение, правка и удаление",
                iconName: "folder",
                makeController: { FileManagerBrowserViewController() }
            ),
            ToolItem(
                title: "Менеджер Tendies",
                subtitle: "Пакеты .tendies для PosterBoard",
                iconName: "square.stack.3d.up",
                makeController: { TendiesManagerViewController() }
            ),
            ToolItem(
                title: "Редактор MobileGestalt",
                subtitle: "Записи конфигурации MobileGestalt",
                iconName: "slider.horizontal.3",
                makeController: { MobileGestaltEditorViewController() }
            ),
            ToolItem(
                title: "Настройка экрана пароля",
                subtitle: "Темы и пресеты экрана пароля",
                iconName: "lock.rectangle.on.rectangle",
                makeController: { PasscodeCustomizerViewController() }
            ),
            ToolItem(
                title: "Редактор настроек",
                subtitle: "Редактор .plist в разрешённых директориях",
                iconName: "doc.text",
                makeController: { PreferencesEditorViewController() }
            ),
            ToolItem(
                title: "Данные приложений",
                subtitle: "Обнаруженные контейнеры приложений",
                iconName: "app.badge.checkmark",
                makeController: { AppDataManagerViewController() }
            ),
            ToolItem(
                title: "Резервные копии",
                subtitle: "Сохранённые резервные копии",
                iconName: "externaldrive.badge.timemachine",
                makeController: { BackupRestoreViewController() }
            ),
            ToolItem(
                title: "Параметры",
                subtitle: "Состояние движка и параметры ОС",
                iconName: "gearshape",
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
        config.image = UIImage(systemName: item.iconName)
        config.imageProperties.tintColor = ToolboxTheme.accentOrange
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
