import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import SGSimpleSettings

private var newgramForegroundObserver: NSObjectProtocol?
private var newgramIsAsking = false

/// The id used by the server of Newgram, the same as on the desktop.
func newgramAccountId(_ context: AccountContext) -> Int64 {
    return context.account.peerId.id._internalGetInt64Value()
}

/// Gives the account its UID and badge. `host` is the controller to show the first question from.
public func newgramAttachIdentity(context: AccountContext, host: @escaping () -> UIViewController?) {
    guard !context.account.testingEnvironment else {
        return
    }
    if newgramForegroundObserver == nil {
        newgramForegroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main, using: { _ in
            NewgramIdentity.shared.refresh()
        })
    }
    let disposable = MetaDisposable()
    NewgramIdentity.shared.activate(accountId: newgramAccountId(context), login: { [weak context] bot, page, completion in
        guard let engine = context?.engine else {
            completion(nil)
            return
        }
        let signal: Signal<String?, NoError> = engine.peers.resolvePeerByName(name: bot, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
            guard case let .result(peer) = result else {
                return .complete()
            }
            return .single(peer)
        }
        |> take(1)
        |> mapToSignal { peer -> Signal<String?, NoError> in
            guard let peer else {
                return .single(nil)
            }
            return engine.messages.requestWebView(peerId: peer.id, botId: peer.id, url: page, payload: nil, themeParams: nil, fromMenu: true, replyToMessageId: nil, threadId: nil)
            |> map { result -> String? in
                return result.url
            }
            |> `catch` { _ -> Signal<String?, NoError> in
                return .single(nil)
            }
        }
        |> take(1)
        |> timeout(30.0, queue: Queue.mainQueue(), alternate: .single(nil))
        |> deliverOnMainQueue
        disposable.set(signal.start(next: { url in
            completion(url)
        }))
    })
    DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: { [weak context] in
        guard let context else {
            return
        }
        let strings = NewgramHomeStrings(languageCode: context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode)
        newgramAskIdentity(strings: strings, host: host())
    })
}

private func newgramAskIdentity(strings: NewgramHomeStrings, host: UIViewController?) {
    guard NewgramIdentity.shared.choice == .unknown, !newgramIsAsking, UIApplication.shared.applicationState == .active, let host, host.presentedViewController == nil else {
        return
    }
    newgramIsAsking = true
    let alert = UIAlertController(title: strings.identity, message: strings.identityAsk, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: strings.identityDecline, style: .cancel, handler: { _ in
        newgramIsAsking = false
        NewgramIdentity.shared.setChoice(.decline)
    }))
    alert.addAction(UIAlertAction(title: strings.identityAccept, style: .default, handler: { _ in
        newgramIsAsking = false
        NewgramIdentity.shared.setChoice(.show)
    }))
    host.present(alert, animated: true, completion: nil)
}
