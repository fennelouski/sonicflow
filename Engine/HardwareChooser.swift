import Foundation

/// A list of choices laid out on a Stream Deck's keys, for "Choose" steps that ask on the hardware.
/// When they don't all fit, the last three keys are previous page, next page and Cancel.
public struct HardwareChooser: Sendable, Equatable {
    public enum Key: Equatable, Sendable { case option(Int), previous, next, cancel, empty }
    public enum Outcome: Equatable, Sendable { case chose(String), cancelled }

    public let prompt: String
    public let options: [String]
    public let keyCount: Int
    public private(set) var page = 0

    public init(prompt: String, options: [String], keyCount: Int) {
        self.prompt = prompt; self.options = options; self.keyCount = max(keyCount, 4)
    }

    var paged: Bool { options.count > keyCount - 1 }
    var perPage: Int { paged ? keyCount - 3 : keyCount - 1 }
    public var pageCount: Int { max(1, (options.count + perPage - 1) / perPage) }

    public func key(at position: Int) -> Key {
        guard position >= 0, position < keyCount else { return .empty }
        if position == keyCount - 1 { return .cancel }
        if paged {
            if position == keyCount - 3 { return page > 0 ? .previous : .empty }
            if position == keyCount - 2 { return page < pageCount - 1 ? .next : .empty }
        }
        let i = page * perPage + position
        return position < perPage && i < options.count ? .option(i) : .empty
    }

    public func label(at position: Int) -> String? {
        switch key(at: position) {
        case .option(let i): return options[i]
        case .previous: return "«"
        case .next: return "»"
        case .cancel: return "Cancel"
        case .empty: return nil
        }
    }

    /// A key press: an answer, or nil after turning the page or pressing an empty key.
    public mutating func press(_ position: Int) -> Outcome? {
        switch key(at: position) {
        case .option(let i): return .chose(options[i])
        case .previous: page -= 1; return nil
        case .next: page += 1; return nil
        case .cancel: return .cancelled
        case .empty: return nil
        }
    }
}
