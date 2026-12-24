/// Works out a control's state from its right-click menu, for controls that offer one of two opposite items,
/// such as Make Active on an inactive insert and Make Inactive on an active one.
public enum MenuToggle {
    public enum Choice: Equatable, Sendable {
        /// Choose the item at this index.
        case choose(Int)
        /// Only the opposite is offered, so the control is already as wanted.
        case already
        /// Both, neither or two of the same: the menu doesn't say.
        case unclear
    }

    public static func choice(_ items: [(title: String?, enabled: Bool)], wanted: String, opposite: String) -> Choice {
        func hits(_ name: String) -> [Int] { items.indices.filter { items[$0].enabled && items[$0].title.map { MenuMatch.loosely(name, $0) } == true } }
        let yes = hits(wanted), no = hits(opposite)
        if yes.count == 1, no.isEmpty { return .choose(yes[0]) }
        return yes.isEmpty && no.count == 1 ? .already : .unclear
    }
}
