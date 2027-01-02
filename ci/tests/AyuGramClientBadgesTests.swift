import Foundation

@main
struct ClientBadgeTests {
    static func expect(_ value: @autoclosure () -> Bool, _ text: String) { precondition(value(), text) }

    static func main() {
        let badges = AyuGramClientBadges()
        badges.replacePeople([:])
        expect(badges.badge(peerId: 1272887902) == nil, "Nobody is the owner without the list of the server")
        badges.replacePeople([1272887902: NewgramPerson(uid: 1, isOwner: true), 8914323199: NewgramPerson(uid: 7, isOwner: false)])
        let packedMember: Int64 = (2 << 35) | (8914323199 & 0xffffffff)
        expect(badges.badge(peerId: 1272887902) == "owner", "The owner comes from the list")
        expect(badges.badge(peerId: packedMember) == "member" && badges.person(peerId: packedMember)?.uid == 7, "A member with a large ID is found by its packed peer ID")
        expect(badges.badge(peerId: 5, username: "NewgramDesktop") == "updates", "The channel of Newgram has its badge")
        expect(badges.badge(peerId: 42) == nil, "Other users get no badge")
        expect(badges.badge(peerId: -1) == nil && badges.badge(peerId: 0) == nil, "Invalid IDs get no badge")

        let before = badges.generation(peerId: 42)
        badges.setActiveAccount(42)
        expect(badges.badge(peerId: 42) == nil, "The signed-in account gets no badge by itself")
        expect(badges.generation(peerId: 42) == before + 1, "Switching accounts re-renders the account's badge")

        badges.setActiveAccount(7)
        expect(badges.badge(peerId: 42) == nil && badges.badge(peerId: 7) == nil, "Switching accounts grants nothing")
        var custom = AyuGramCustomBadge()
        custom.symbol = "star.fill"
        badges.setSupporter(8914323197, badge: custom)
        let packed: Int64 = (2 << 35) | (8914323197 & 0xffffffff)
        expect(badges.badge(peerId: packed) == "supporter" && badges.supporterBadge(peerId: packed)?.symbol == "star.fill", "A supporter with a large ID is found by its packed peer ID")
        badges.setSupporter(1272887902, badge: custom)
        expect(badges.badge(peerId: 1272887902) == "owner", "The owner wins over a supporter badge")
        let shown = badges.generation(peerId: packedMember)
        badges.setPerson(nil, id: 8914323199)
        expect(badges.badge(peerId: packedMember) == nil && badges.generation(peerId: packedMember) == shown + 1, "A hidden badge disappears and the name is drawn again")

        badges.observe(peerId: 99, accountId: 7)
        badges.setForeground(true)
        badges.refresh()
        expect(badges.badge(peerId: 99) == nil, "Seeing a user never makes a request or grants a badge")
        print("Badges: the owner, members and the channel, no network in this class")
    }
}
