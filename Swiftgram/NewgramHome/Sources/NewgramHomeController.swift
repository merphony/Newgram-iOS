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
public final class NewgramHomeController: ViewController, UIScrollViewDelegate {
    private static let waitingLimit = 5
    private static let recommendationsShown = 3

    public var performAction: ((NewgramHomeAction) -> Void)?

    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: NewgramHomeStrings

    private let scrollView = UIScrollView()
    private let topCover = UIView()
    private let titleLabel = UILabel()
    private let summaryLabel = UILabel()
    private let optionsButton = UIButton(type: .system)
    private let waitingSection = NewgramSectionView()
    private let recommendationsSection = NewgramSectionView()
    private let noticeRow = NewgramItemRow()
    private var waitingRows: [EnginePeer.Id: NewgramWaitingRow] = [:]
    private var recommendationRows: [String: NewgramItemRow] = [:]
    private var validLayout: ContainerViewLayout?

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

        let icon = newgramTabIcon()
        self.tabBarItem.image = icon
        self.tabBarItem.selectedImage = icon
        self.applyPresentationData()

        self.scrollToTop = { [weak self] in
            guard let self, self.isNodeLoaded else {
                return
            }
            self.scrollView.setContentOffset(CGPoint(x: 0.0, y: -self.scrollView.contentInset.top), animated: true)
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
        self.waitingSection.buttonPressed = { [weak self] in
            self?.setRevealed(!NewgramHomeSettings.isRevealed)
        }
        self.recommendationsSection.buttonPressed = { [weak self] in
            guard let self else {
                return
            }
            self.isExpanded = !self.isExpanded
            self.rebuild(animated: true)
        }
        self.noticeRow.pressed = { [weak self] in
            guard let self, !self.waiting.isEmpty else {
                return
            }
            self.setRevealed(true)
        }

        self.scrollView.delegate = self
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.delaysContentTouches = false
        for view in [self.titleLabel, self.summaryLabel, self.optionsButton, self.waitingSection, self.recommendationsSection] as [UIView] {
            self.scrollView.addSubview(view)
        }
        self.displayNode.view.addSubview(self.scrollView)
        // Keeps what is scrolled up from showing through the clock and the battery.
        self.topCover.isUserInteractionEnabled = false
        self.displayNode.view.addSubview(self.topCover)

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

        self.validLayout = layout
        self.updateLayout(animated: false)
    }

    private func updateLayout(animated: Bool) {
        guard let layout = self.validLayout, self.isNodeLoaded else {
            return
        }
        if animated {
            UIView.animate(withDuration: 0.3, delay: 0.0, options: [.curveEaseInOut, .allowUserInteraction], animations: {
                self.updateLayout(animated: false)
            })
            return
        }

        let top = layout.insets(options: [.statusBar]).top
        let wasAtTop = self.scrollView.contentOffset.y <= -self.scrollView.contentInset.top
        let insets = UIEdgeInsets(top: top, left: 0.0, bottom: layout.intrinsicInsets.bottom + 16.0, right: 0.0)
        self.scrollView.frame = CGRect(origin: .zero, size: layout.size)
        if self.scrollView.contentInset != insets {
            self.scrollView.contentInset = insets
            self.scrollView.verticalScrollIndicatorInsets = insets
        }
        self.topCover.frame = CGRect(x: 0.0, y: 0.0, width: layout.size.width, height: top)

        // A column in the middle on wide screens.
        let available = layout.size.width - layout.safeInsets.left - layout.safeInsets.right - 32.0
        let width = max(0.0, min(640.0, available))
        let x = layout.safeInsets.left + 16.0 + floor((available - width) / 2.0)
        self.titleLabel.frame = CGRect(x: x + 4.0, y: 10.0, width: max(0.0, width - 56.0), height: 40.0)
        self.summaryLabel.frame = CGRect(x: x + 4.0, y: 50.0, width: max(0.0, width - 8.0), height: 20.0)
        self.optionsButton.frame = CGRect(x: x + width - 44.0, y: 8.0, width: 44.0, height: 44.0)

        var y: CGFloat = 90.0
        for section in [self.waitingSection, self.recommendationsSection] where !section.isHidden {
            let height = section.layout(width: width)
            section.frame = CGRect(x: x, y: y, width: width, height: height)
            y += height + 24.0
        }
        self.scrollView.contentSize = CGSize(width: layout.size.width, height: max(0.0, y - 24.0))
        if wasAtTop {
            self.scrollView.contentOffset = CGPoint(x: 0.0, y: -top)
        }
        self.updateTopCover()
    }

    private func updateTopCover() {
        let scrolled = self.scrollView.contentOffset.y + self.scrollView.contentInset.top
        self.topCover.alpha = max(0.0, min(1.0, scrolled / 8.0))
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.updateTopCover()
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

    private func setRevealed(_ value: Bool) {
        NewgramHomeSettings.isRevealed = value
        self.rebuild(animated: true)
    }

    private func rebuild(animated: Bool = false) {
        guard self.isNodeLoaded else {
            return
        }
        let theme = self.presentationData.theme
        self.waiting = self.collectWaiting()
        self.displayNode.view.backgroundColor = theme.list.blocksBackgroundColor
        self.topCover.backgroundColor = theme.list.blocksBackgroundColor
        self.updateHeader()
        UIView.performWithoutAnimation {
            self.updateWaiting(theme: theme)
            self.updateRecommendations(theme: theme)
        }
        self.updateLayout(animated: animated)
    }

    private func updateWaiting(theme: PresentationTheme) {
        var rows: [(view: NewgramPressableRow, height: CGFloat)] = []
        var kept: [EnginePeer.Id: NewgramWaitingRow] = [:]
        if NewgramHomeSettings.isRevealed {
            for chat in self.waiting {
                // A chat keeps its row, so its avatar is not loaded again on every update.
                let row = self.waitingRows[chat.peer.id] ?? NewgramWaitingRow()
                row.update(context: self.context, theme: theme, chat: chat)
                row.pressed = { [weak self] in
                    self?.performAction?(.chat(chat.peer))
                }
                kept[chat.peer.id] = row
                rows.append((view: row, height: NewgramWaitingRow.height))
            }
        }
        self.waitingRows = kept
        if rows.isEmpty {
            if self.waiting.isEmpty {
                self.noticeRow.update(theme: theme, symbol: "checkmark", color: 0x34C759, title: self.strings.nobodyWaiting, text: nil, hasArrow: false)
            } else {
                self.noticeRow.update(theme: theme, symbol: "eye.slash.fill", color: 0x8E8E93, title: self.strings.hidden(self.waiting.count), text: nil, hasArrow: false)
            }
            self.noticeRow.isEnabled = !self.waiting.isEmpty
            rows.append((view: self.noticeRow, height: NewgramItemRow.height(text: nil)))
        }
        let buttonTitle = self.waiting.isEmpty ? nil : (NewgramHomeSettings.isRevealed ? self.strings.hide : self.strings.show)
        self.waitingSection.update(theme: theme, title: self.strings.waiting, buttonTitle: buttonTitle, rows: rows)
    }

    private func updateRecommendations(theme: PresentationTheme) {
        self.recommendationsSection.isHidden = !NewgramHomeSettings.value(.recommendations)
        let all = self.strings.recommendations
        let shown = self.isExpanded ? all : Array(all.prefix(NewgramHomeController.recommendationsShown))
        var rows: [(view: NewgramPressableRow, height: CGFloat)] = []
        for item in shown {
            let row: NewgramItemRow
            if let current = self.recommendationRows[item.symbol] {
                row = current
            } else {
                row = NewgramItemRow()
                self.recommendationRows[item.symbol] = row
            }
            row.update(theme: theme, symbol: item.symbol, color: item.color, title: item.title, text: item.text, hasArrow: true)
            row.pressed = { [weak self] in
                self?.performAction?(item.action)
            }
            rows.append((view: row, height: NewgramItemRow.height(text: item.text)))
        }
        self.recommendationsSection.update(theme: theme, title: self.strings.recommended, buttonTitle: self.isExpanded ? self.strings.less : self.strings.more, rows: rows)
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

    @objc private func optionsPressed() {
        let controller = NewgramHomeOptionsController(presentationData: self.presentationData, accountId: newgramAccountId(self.context), changed: { [weak self] in
            self?.rebuild()
        }, open: { [weak self] url in
            self?.performAction?(.link(url))
        })
        let navigation = UINavigationController(rootViewController: controller)
        navigation.overrideUserInterfaceStyle = self.presentationData.theme.overallDarkAppearance ? .dark : .light
        self.view.window?.rootViewController?.present(navigation, animated: true, completion: nil)
    }
}
