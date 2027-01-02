import Foundation
import UIKit
import TelegramPresentationData
import SGSimpleSettings

/// What the home screen shows, and who makes Newgram.
final class NewgramHomeOptionsController: UITableViewController {
    private let presentationData: PresentationData
    private let strings: NewgramHomeStrings
    private let changed: () -> Void
    private let open: (String) -> Void
    private let accountId: Int64
    private var identityObserver: NSObjectProtocol?

    private let waitingOptions: [NewgramHomeOption] = [.waitingUsers, .waitingGroups, .waitingChannels, .waitingBots, .waitingMuted]
    private let links: [(title: String, text: String, url: String)]

    init(presentationData: PresentationData, accountId: Int64, changed: @escaping () -> Void, open: @escaping (String) -> Void) {
        let strings = NewgramHomeStrings(languageCode: presentationData.strings.baseLanguageCode)
        self.presentationData = presentationData
        self.strings = strings
        self.changed = changed
        self.accountId = accountId
        self.open = open
        self.links = [
            (strings.author, NewgramInfo.author, NewgramInfo.authorUrl),
            (strings.channel, "@NewgramDesktop", NewgramInfo.channelUrl),
            (strings.source, "merphony/Newgram-iOS", NewgramInfo.sourceUrl),
            (strings.base, "AyuGram iOS, Swiftgram", NewgramInfo.baseUrl)
        ]
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let list = self.presentationData.theme.list
        self.title = self.strings.options
        self.view.tintColor = list.itemAccentColor
        self.tableView.backgroundColor = list.blocksBackgroundColor
        self.tableView.separatorColor = list.itemBlocksSeparatorColor
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.donePressed))
        self.identityObserver = NotificationCenter.default.addObserver(forName: NewgramIdentity.didChange, object: nil, queue: .main, using: { [weak self] _ in
            self?.tableView.reloadData()
        })
    }

    deinit {
        if let identityObserver = self.identityObserver {
            NotificationCenter.default.removeObserver(identityObserver)
        }
    }

    @objc private func donePressed() {
        self.dismiss(animated: true, completion: nil)
    }

    private func option(at indexPath: IndexPath) -> NewgramHomeOption {
        return indexPath.section == 0 ? self.waitingOptions[indexPath.row] : .recommendations
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 4
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0:
            return self.waitingOptions.count
        case 1:
            return 1
        case 2:
            return 2
        default:
            return self.links.count
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0:
            return self.strings.waitingInfo
        case 1:
            return nil
        case 2:
            return self.strings.identity
        default:
            return self.strings.about
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        return section == 2 ? self.strings.identityInfo : nil
    }

    private var own: NewgramIdentity.Own? {
        return NewgramIdentity.shared.own(accountId: self.accountId)
    }

    private func identityCell(row: Int) -> UITableViewCell {
        let theme = self.presentationData.theme
        let cell = NewgramRowCell(style: .subtitle, reuseIdentifier: nil)
        switch row {
        case 0:
            let text = self.own.flatMap { ($0.isOwner ? self.strings.identityOwner : "NewGram") + " · UID \($0.uid)" }
            cell.update(theme: theme, title: self.strings.identityMine, text: text ?? self.strings.identityNone)
        default:
            cell.update(theme: theme, title: self.strings.identityShow, text: nil)
            cell.selectionStyle = .none
            let toggle = UISwitch()
            toggle.isOn = self.own.flatMap { !$0.isHidden } ?? false
            toggle.onTintColor = theme.list.itemAccentColor
            toggle.addAction(UIAction(handler: { [weak self, weak toggle] _ in
                guard let self, let toggle else {
                    return
                }
                NewgramIdentity.shared.setHidden(!toggle.isOn, accountId: self.accountId)
            }), for: .valueChanged)
            cell.accessoryView = toggle
        }
        return cell
    }

    private func identitySelected(row: Int) {
        if row == 0, let own = self.own {
            UIPasteboard.general.string = "\(own.uid)"
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 2 {
            return self.identityCell(row: indexPath.row)
        }
        let theme = self.presentationData.theme
        let cell = NewgramRowCell(style: .subtitle, reuseIdentifier: nil)
        if indexPath.section == 3 {
            let link = self.links[indexPath.row]
            cell.update(theme: theme, title: link.title, text: link.text)
            cell.accessoryType = .disclosureIndicator
            return cell
        }
        let option = self.option(at: indexPath)
        cell.update(theme: theme, title: self.strings.name(option), text: nil)
        cell.selectionStyle = .none
        let toggle = UISwitch()
        toggle.isOn = NewgramHomeSettings.value(option)
        toggle.onTintColor = theme.list.itemAccentColor
        toggle.addAction(UIAction(handler: { [weak self, weak toggle] _ in
            guard let self, let toggle else {
                return
            }
            NewgramHomeSettings.set(option, toggle.isOn)
            self.changed()
        }), for: .valueChanged)
        cell.accessoryView = toggle
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 2 {
            self.identitySelected(row: indexPath.row)
            return
        }
        guard indexPath.section == 3 else {
            return
        }
        let url = self.links[indexPath.row].url
        self.dismiss(animated: true, completion: { [open = self.open] in
            open(url)
        })
    }
}
