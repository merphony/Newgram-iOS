import Foundation

/// Newgram ID: one UID and one badge for an account on the iPhone and on the desktop.
/// The same as `newgram_identity.cpp` of the desktop client, with the same server.
/// Used on the main thread only.
public final class NewgramIdentity {
    public enum Choice: Int {
        case unknown = 0
        case show = 1
        case decline = 2
    }

    public struct Own: Codable, Equatable {
        public var uid: Int32
        public var isOwner: Bool
        public var isHidden: Bool
        fileprivate var token: String
        fileprivate var registered: Double
    }

    /// Asks Telegram to sign the account for the mini app of the bot: `(bot, page, completion)`.
    public typealias Login = (String, String, @escaping (String?) -> Void) -> Void

    public static let shared = NewgramIdentity()
    public static let didChange = Notification.Name("Newgram.Identity.didChange")

    private static let server = "https://newgram-id.newgram-merphony.workers.dev"
    private static let choiceKey = "newgram.id.choice"
    private static let accountsKey = "newgram.id.accounts"
    private static let refreshInterval: Double = 15.0 * 60.0
    private static let registerAgain: Double = 7.0 * 24.0 * 60.0 * 60.0
    private static let retryAfter: Double = 10.0 * 60.0

    private var accounts: [Int64: Own] = [:]
    private var activeId: Int64?
    private var login: Login?
    private var registering: Set<Int64> = []
    private var failed: [Int64: Double] = [:]
    private var tag: String?
    private var isLoading = false
    private var timer: Timer?

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.accountsKey), let stored = try? JSONDecoder().decode([String: Own].self, from: data) {
            for (key, value) in stored {
                if let id = Int64(key) {
                    self.accounts[id] = value
                }
            }
        }
    }

    public var choice: Choice {
        return Choice(rawValue: UserDefaults.standard.integer(forKey: Self.choiceKey)) ?? .unknown
    }

    public func setChoice(_ value: Choice) {
        UserDefaults.standard.set(value.rawValue, forKey: Self.choiceKey)
        if value == .show {
            self.failed = [:]
            self.refresh()
        }
        self.changed()
    }

    public func own(accountId: Int64) -> Own? {
        return self.choice == .show ? self.accounts[accountId] : nil
    }

    public func activate(accountId: Int64, login: @escaping Login) {
        self.activeId = accountId
        self.login = login
        if self.timer == nil {
            let timer = Timer(timeInterval: Self.refreshInterval, repeats: true, block: { [weak self] _ in
                self?.refresh()
            })
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        self.refresh()
    }

    public func refresh() {
        guard self.choice == .show, let id = self.activeId else {
            return
        }
        let now = Date().timeIntervalSince1970
        if let own = self.accounts[id], !own.token.isEmpty, now - own.registered < Self.registerAgain {
            self.loadPeople(id: id, token: own.token)
        } else if now - (self.failed[id] ?? 0.0) >= Self.retryAfter {
            self.register(id: id, hidden: nil)
        }
    }

    public func setHidden(_ value: Bool, accountId: Int64) {
        guard self.choice == .show, let own = self.accounts[accountId], !own.token.isEmpty else {
            if !value {
                UserDefaults.standard.set(Choice.show.rawValue, forKey: Self.choiceKey)
                self.register(id: accountId, hidden: false)
            }
            return
        }
        self.send("POST", "/v1/hidden", token: own.token, body: ["hidden": value], completion: { status, _, object in
            if status == 200 {
                self.apply(id: accountId, object: object)
            } else {
                if status == 401 {
                    self.accounts[accountId]?.token = ""
                    self.register(id: accountId, hidden: value)
                }
                // Returns the switch to the real state.
                self.changed()
            }
        })
    }

    public func forget(accountId: Int64, completion: @escaping (Bool) -> Void) {
        guard let own = self.accounts[accountId] else {
            completion(true)
            return
        }
        self.send("DELETE", "/v1/me", token: own.token, completion: { status, _, _ in
            let success = status == 200 || status == 401
            if success {
                self.accounts[accountId] = nil
                self.tag = nil
                self.save()
                AyuGramClientBadges.shared.replacePeople([:])
                self.setChoice(.decline)
            }
            completion(success)
        })
    }

    private func changed() {
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    private func save() {
        var stored: [String: Own] = [:]
        for (id, own) in self.accounts {
            stored[String(id)] = own
        }
        if let data = try? JSONEncoder().encode(stored) {
            UserDefaults.standard.set(data, forKey: Self.accountsKey)
        }
    }

    private func registerFailed(_ id: Int64) {
        self.registering.remove(id)
        self.failed[id] = Date().timeIntervalSince1970
        self.changed()
    }

    private func register(id: Int64, hidden: Bool?) {
        guard id == self.activeId, let login = self.login, self.registering.insert(id).inserted else {
            return
        }
        self.send("GET", "/v1/config", completion: { status, _, object in
            guard status == 200, let bot = object["bot"] as? String, !bot.isEmpty, let page = object["page"] as? String, page.hasPrefix(Self.server) else {
                self.registerFailed(id)
                return
            }
            login(bot, page, { url in
                guard let url, let data = Self.loginData(url) else {
                    self.registerFailed(id)
                    return
                }
                var body: [String: Any] = ["initData": data, "platform": "ios"]
                if let hidden {
                    body["hidden"] = hidden
                }
                self.send("POST", "/v1/register", body: body, completion: { status, _, object in
                    // The answer names the account that Telegram has signed.
                    guard status == 200, self.choice == .show, (object["id"] as? NSNumber)?.int64Value == id else {
                        self.registerFailed(id)
                        return
                    }
                    self.registering.remove(id)
                    self.failed[id] = nil
                    self.apply(id: id, object: object)
                    self.refresh()
                })
            })
        })
    }

    private static func loginData(_ url: String) -> String? {
        guard let start = url.range(of: "tgWebAppData=") else {
            return nil
        }
        let value = url[start.upperBound...].prefix(while: { $0 != "&" })
        return value.isEmpty ? nil : String(value).removingPercentEncoding
    }

    private func apply(id: Int64, object: [String: Any]) {
        guard let uid = (object["uid"] as? NSNumber)?.int32Value, uid > 0 else {
            return
        }
        var own = self.accounts[id] ?? Own(uid: uid, isOwner: false, isHidden: false, token: "", registered: 0.0)
        own.uid = uid
        own.isOwner = object["role"] as? String == "owner"
        own.isHidden = object["hidden"] as? Bool ?? false
        if let token = object["token"] as? String, !token.isEmpty {
            own.token = token
            own.registered = Date().timeIntervalSince1970
        }
        self.accounts[id] = own
        self.save()
        AyuGramClientBadges.shared.setPerson(own.isHidden ? nil : NewgramPerson(uid: own.uid, isOwner: own.isOwner), id: id)
        self.changed()
    }

    private func loadPeople(id: Int64, token: String) {
        guard !self.isLoading else {
            return
        }
        self.isLoading = true
        self.send("GET", "/v1/badges", token: token, tag: self.tag, completion: { status, tag, object in
            self.isLoading = false
            if status == 401 {
                // The token is too old, or the account was deleted on another device.
                self.accounts[id]?.token = ""
                self.register(id: id, hidden: nil)
                return
            }
            guard status == 200, self.choice == .show, let users = object["users"] as? [[Any]] else {
                return
            }
            var people: [Int64: NewgramPerson] = [:]
            for user in users where user.count >= 3 {
                if let userId = (user[0] as? NSNumber)?.int64Value, let uid = (user[1] as? NSNumber)?.int32Value, uid > 0 {
                    people[userId] = NewgramPerson(uid: uid, isOwner: user[2] as? String == "owner")
                }
            }
            self.tag = tag
            AyuGramClientBadges.shared.replacePeople(people)
        })
    }

    private func send(_ method: String, _ path: String, token: String = "", tag: String? = nil, body: [String: Any]? = nil, completion: @escaping (Int, String?, [String: Any]) -> Void) {
        guard let url = URL(string: Self.server + path) else {
            completion(0, nil, [:])
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20.0)
        request.httpMethod = method
        if !token.isEmpty {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if let tag {
            request.setValue(tag, forHTTPHeaderField: "If-None-Match")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        let session = URLSession(configuration: .ephemeral)
        session.dataTask(with: request, completionHandler: { data, response, _ in
            session.finishTasksAndInvalidate()
            let http = response as? HTTPURLResponse
            let object = data.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) ?? [:]
            DispatchQueue.main.async {
                completion(http?.statusCode ?? 0, http?.value(forHTTPHeaderField: "ETag"), object)
            }
        }).resume()
    }
}
