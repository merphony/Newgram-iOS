import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

let testDomain = "Ayu.Consent.Test." + UUID().uuidString
let testDefaults = UserDefaults(suiteName: testDomain)!
enum AyuGramSettings { static let didChange = Notification.Name("AyuGram.Test") }
enum AyuGramPushRelay { static let baseURL = "https://example.invalid" }
