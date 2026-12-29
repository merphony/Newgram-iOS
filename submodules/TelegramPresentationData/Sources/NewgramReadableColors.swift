import Foundation
import UIKit
import Display

/// The lightness from which Telegram's own themes switch to dark text.
private let lightFill: CGFloat = 0.735

/// What stays visible on `fill`: a light sign on a light fill turns black, everything else is left alone.
private func readable(_ foreground: UIColor, on fill: UIColor) -> UIColor {
    if fill.alpha > 0.5 && fill.lightness > lightFill && foreground.lightness > lightFill {
        return UIColor(rgb: 0x000000)
    }
    return foreground
}

private func readable(_ colors: PresentationThemeFillForeground) -> PresentationThemeFillForeground {
    return colors.withUpdated(foregroundColor: readable(colors.foregroundColor, on: colors.fillColor))
}

public extension PresentationTheme {
    /// The arrow, the check mark and the clock on the send button. Over gradient bubbles they are white,
    /// unless the button itself is light: with a white accent they vanished on it.
    var chatInputActionIconColor: UIColor {
        let panel = self.chat.inputPanel
        if [.day, .night].contains(self.referenceTheme.baseTheme) && !self.chat.message.outgoing.bubble.withWallpaper.hasSingleFillColor && panel.panelControlAccentColor.lightness <= lightFill {
            return .white
        }
        return readable(panel.actionControlForegroundColor, on: panel.panelControlAccentColor)
    }

    /// The same theme with every sign that would vanish on a light accent made dark.
    internal func withReadableAccentSigns() -> PresentationTheme {
        guard self.chat.inputPanel.panelControlAccentColor.lightness > lightFill || self.list.itemAccentColor.lightness > lightFill else {
            return self
        }
        let tabBar = self.rootController.tabBar
        let navigationBar = self.rootController.navigationBar
        let rootController = self.rootController.withUpdated(
            tabBar: tabBar.withUpdated(badgeTextColor: readable(tabBar.badgeTextColor, on: tabBar.badgeBackgroundColor)),
            navigationBar: navigationBar.withUpdated(badgeTextColor: readable(navigationBar.badgeTextColor, on: navigationBar.badgeBackgroundColor))
        )

        let actions = self.list.itemDisclosureActions
        let checks = self.list.itemCheckColors
        let switches = self.list.itemSwitchColors
        let list = self.list.withUpdated(
            // The knob of a switch is always white, so a white switch looks like one white shape.
            itemSwitchColors: switches.contentColor.lightness > lightFill ? switches.withUpdated(contentColor: UIColor(rgb: 0x35c759)) : switches,
            itemDisclosureActions: actions.withUpdated(neutral1: readable(actions.neutral1), accent: readable(actions.accent)),
            itemCheckColors: checks.withUpdated(foregroundColor: readable(checks.foregroundColor, on: checks.fillColor))
        )

        let chatList = self.chatList.withUpdated(
            unreadBadgeActiveTextColor: readable(self.chatList.unreadBadgeActiveTextColor, on: self.chatList.unreadBadgeActiveBackgroundColor),
            verifiedIconForegroundColor: readable(self.chatList.verifiedIconForegroundColor, on: self.chatList.verifiedIconFillColor)
        )

        let panel = self.chat.inputPanel
        let recording = panel.mediaRecordingControl
        let selection = self.chat.message.selectionControlColors
        let navigation = self.chat.historyNavigation
        let chat = self.chat.withUpdated(
            message: self.chat.message.withUpdated(selectionControlColors: selection.withUpdated(foregroundColor: readable(selection.foregroundColor, on: selection.fillColor))),
            inputPanel: panel.withUpdated(
                actionControlForegroundColor: readable(panel.actionControlForegroundColor, on: panel.actionControlFillColor),
                mediaRecordingControl: recording.withUpdated(activeIconColor: readable(recording.activeIconColor, on: recording.buttonColor))
            ),
            historyNavigation: navigation.withUpdated(badgeTextColor: readable(navigation.badgeTextColor, on: navigation.badgeBackgroundColor))
        )
        return PresentationTheme(name: self.name, index: self.index, referenceTheme: self.referenceTheme, overallDarkAppearance: self.overallDarkAppearance, intro: self.intro, passcode: self.passcode, rootController: rootController, list: list, chatList: chatList, chat: chat, actionSheet: self.actionSheet, contextMenu: self.contextMenu, inAppNotification: self.inAppNotification, chart: self.chart, preview: self.preview)
    }
}
