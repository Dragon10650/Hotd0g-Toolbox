import UIKit

final class DashboardViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private struct ToolItem {
        let title: String
        let subtitle: String
        let iconName: String
        let makeController: () -> UIViewController
    }

    private let headerCard = UILabel()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var items: [ToolItem] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Hotd0g Toolbox"
        view.backgroundColor = ToolboxTheme.background
        view.overrideUserInterfaceStyle = .dark

        headerCard.translatesAutoresizingMaskIntoConstraints = false
        headerCard.backgroundColor = ToolboxTheme.cardSurface
        headerCard.textColor = ToolboxTheme.textPrimary
        headerCard.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        headerCard.numberOfLines = 0
        headerCard.layer.cornerRadius = 10
        headerCard.clipsToBounds = true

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

        view.addSubview(headerCard)
        view.addSubview(tableView)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            headerCard.topAnchor.constraint(equalTo: guide.topAnchor, constant: 10),
            headerCard.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            headerCard.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: headerCard.bottomAnchor, constant: 6),
            tableView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: guide.bottomAnchor)
        ])

        refreshHeaderCard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshHeaderCard()
    }

    private func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(validatingUTF8: $0) ?? UIDevice.current.model
            }
        }
    }

    private func refreshHeaderCard() {
        let engine = Hotd0gEngine.shared
        let deviceName = UIDevice.current.name
        let modelId = machineIdentifier()
        let osText = engine.osVersionString
        let initStatus = engine.lastInitializationMessage
        let activeText = engine.isExploitActive ? "ДА (активен)" : "НЕТ / ограниченный режим"

        headerCard.text = """
         Устройство: \(deviceName)
         Модель: \(modelId) (\(UIDevice.current.model))
         ОС: \(osText)
         Эксплойт инициализирован: \(initStatus)
         Эксплойт работает: \(activeText)
        """
        headerCard.textColor = engine.isExploitActive ? ToolboxTheme.textPrimary : .systemOrange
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
