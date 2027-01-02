import Foundation

/// Everything that identifies Newgram, as in `newgram_info.h` of the desktop client.
public enum NewgramInfo {
    public static let author = "@ouiexq"
    public static let authorUrl = "https://t.me/ouiexq"
    public static let channelUrl = "https://t.me/NewgramDesktop"
    public static let sourceUrl = "https://github.com/merphony/Newgram-iOS"
    public static let baseUrl = "https://github.com/mapix3/AyuGram-iOS"
}

enum NewgramHomeOption: String, CaseIterable {
    case waitingUsers
    case waitingGroups
    case waitingChannels
    case waitingBots
    case waitingMuted
    case recommendations

    var defaultValue: Bool {
        switch self {
        case .waitingUsers, .waitingGroups, .recommendations:
            return true
        case .waitingChannels, .waitingBots, .waitingMuted:
            return false
        }
    }
}

/// The home screen's own options. They stay on the device.
enum NewgramHomeSettings {
    private static let prefix = "newgram.home."

    static func value(_ option: NewgramHomeOption) -> Bool {
        return UserDefaults.standard.object(forKey: prefix + option.rawValue) as? Bool ?? option.defaultValue
    }

    static func set(_ option: NewgramHomeOption, _ value: Bool) {
        UserDefaults.standard.set(value, forKey: prefix + option.rawValue)
    }

    /// "Show" in the "Waiting for a reply" card, remembered between launches.
    static var isRevealed: Bool {
        get {
            return UserDefaults.standard.bool(forKey: prefix + "revealed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: prefix + "revealed")
        }
    }
}

/// Russian for a Russian interface, English for any other.
struct NewgramHomeStrings {
    let isRussian: Bool

    init(languageCode: String) {
        self.isRussian = languageCode == "ru"
    }

    private func pick(_ russian: String, _ english: String) -> String {
        return self.isRussian ? russian : english
    }

    var title: String { return self.pick("Главная", "Home") }
    var waiting: String { return self.pick("Ждут ответа", "Waiting for a reply") }
    var show: String { return self.pick("Показать", "Show") }
    var hide: String { return self.pick("Скрыть", "Hide") }
    var nobodyWaiting: String { return self.pick("Всё прочитано", "All caught up") }
    var recommended: String { return self.pick("Рекомендуем", "Recommended") }
    var more: String { return self.pick("Ещё", "More") }
    var less: String { return self.pick("Свернуть", "Less") }
    var options: String { return self.pick("Домашний экран", "Home screen") }
    var waitingInfo: String { return self.pick("Какие чаты показывать в «Ждут ответа»", "Chats shown in “Waiting for a reply”") }
    var about: String { return self.pick("О Newgram", "About Newgram") }
    var author: String { return self.pick("Автор", "Author") }
    var channel: String { return self.pick("Канал", "Channel") }
    var source: String { return self.pick("Исходный код", "Source code") }
    var base: String { return self.pick("Основа", "Based on") }

    var identity: String { return "Newgram ID" }
    var identityMine: String { return self.pick("Мой UID", "My UID") }
    var identityNone: String { return self.pick("не выдан", "not assigned") }
    var identityShow: String { return self.pick("Показывать мой значок", "Show my badge") }
    var identityOwner: String { return self.pick("Владелец", "Owner") }
    var identityDelete: String { return self.pick("Удалить UID", "Delete UID") }
    var identityDeleteInfo: String { return self.pick("Сервер забудет этот аккаунт, а Newgram ID на этом iPhone отключится. Если включить его снова, UID будет новый.", "The server will forget this account and Newgram ID will be turned off on this iPhone. If you turn it on again, you will get a new UID.") }
    var identityFailed: String { return self.pick("Сервер Newgram не отвечает. Попробуйте позже.", "The server of Newgram does not answer. Try again later.") }
    var cancel: String { return self.pick("Отмена", "Cancel") }
    var identityInfo: String { return self.pick("Значок видят другие пользователи Newgram. UID привязан к аккаунту, поэтому на iPhone и на ПК он один. Сервер Newgram хранит только ID аккаунта, UID и вид клиента.", "Other Newgram users see the badge. The UID belongs to the account, so it is the same on the iPhone and on the PC. The server of Newgram keeps only the account ID, the UID and the kind of client.") }
    var identityAsk: String { return self.pick("Вы получите свой UID и значок NewGram рядом с именем. Другие пользователи Newgram увидят, что вы пользуетесь этим клиентом.\n\nНа сервер Newgram отправляются только ID аккаунта и вид клиента. Это относится ко всем аккаунтам, которые вы откроете здесь. Отключить можно на вкладке «Главная».", "You will get your own UID and a NewGram badge next to your name. Other Newgram users will see that you use this client.\n\nOnly the ID of your account and the kind of client are sent to the server of Newgram. This applies to every account you open here, and you can turn it off on the Home tab.") }
    var identityAccept: String { return self.pick("Получить значок", "Get the badge") }
    var identityDecline: String { return self.pick("Не нужно", "No, thanks") }

    func hidden(_ count: Int) -> String {
        return self.pick("Чатов ждут ответа: \(count)", "Chats waiting: \(count)")
    }

    func summary(_ count: Int) -> String {
        return count == 0 ? self.pick("Непрочитанных чатов нет", "No unread chats") : self.pick("Непрочитанных чатов: \(count)", "Unread chats: \(count)")
    }

    func name(_ option: NewgramHomeOption) -> String {
        switch option {
        case .waitingUsers:
            return self.pick("Личные чаты", "Private chats")
        case .waitingGroups:
            return self.pick("Группы", "Groups")
        case .waitingChannels:
            return self.pick("Каналы", "Channels")
        case .waitingBots:
            return self.pick("Боты", "Bots")
        case .waitingMuted:
            return self.pick("Чаты без звука", "Muted chats")
        case .recommendations:
            return self.pick("Показывать «Рекомендуем»", "Show “Recommended”")
        }
    }

    var recommendations: [NewgramRecommendation] {
        return [
            NewgramRecommendation(symbol: "bookmark.fill", color: 0x0A84FF, title: self.pick("Избранное", "Saved Messages"), text: self.pick("Заметки и файлы для себя", "Notes and files for yourself"), action: .savedMessages),
            NewgramRecommendation(symbol: "eye.slash.fill", color: 0x7B3FF2, title: self.pick("Режим призрака", "Ghost mode"), text: self.pick("Скрыть чтение, онлайн и набор текста", "Hide reads, online status and typing"), action: .link("ayugram://settings/ghost")),
            NewgramRecommendation(symbol: "puzzlepiece.extension.fill", color: 0x34C759, title: self.pick("Плагины", "Plugins"), text: self.pick("Добавить клиенту новые функции", "Add features to the client"), action: .link("ayugram://plugins")),
            NewgramRecommendation(symbol: "person.2.fill", color: 0xFF9F0A, title: self.pick("Создать группу", "New group"), text: self.pick("Собрать людей в одном чате", "Bring people into one chat"), action: .newGroup),
            NewgramRecommendation(symbol: "phone.fill", color: 0x30B0C7, title: self.pick("Звонки", "Calls"), text: self.pick("История звонков", "Call history"), action: .calls),
            NewgramRecommendation(symbol: "person.crop.circle.fill", color: 0x5E5CE6, title: self.pick("Контакты", "Contacts"), text: self.pick("Найти человека и написать", "Find someone and write"), action: .contacts),
            NewgramRecommendation(symbol: "clock.arrow.circlepath", color: 0xFF453A, title: self.pick("Удалённые сообщения", "Deleted messages"), text: self.pick("Сохранённая история правок и удалений", "Saved edits and deletions"), action: .link("ayugram://history")),
            NewgramRecommendation(symbol: "moon.fill", color: 0x3A3A5C, title: self.pick("Сменить тему", "Switch theme"), text: self.pick("Светлая или тёмная", "Light or dark"), action: .toggleNightMode),
            NewgramRecommendation(symbol: "gearshape.fill", color: 0x8E8E93, title: self.pick("Настройки Newgram", "Newgram settings"), text: self.pick("Все функции клиента", "Everything the client can do"), action: .link("ayugram://settings"))
        ]
    }
}

struct NewgramRecommendation {
    let symbol: String
    let color: UInt32
    let title: String
    let text: String
    let action: NewgramHomeAction
}
