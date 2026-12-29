import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode

/// A chat in the "Waiting for a reply" card.
final class NewgramWaitingCell: UITableViewCell {
    static let identifier = "waiting"

    private let avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 17.0))
    private let nameLabel = UILabel()
    private let previewLabel = UILabel()
    private let timeLabel = UILabel()
    private let badgeLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .default, reuseIdentifier: reuseIdentifier)

        self.avatarNode.isUserInteractionEnabled = false
        self.contentView.addSubview(self.avatarNode.view)
        self.nameLabel.font = Font.semibold(16.0)
        self.previewLabel.font = Font.regular(14.0)
        self.timeLabel.font = Font.regular(13.0)
        self.timeLabel.textAlignment = .right
        self.badgeLabel.font = Font.medium(13.0)
        self.badgeLabel.textAlignment = .center
        self.badgeLabel.clipsToBounds = true
        for label in [self.nameLabel, self.previewLabel, self.timeLabel, self.badgeLabel] {
            self.contentView.addSubview(label)
        }
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func update(context: AccountContext, theme: PresentationTheme, chat: NewgramWaitingChat) {
        let list = theme.list
        self.backgroundColor = list.itemBlocksBackgroundColor
        self.nameLabel.textColor = list.itemPrimaryTextColor
        self.previewLabel.textColor = list.itemSecondaryTextColor
        self.timeLabel.textColor = list.itemSecondaryTextColor
        self.badgeLabel.textColor = list.itemCheckColors.foregroundColor
        self.badgeLabel.backgroundColor = chat.isMuted ? list.itemSecondaryTextColor : list.itemAccentColor

        self.nameLabel.text = chat.name
        self.previewLabel.text = chat.preview
        self.timeLabel.text = chat.time
        self.badgeLabel.text = chat.unread > 999 ? "999+" : (chat.unread == 0 ? "" : "\(chat.unread)")

        let size = CGSize(width: 44.0, height: 44.0)
        self.avatarNode.frame = CGRect(origin: CGPoint(x: 14.0, y: 10.0), size: size)
        self.avatarNode.setPeer(context: context, theme: theme, peer: chat.peer, displayDimensions: size)
        self.accessibilityLabel = [chat.name, chat.preview, chat.time].filter { !$0.isEmpty }.joined(separator: ", ")
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let width = self.contentView.bounds.width
        let left: CGFloat = 70.0
        let right: CGFloat = 14.0
        let timeWidth = ceil(self.timeLabel.sizeThatFits(CGSize(width: 100.0, height: 20.0)).width)
        self.timeLabel.frame = CGRect(x: width - right - timeWidth, y: 12.0, width: timeWidth, height: 20.0)
        self.nameLabel.frame = CGRect(x: left, y: 11.0, width: max(0.0, width - left - right - timeWidth - 8.0), height: 21.0)

        let badgeTextWidth = ceil(self.badgeLabel.sizeThatFits(CGSize(width: 100.0, height: 20.0)).width)
        let badgeWidth = badgeTextWidth == 0.0 ? 10.0 : max(20.0, badgeTextWidth + 11.0)
        let badgeHeight: CGFloat = badgeTextWidth == 0.0 ? 10.0 : 20.0
        self.badgeLabel.frame = CGRect(x: width - right - badgeWidth, y: 43.0 - badgeHeight / 2.0, width: badgeWidth, height: badgeHeight)
        self.badgeLabel.layer.cornerRadius = badgeHeight / 2.0
        self.previewLabel.frame = CGRect(x: left, y: 33.0, width: max(0.0, width - left - right - badgeWidth - 8.0), height: 20.0)
    }
}

/// A recommendation, an option or a link: an icon tile, a title and a line of text.
final class NewgramRowCell: UITableViewCell {
    static let identifier = "row"

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .subtitle, reuseIdentifier: reuseIdentifier)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func update(theme: PresentationTheme, symbol: String?, title: String, text: String?, isAction: Bool = false) {
        let list = theme.list
        self.backgroundColor = list.itemBlocksBackgroundColor
        self.textLabel?.font = Font.regular(16.0)
        self.textLabel?.text = title
        self.textLabel?.textColor = isAction ? list.itemAccentColor : list.itemPrimaryTextColor
        self.detailTextLabel?.font = Font.regular(13.0)
        self.detailTextLabel?.text = text
        self.detailTextLabel?.textColor = list.itemSecondaryTextColor
        self.imageView?.tintColor = list.itemAccentColor
        self.imageView?.image = symbol.flatMap { name in
            return UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19.0, weight: .medium))
        }
        self.accessoryView = nil
        self.accessoryType = .none
        self.selectionStyle = .default
    }
}

/// A section title with a button on the right.
final class NewgramSectionHeader: UIView {
    private let label = UILabel()
    private let button = UIButton(type: .system)
    private let action: (() -> Void)?

    init(theme: PresentationTheme, title: String, buttonTitle: String?, action: (() -> Void)?) {
        self.action = action
        super.init(frame: .zero)

        self.label.text = title
        self.label.font = Font.semibold(17.0)
        self.label.textColor = theme.list.itemPrimaryTextColor
        self.addSubview(self.label)
        if let buttonTitle {
            self.button.setTitle(buttonTitle, for: .normal)
            self.button.setTitleColor(theme.list.itemAccentColor, for: .normal)
            self.button.titleLabel?.font = Font.regular(15.0)
            self.button.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
            self.addSubview(self.button)
        }
    }

    required init?(coder: NSCoder) {
        return nil
    }

    @objc private func pressed() {
        self.action?()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // An inset grouped table insets its rows, not its headers.
        let inset: CGFloat = 20.0
        let buttonWidth = self.button.superview == nil ? 0.0 : ceil(self.button.sizeThatFits(CGSize(width: 160.0, height: 44.0)).width)
        self.button.frame = CGRect(x: self.bounds.width - inset - buttonWidth, y: self.bounds.height - 38.0, width: buttonWidth, height: 34.0)
        self.label.frame = CGRect(x: inset, y: self.bounds.height - 34.0, width: max(0.0, self.bounds.width - inset * 2.0 - buttonWidth - 8.0), height: 26.0)
    }
}
