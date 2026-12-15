import UIKit

private struct ToolboxModuleItem {
    let title: String
    let subtitle: String
    let iconName: String
    let accent: UIColor
    let builder: () -> UIViewController
}

final class DashboardViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let statusCard = UIView()
    private let statusHeaderLabel = UILabel()
    private let statusBodyLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)

    private lazy var modules: [ToolboxModuleItem] = [
        ToolboxModuleItem(
            title: "Файловый менеджер",
            subtitle: "Просмотр каталогов, hd_list / hd_read, копирование, изменение и бэкапы",
            iconName: "folder.fill",
            accent: CyberTheme.neonCyan,
            builder: { FileManagerBrowserViewController(initialPath: "/private/var/mobile/Media/DCIM") }
        ),
        ToolboxModuleItem(
            title: "Резервные копии",
            subtitle: "Сохранённые снимки файлов в App Documents/Hotd0gBackups",
            iconName: "externaldrive.fill.badge.checkmark",
            accent: CyberTheme.neonMint,
            builder: {
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
                let backups = (docs as NSString).appendingPathComponent("Hotd0gBackups")
                return FileManagerBrowserViewController(initialPath: backups)
            }
        ),
        ToolboxModuleItem(
            title: "Общие документы iCloud",
            subtitle: "Быстрый переход в /private/var/mobile/Library/Mobile Documents",
            iconName: "icloud.fill",
            accent: CyberTheme.neonCyan,
            builder: { FileManagerBrowserViewController(initialPath: "/private/var/mobile/Library/Mobile Documents") }
        ),
        ToolboxModuleItem(
            title: "Песочница приложения",
            subtitle: "Локальные каталоги Documents, Library и tmp текущего контейнера",
            iconName: "shippingbox.fill",
            accent: CyberTheme.neonMint,
            builder: {
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? NSHomeDirectory()
                return FileManagerBrowserViewController(initialPath: docs)
            }
        )
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Hotd0g Toolbox"
        view.backgroundColor = CyberTheme.background

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Совместимость",
            style: .plain,
            target: self,
            action: #selector(openCompatibility)
        )

        setupStatusHeader()
        setupTableView()
        refreshEngineBanner()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshEngineBanner()
    }

    private func setupStatusHeader() {
        CyberTheme.styleCard(statusCard, highlighted: true)
        statusCard.translatesAutoresizingMaskIntoConstraints = false

        let tap = UITapGestureRecognizer(target: self, action: #selector(openCompatibility))
        statusCard.addGestureRecognizer(tap)
        statusCard.isUserInteractionEnabled = true

        statusHeaderLabel.translatesAutoresizingMaskIntoConstraints = false
        statusHeaderLabel.font = .monospacedSystemFont(ofSize: 12, weight: .bold)
        statusHeaderLabel.textColor = CyberTheme.neonCyan

        statusBodyLabel.translatesAutoresizingMaskIntoConstraints = false
        statusBodyLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        statusBodyLabel.textColor = CyberTheme.textPrimary
        statusBodyLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [statusHeaderLabel, statusBodyLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 6

        statusCard.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: statusCard.topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: statusCard.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: statusCard.trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: statusCard.bottomAnchor, constant: -14)
        ])

        view.addSubview(statusCard)
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            statusCard.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
            statusCard.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            statusCard.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16)
        ])
    }

    private func setupTableView() {
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = CyberTheme.background
        tableView.separatorStyle = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(CyberModuleCell.self, forCellReuseIdentifier: CyberModuleCell.reuseID)

        view.addSubview(tableView)
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: statusCard.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: guide.bottomAnchor)
        ])
    }

    private func refreshEngineBanner() {
        let engine = Hotd0gEngine.shared
        let ident = engine.fetchIdentity()
        let os = (ident["os"] as? String) ?? UIDevice.current.systemVersion
        let machine = (ident["machine"] as? String) ?? UIDevice.current.model
        let uid = ident["uid"].map { "\($0)" } ?? "501"
        let state = engine.isExploitActive ? "АКТИВЕН" : "ОЖИДАНИЕ"

        statusHeaderLabel.text = "ЯДРО HOTD0G // \(state)"
        statusBodyLabel.text = "Устройство: \(machine) • iOS \(os) • UID \(uid)\n\(engine.lastInitializationMessage)"
    }

    @objc private func openCompatibility() {
        let vc = CompatibilityDetailViewController()
        navigationController?.pushViewController(vc, animated: true)
    }

    // MARK: - UITableViewDataSource

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        modules.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: CyberModuleCell.reuseID,
            for: indexPath
        ) as? CyberModuleCell else {
            return UITableViewCell()
        }
        cell.configure(with: modules[indexPath.row])
        return cell
    }

    // MARK: - UITableViewDelegate

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let targetVC = modules[indexPath.row].builder()
        navigationController?.pushViewController(targetVC, animated: true)
    }
}

private final class CyberModuleCell: UITableViewCell {
    static let reuseID = "CyberModuleCell"

    private let cardView = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevronView = UIImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        CyberTheme.styleCard(cardView, highlighted: false)
        cardView.translatesAutoresizingMaskIntoConstraints = false

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .monospacedSystemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = CyberTheme.textPrimary

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = CyberTheme.textSecondary
        subtitleLabel.numberOfLines = 2

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.image = UIImage(systemName: "chevron.right")
        chevronView.tintColor = CyberTheme.neonCyan
        chevronView.contentMode = .scaleAspectFit

        let textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis = .vertical
        textStack.spacing = 4

        contentView.addSubview(cardView)
        cardView.addSubview(iconView)
        cardView.addSubview(textStack)
        cardView.addSubview(chevronView)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),

            iconView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            textStack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 12),
            textStack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            textStack.trailingAnchor.constraint(equalTo: chevronView.leadingAnchor, constant: -10),
            textStack.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -12),

            chevronView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),
            chevronView.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            chevronView.widthAnchor.constraint(equalToConstant: 12),
            chevronView.heightAnchor.constraint(equalToConstant: 16)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: ToolboxModuleItem) {
        iconView.image = UIImage(systemName: item.iconName)
        iconView.tintColor = item.accent
        titleLabel.text = item.title
        subtitleLabel.text = item.subtitle
        cardView.layer.borderColor = item.accent.withAlphaComponent(0.30).cgColor
    }
}
