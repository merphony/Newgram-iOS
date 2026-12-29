import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode

/// A white symbol on a colored tile. Every tile has the same size, so the texts beside them line up.
func newgramTile(symbol: String, color: UInt32, side: CGFloat = 32.0) -> UIImage {
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
        UIColor(rgb: color).setFill()
        UIBezierPath(roundedRect: CGRect(x: 0.0, y: 0.0, width: side, height: side), cornerRadius: side * 0.28).fill()
        newgramDrawSymbol(symbol, pointSize: side * 0.5, weight: .semibold, color: .white, in: CGSize(width: side, height: side))
    }
}

/// The tab icon on the 30-point canvas the other tabs use.
func newgramTabIcon() -> UIImage {
    let size = CGSize(width: 30.0, height: 30.0)
    return UIGraphicsImageRenderer(size: size).image { _ in
        newgramDrawSymbol("house.fill", pointSize: 20.0, weight: .medium, color: .black, in: size)
    }.withRenderingMode(.alwaysTemplate)
}

private func newgramDrawSymbol(_ name: String, pointSize: CGFloat, weight: UIImage.SymbolWeight, color: UIColor, in size: CGSize) {
    guard let symbol = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight))?.withTintColor(color, renderingMode: .alwaysOriginal) else {
        return
    }
    let fit = min(1.0, min(size.width / max(1.0, symbol.size.width), size.height / max(1.0, symbol.size.height)))
    let drawn = CGSize(width: symbol.size.width * fit, height: symbol.size.height * fit)
    symbol.draw(in: CGRect(x: (size.width - drawn.width) / 2.0, y: (size.height - drawn.height) / 2.0, width: drawn.width, height: drawn.height))
}

/// A row that can be pressed, with a line above it.
class NewgramPressableRow: UIControl {
    let separator = UIView()
    var pressed: (() -> Void)?
    private var highlightColor: UIColor = .clear

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.separator.isUserInteractionEnabled = false
        self.addSubview(self.separator)
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.addTarget(self, action: #selector(self.rowPressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func updateColors(theme: PresentationTheme) {
        self.separator.backgroundColor = theme.list.itemBlocksSeparatorColor
        self.highlightColor = theme.list.itemHighlightedBackgroundColor
    }

    override var isHighlighted: Bool {
        didSet {
            self.backgroundColor = self.isHighlighted ? self.highlightColor : .clear
        }
    }

    @objc private func rowPressed() {
        self.pressed?()
    }

    func layoutSeparator(left: CGFloat) {
        self.separator.frame = CGRect(x: left, y: 0.0, width: max(0.0, self.bounds.width - left), height: UIScreenPixel)
    }
}

/// A chat that waits for a reply.
final class NewgramWaitingRow: NewgramPressableRow {
    static let height: CGFloat = 66.0

    private let avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 18.0))
    private let nameLabel = UILabel()
    private let previewLabel = UILabel()
    private let timeLabel = UILabel()
    private let badgeView = UIView()
    private let badgeLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.avatarNode.isUserInteractionEnabled = false
        self.avatarNode.frame = CGRect(x: 14.0, y: 10.0, width: 46.0, height: 46.0)
        self.addSubview(self.avatarNode.view)
        self.nameLabel.font = Font.semibold(16.0)
        self.previewLabel.font = Font.regular(14.0)
        self.timeLabel.font = Font.regular(13.0)
        self.badgeLabel.font = Font.medium(13.0)
        self.badgeLabel.textAlignment = .center
        self.badgeView.isUserInteractionEnabled = false
        self.addSubview(self.nameLabel)
        self.addSubview(self.previewLabel)
        self.addSubview(self.timeLabel)
        self.addSubview(self.badgeView)
        self.badgeView.addSubview(self.badgeLabel)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func update(context: AccountContext, theme: PresentationTheme, chat: NewgramWaitingChat) {
        let list = theme.list
        self.updateColors(theme: theme)
        self.nameLabel.textColor = list.itemPrimaryTextColor
        self.previewLabel.textColor = list.itemSecondaryTextColor
        self.timeLabel.textColor = list.itemSecondaryTextColor
        self.badgeLabel.textColor = list.itemCheckColors.foregroundColor
        self.badgeView.backgroundColor = chat.isMuted ? list.itemSecondaryTextColor : list.itemAccentColor

        self.nameLabel.text = chat.name
        self.previewLabel.text = chat.preview
        self.timeLabel.text = chat.time
        self.badgeLabel.text = chat.unread > 999 ? "999+" : (chat.unread == 0 ? "" : "\(chat.unread)")
        self.avatarNode.setPeer(context: context, theme: theme, peer: chat.peer, displayDimensions: CGSize(width: 46.0, height: 46.0))
        self.accessibilityLabel = [chat.name, chat.preview, chat.time].filter { !$0.isEmpty }.joined(separator: ", ")
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let width = self.bounds.width
        let left: CGFloat = 72.0
        let right: CGFloat = 14.0
        self.layoutSeparator(left: left)

        let timeWidth = ceil(self.timeLabel.sizeThatFits(CGSize(width: 100.0, height: 20.0)).width)
        self.timeLabel.frame = CGRect(x: width - right - timeWidth, y: 13.0, width: timeWidth, height: 20.0)
        self.nameLabel.frame = CGRect(x: left, y: 12.0, width: max(0.0, width - left - right - timeWidth - 8.0), height: 21.0)

        let hasNumber = !(self.badgeLabel.text ?? "").isEmpty
        let numberWidth = ceil(self.badgeLabel.sizeThatFits(CGSize(width: 100.0, height: 20.0)).width)
        let badgeHeight: CGFloat = hasNumber ? 20.0 : 10.0
        let badgeWidth: CGFloat = hasNumber ? max(20.0, numberWidth + 11.0) : 10.0
        self.badgeView.frame = CGRect(x: width - right - badgeWidth, y: 44.0 - badgeHeight / 2.0, width: badgeWidth, height: badgeHeight)
        self.badgeView.layer.cornerRadius = badgeHeight / 2.0
        self.badgeLabel.frame = self.badgeView.bounds
        self.previewLabel.frame = CGRect(x: left, y: 34.0, width: max(0.0, width - left - right - badgeWidth - 8.0), height: 20.0)
    }
}

/// An icon tile, a title and, where there is one, a line under it.
final class NewgramItemRow: NewgramPressableRow {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let textLabel = UILabel()
    private let arrowView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.titleLabel.font = Font.regular(16.0)
        self.textLabel.font = Font.regular(13.0)
        self.arrowView.contentMode = .center
        self.arrowView.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13.0, weight: .semibold))
        self.addSubview(self.iconView)
        self.addSubview(self.titleLabel)
        self.addSubview(self.textLabel)
        self.addSubview(self.arrowView)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    static func height(text: String?) -> CGFloat {
        return text == nil ? 52.0 : 60.0
    }

    func update(theme: PresentationTheme, symbol: String, color: UInt32, title: String, text: String?, hasArrow: Bool) {
        self.updateColors(theme: theme)
        self.iconView.image = newgramTile(symbol: symbol, color: color)
        self.titleLabel.textColor = theme.list.itemPrimaryTextColor
        self.titleLabel.text = title
        self.textLabel.textColor = theme.list.itemSecondaryTextColor
        self.textLabel.text = text
        self.arrowView.tintColor = theme.list.disclosureArrowColor
        self.arrowView.isHidden = !hasArrow
        self.accessibilityLabel = [title, text ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let left: CGFloat = 60.0
        self.layoutSeparator(left: left)
        self.iconView.frame = CGRect(x: 14.0, y: (size.height - 32.0) / 2.0, width: 32.0, height: 32.0)
        self.arrowView.frame = CGRect(x: size.width - 14.0 - 10.0, y: 0.0, width: 10.0, height: size.height)
        let width = max(0.0, size.width - left - (self.arrowView.isHidden ? 14.0 : 32.0))
        if (self.textLabel.text ?? "").isEmpty {
            self.titleLabel.frame = CGRect(x: left, y: 0.0, width: width, height: size.height)
            self.textLabel.frame = .zero
        } else {
            self.titleLabel.frame = CGRect(x: left, y: 10.0, width: width, height: 21.0)
            self.textLabel.frame = CGRect(x: left, y: 32.0, width: width, height: 18.0)
        }
    }
}

/// A section: a title with a button beside it and a rounded card with rows under them.
final class NewgramSectionView: UIView {
    private static let headerHeight: CGFloat = 36.0

    private let label = UILabel()
    private let button = UIButton(type: .system)
    private let card = UIView()
    private var rows: [(view: NewgramPressableRow, height: CGFloat)] = []
    var buttonPressed: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.label.font = Font.semibold(18.0)
        self.button.titleLabel?.font = Font.regular(15.0)
        self.button.contentHorizontalAlignment = .right
        self.button.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
        self.card.clipsToBounds = true
        self.card.layer.cornerRadius = 22.0
        self.card.layer.cornerCurve = .continuous
        self.addSubview(self.label)
        self.addSubview(self.button)
        self.addSubview(self.card)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func update(theme: PresentationTheme, title: String, buttonTitle: String?, rows: [(view: NewgramPressableRow, height: CGFloat)]) {
        self.label.text = title
        self.label.textColor = theme.list.itemPrimaryTextColor
        self.card.backgroundColor = theme.list.itemBlocksBackgroundColor
        UIView.performWithoutAnimation {
            self.button.setTitle(buttonTitle, for: .normal)
            self.button.setTitleColor(theme.list.itemAccentColor, for: .normal)
            self.button.layoutIfNeeded()
        }
        self.button.isHidden = buttonTitle == nil
        for row in self.rows where !rows.contains(where: { $0.view === row.view }) {
            row.view.removeFromSuperview()
        }
        self.rows = rows
        for (index, row) in rows.enumerated() {
            if row.view.superview !== self.card {
                self.card.addSubview(row.view)
            }
            row.view.separator.isHidden = index == 0
        }
    }

    /// Places everything for this width and returns the height it takes.
    func layout(width: CGFloat) -> CGFloat {
        let buttonWidth = self.button.isHidden ? 0.0 : ceil(self.button.sizeThatFits(CGSize(width: 180.0, height: 36.0)).width) + 8.0
        self.button.frame = CGRect(x: width - 4.0 - buttonWidth, y: 0.0, width: buttonWidth, height: 32.0)
        self.label.frame = CGRect(x: 4.0, y: 0.0, width: max(0.0, width - buttonWidth - 16.0), height: 32.0)
        var y: CGFloat = 0.0
        for row in self.rows {
            let frame = CGRect(x: 0.0, y: y, width: width, height: row.height)
            if row.view.bounds.width == 0.0 {
                // A new row appears in its place instead of growing from the corner.
                UIView.performWithoutAnimation {
                    row.view.frame = frame
                    row.view.layoutIfNeeded()
                    row.view.alpha = 0.0
                }
            }
            row.view.frame = frame
            row.view.alpha = 1.0
            y += row.height
        }
        self.card.frame = CGRect(x: 0.0, y: NewgramSectionView.headerHeight, width: width, height: y)
        return NewgramSectionView.headerHeight + y
    }

    @objc private func pressed() {
        self.buttonPressed?()
    }
}

/// A row of the options sheet: an option or a link.
final class NewgramRowCell: UITableViewCell {
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .subtitle, reuseIdentifier: reuseIdentifier)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func update(theme: PresentationTheme, title: String, text: String?) {
        let list = theme.list
        self.backgroundColor = list.itemBlocksBackgroundColor
        self.textLabel?.font = Font.regular(16.0)
        self.textLabel?.text = title
        self.textLabel?.textColor = list.itemPrimaryTextColor
        self.detailTextLabel?.font = Font.regular(13.0)
        self.detailTextLabel?.text = text
        self.detailTextLabel?.textColor = list.itemSecondaryTextColor
    }
}
