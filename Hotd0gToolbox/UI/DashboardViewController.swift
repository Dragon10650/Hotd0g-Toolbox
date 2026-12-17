import UIKit

final class DashboardViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private struct MenuItem {
        let title: String
        let subtitle: String
        let makeController: () -> UIViewController
    }

    private let statusBanner = UILabel()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var items: [MenuItem] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Hotd0g Toolbox"
        view.backgroundColor = .black

        statusBanner.translatesAutoresizingMaskIntoConstraints = false
        statusBanner.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
        statusBanner.textColor = .systemGreen
        statusBanner.backgroundColor = UIColor(white: 0.12, alpha: 1)
        statusBanner.numberOfLines = 3
        statusBanner.layer.cornerRadius = 10
        statusBanner.clipsToBounds = true

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .black
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "DashboardCell")

        view.addSubview(statusBanner)
        view.addSubview(tableView)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            statusBanner.topAnchor.constraint(equalTo: guide.topAnchor, constant: 10),
            statusBanner.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 14),
            statusBanner.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -14),

            tableView.topAnchor.constraint(equalTo: statusBanner.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: guide.bottomAnchor)
        ])

        items = [
            MenuItem(
                title: "Совместимость Hotd0g",
                subtitle: "Проверка hd_connect, hd_identity, маршрутов grant / fid / photos и путей",
                makeController: { CompatibilityDetailViewController() }
            ),
            MenuItem(
                title: "File Manager",
                subtitle: "Навигация, hd_list, hd_read, бэкапы, копирование, перемещение, правка и удаление",
                makeController: { FileManagerBrowserViewController() }
            )
        ]

        refreshStatusBanner()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshStatusBanner()
    }

        private func refreshStatusBanner() {
        let engine = Hotd0gEngine.shared
        let activeTag = engine.isExploitActive ? "ACTIVE" : "SAFE MODE"
        let arch = engine.generateCompatibilityReport().architecture
        statusBanner.text = " [\(activeTag)] \(engine.osVersionString) (\(arch))\n \(engine.lastInitializationMessage)"
        statusBanner.textColor = engine.isExploitActive ? .systemGreen : .systemOrange
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "DashboardCell", for: indexPath)
        let item = items[indexPath.row]
        var config = cell.defaultContentConfiguration()
        config.text = item.title
        config.textProperties.color = .white
        config.textProperties.font = .systemFont(ofSize: 16, weight: .semibold)
        config.secondaryText = item.subtitle
        config.secondaryTextProperties.color = .lightGray
        config.secondaryTextProperties.font = .systemFont(ofSize: 12)
        cell.contentConfiguration = config
        cell.backgroundColor = UIColor(white: 0.12, alpha: 1)
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let vc = items[indexPath.row].makeController()
        navigationController?.pushViewController(vc, animated: true)
    }
}
