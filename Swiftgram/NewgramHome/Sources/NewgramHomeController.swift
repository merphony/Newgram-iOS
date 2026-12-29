import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import TextFormat
import LocalizedPeerData
import AccountContext
import SGSimpleSettings

public enum NewgramHomeAction {
    case chat(EnginePeer)
    case savedMessages
    case contacts
    case calls
    case newGroup
    case toggleNightMode
    case link(String)
}

struct NewgramWaitingChat {
    let peer: EnginePeer
    let name: String
    let preview: String
    let time: String
    let unread: Int
    let isMuted: Bool
}

/// The home screen of Newgram Desktop as a tab: who waits for a reply and quick actions.
/// It only reads the local chat list, so opening it never sends a read receipt.
public final class NewgramHomeController: ViewController, UITableViewDataSource, UITableViewDelegate {
    private enum Section {
        case waiting
        case recommendations
    }

    private static let waitingLimit = 5
    private static let recommendationsShown = 3

    public var performAction: ((NewgramHomeAction) -> Void)?

    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: NewgramHomeStrings

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let headerView = UIView()
    private let titleLabel = UILabel()
    private let summaryLabel = UILabel()
    private let optionsButton = UIButton(type: .system)

    private var chatList: EngineChatList?
    private var waiting: [NewgramWaitingChat] = []
    private var unreadChats = 0
    private var isExpanded = false

    private var presentationDataDisposable: Disposable?
    private var chatListDisposable: Disposable?
    private var countersDisposable: Disposable?
    private var hiddenChatsObserver: NSObjectProtocol?

    public init(context: AccountContext) {
        self.context = context
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.strings = NewgramHomeStrings(languageCode: self.presentationData.strings.baseLanguageCode)

        super.init(navigationBarPresentationData: nil)

        let icon = UIImage(systemName: "house.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20.0, weight: .medium))?.withRenderingMode(.alwaysTemplate)
        self.tabBarItem.image = icon
        self.tabBarItem.selectedImage = icon
        self.applyPresentationData()

        self.scrollToTop = { [weak self] in
            guard let self, self.isNodeLoaded else {
                return
            }
            self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.contentInset.top), animated: true)
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            self.presentationData = presentationData
            self.applyPresentationData()
            self.rebuild()
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.chatListDisposable?.dispose()
        self.countersDisposable?.dispose()
        if let hiddenChatsObserver = self.hiddenChatsObserver {
            NotificationCenter.default.removeObserver(hiddenChatsObserver)
        }
    }

    private func applyPresentationData() {
        self.strings = NewgramHomeStrings(languageCode: self.presentationData.strings.baseLanguageCode)
        self.statusBar.statusBarStyle = self.presentationData.theme.rootController.statusBarStyle.style
        self.title = self.strings.title
        self.tabBarItem.title = self.strings.title
    }

    override public func loadDisplayNode() {
        self.displayNode = ASDisplayNode()

        self.titleLabel.font = Font.bold(32.0)
        self.summaryLabel.font = Font.regular(15.0)
        self.optionsButton.setImage(UIImage(systemName: "slider.horizontal.3", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19.0, weight: .medium)), for: .normal)
        self.optionsButton.addTarget(self, action: #selector(self.optionsPressed), for: .touchUpInside)
        self.headerView.addSubview(self.titleLabel)
        self.headerView.addSubview(self.summaryLabel)
        self.headerView.addSubview(self.optionsButton)

        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.register(NewgramWaitingCell.self, forCellReuseIdentifier: NewgramWaitingCell.identifier)
        self.tableView.register(NewgramRowCell.self, forCellReuseIdentifier: NewgramRowCell.identifier)
        self.tableView.tableHeaderView = self.headerView
        self.displayNode.view.addSubview(self.tableView)

        self.chatListDisposable = (self.context.engine.messages.chatList(group: .root, count: 100)
        |> deliverOnMainQueue).start(next: { [weak self] chatList in
            guard let self else {
                return
            }
            self.chatList = chatList
            self.rebuild()
        })
        self.countersDisposable = (self.context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.TotalReadCounters())
        |> deliverOnMainQueue).start(next: { [weak self] counters in
            guard let self else {
                return
            }
            self.unreadChats = max(0, Int(counters.count(for: .filtered, in: .chats, with: .all)))
            self.updateHeader()
        })
        self.hiddenChatsObserver = NotificationCenter.default.addObserver(forName: AyuGramHiddenChats.didChangeNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.rebuild()
        })

        self.rebuild()
        self.displayNodeDidLoad()
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        let top = layout.insets(options: [.statusBar]).top
        let wasAtTop = self.tableView.contentOffset.y <= -self.tableView.contentInset.top
        self.tableView.frame = CGRect(origin: .zero, size: layout.size)
        self.tableView.contentInset = UIEdgeInsets(top: top, left: 0.0, bottom: layout.intrinsicInsets.bottom + 16.0, right: 0.0)
        self.tableView.verticalScrollIndicatorInsets = self.tableView.contentInset
        if wasAtTop {
            self.tableView.contentOffset = CGPoint(x: 0.0, y: -top)
        }

        let width = layout.size.width
        let side = layout.safeInsets.left + 20.0
        self.titleLabel.frame = CGRect(x: side, y: 10.0, width: max(0.0, width - side * 2.0 - 44.0), height: 40.0)
        self.summaryLabel.frame = CGRect(x: side, y: 50.0, width: max(0.0, width - side * 2.0), height: 20.0)
        self.optionsButton.frame = CGRect(x: width - side - 38.0, y: 8.0, width: 44.0, height: 44.0)
        if self.headerView.bounds.width != width {
            self.headerView.frame = CGRect(x: 0.0, y: 0.0, width: width, height: 76.0)
            self.tableView.tableHeaderView = self.headerView
        }
    }

    private func updateHeader() {
        let list = self.presentationData.theme.list
        self.titleLabel.text = self.strings.title
        self.titleLabel.textColor = list.itemPrimaryTextColor
        self.summaryLabel.text = self.strings.summary(self.unreadChats)
        self.summaryLabel.textColor = list.itemSecondaryTextColor
        self.optionsButton.tintColor = list.itemAccentColor
        self.optionsButton.accessibilityLabel = self.strings.options
    }

    private func rebuild() {
        guard self.isNodeLoaded else {
            return
        }
        self.waiting = self.collectWaiting()
        self.tableView.backgroundColor = self.presentationData.theme.list.blocksBackgroundColor
        self.tableView.separatorColor = self.presentationData.theme.list.itemBlocksSeparatorColor
        self.updateHeader()
        self.tableView.reloadData()
    }

    private func isShownInWaiting(_ peer: EnginePeer) -> Bool {
        switch peer {
        case let .user(user):
            return NewgramHomeSettings.value(user.botInfo != nil ? .waitingBots : .waitingUsers)
        case .secretChat:
            return NewgramHomeSettings.value(.waitingUsers)
        case .legacyGroup:
            return NewgramHomeSettings.value(.waitingGroups)
        case let .channel(channel):
            if case .broadcast = channel.info {
                return NewgramHomeSettings.value(.waitingChannels)
            } else {
                return NewgramHomeSettings.value(.waitingGroups)
            }
        default:
            return false
        }
    }

    private func collectWaiting() -> [NewgramWaitingChat] {
        guard let chatList = self.chatList else {
            return []
        }
        let withMuted = NewgramHomeSettings.value(.waitingMuted)
        var result: [NewgramWaitingChat] = []
        for item in chatList.items.reversed() {
            if result.count == NewgramHomeController.waitingLimit {
                break
            }
            guard let counters = item.readCounters, counters.isUnread, withMuted || !item.isMuted else {
                continue
            }
            guard let peer = item.renderedPeer.peer, self.isShownInWaiting(peer) else {
                continue
            }
            let rawPeerId = item.renderedPeer.peerId.toInt64()
            if AyuGramHiddenChats.shared.isHidden(rawPeerId) || AyuGramHiddenChats.shared.isInVault(rawPeerId) {
                continue
            }
            // A secret chat shows the person it is with.
            let displayPeer = item.renderedPeer.chatMainPeer ?? peer
            let message = item.messages.last
            result.append(NewgramWaitingChat(
                peer: peer,
                name: displayPeer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder),
                preview: message.flatMap { self.preview($0, chat: peer) } ?? "",
                time: message.flatMap { stringForMessageTimestamp(timestamp: $0.timestamp, dateTimeFormat: self.presentationData.dateTimeFormat) } ?? "",
                unread: Int(counters.count),
                isMuted: item.isMuted
            ))
        }
        return result
    }

    private func preview(_ message: EngineMessage, chat: EnginePeer) -> String {
        if case .secretChat = chat {
            return ""
        }
        let description = descriptionStringForMessage(
            contentSettings: self.context.currentContentSettings.with { $0 },
            message: message,
            strings: self.presentationData.strings,
            nameDisplayOrder: self.presentationData.nameDisplayOrder,
            dateTimeFormat: self.presentationData.dateTimeFormat,
            accountPeerId: self.context.account.peerId
        )
        let text = foldLineBreaks(description.0.string)
        if let author = message.author, author.id != chat.id {
            return author.compactDisplayTitle + ": " + text
        }
        return text
    }

    // MARK: Table

    private var sections: [Section] {
        return NewgramHomeSettings.value(.recommendations) ? [.waiting, .recommendations] : [.waiting]
    }

    private var showsWaitingChats: Bool {
        return NewgramHomeSettings.isRevealed && !self.waiting.isEmpty
    }

    private var visibleRecommendations: [NewgramRecommendation] {
        let all = self.strings.recommendations
        return self.isExpanded ? all : Array(all.prefix(NewgramHomeController.recommendationsShown))
    }

    public func numberOfSections(in tableView: UITableView) -> Int {
        return self.sections.count
    }

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch self.sections[section] {
        case .waiting:
            return self.showsWaitingChats ? self.waiting.count : 1
        case .recommendations:
            return self.visibleRecommendations.count
        }
    }

    public func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        switch self.sections[indexPath.section] {
        case .waiting:
            return self.showsWaitingChats ? 64.0 : 48.0
        case .recommendations:
            return 58.0
        }
    }

    public func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return 44.0
    }

    public func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let theme = self.presentationData.theme
        switch self.sections[section] {
        case .waiting:
            let buttonTitle = self.waiting.isEmpty ? nil : (NewgramHomeSettings.isRevealed ? self.strings.hide : self.strings.show)
            return NewgramSectionHeader(theme: theme, title: self.strings.waiting, buttonTitle: buttonTitle, action: { [weak self] in
                NewgramHomeSettings.isRevealed = !NewgramHomeSettings.isRevealed
                self?.reload(.waiting)
            })
        case .recommendations:
            return NewgramSectionHeader(theme: theme, title: self.strings.recommended, buttonTitle: (self.isExpanded ? self.strings.less : self.strings.more) + (self.isExpanded ? " ▴" : " ▾"), action: { [weak self] in
                guard let self else {
                    return
                }
                self.isExpanded = !self.isExpanded
                self.reload(.recommendations)
            })
        }
    }

    private func reload(_ section: Section) {
        guard let index = self.sections.firstIndex(of: section) else {
            return
        }
        self.tableView.reloadSections(IndexSet(integer: index), with: .fade)
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let theme = self.presentationData.theme
        switch self.sections[indexPath.section] {
        case .waiting:
            if self.showsWaitingChats, let cell = tableView.dequeueReusableCell(withIdentifier: NewgramWaitingCell.identifier, for: indexPath) as? NewgramWaitingCell {
                cell.update(context: self.context, theme: theme, chat: self.waiting[indexPath.row])
                return cell
            }
            let cell = NewgramRowCell(style: .subtitle, reuseIdentifier: nil)
            if self.waiting.isEmpty {
                cell.update(theme: theme, symbol: "checkmark.circle.fill", title: self.strings.nobodyWaiting, text: nil)
                cell.selectionStyle = .none
            } else {
                cell.update(theme: theme, symbol: "eye.slash", title: self.strings.hidden(self.waiting.count), text: nil)
            }
            return cell
        case .recommendations:
            let item = self.visibleRecommendations[indexPath.row]
            let cell = tableView.dequeueReusableCell(withIdentifier: NewgramRowCell.identifier, for: indexPath)
            if let cell = cell as? NewgramRowCell {
                cell.update(theme: theme, symbol: item.symbol, title: item.title, text: item.text)
                cell.accessoryType = .disclosureIndicator
            }
            return cell
        }
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch self.sections[indexPath.section] {
        case .waiting:
            if self.showsWaitingChats {
                self.performAction?(.chat(self.waiting[indexPath.row].peer))
            } else if !self.waiting.isEmpty {
                NewgramHomeSettings.isRevealed = true
                self.reload(.waiting)
            }
        case .recommendations:
            self.performAction?(self.visibleRecommendations[indexPath.row].action)
        }
    }

    @objc private func optionsPressed() {
        let controller = NewgramHomeOptionsController(presentationData: self.presentationData, changed: { [weak self] in
            self?.rebuild()
        }, open: { [weak self] url in
            self?.performAction?(.link(url))
        })
        let navigation = UINavigationController(rootViewController: controller)
        navigation.overrideUserInterfaceStyle = self.presentationData.theme.overallDarkAppearance ? .dark : .light
        self.view.window?.rootViewController?.present(navigation, animated: true, completion: nil)
    }
}
