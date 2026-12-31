import SwiftUI

/// The app's three ways to move, so everything in it feels made of the same stuff. The iPhone and iPad app, the page
/// phones open and Stream Deck keys (`KeyMotion`) use the same ones.
extension Animation {
    /// Under the pointer: quick, with a bounce as it's let go.
    static let press = Animation.spring(response: 0.25, dampingFraction: 0.6)
    /// Things that move, grow, come in or go: a spring that passes its place a little and settles.
    static let move = Animation.spring(response: 0.34, dampingFraction: 0.74)
    /// Colors and see-through: slow at both ends.
    static let fade = Animation.easeInOut(duration: 0.2)

    /// Nothing moves when the Mac is asked to reduce motion.
    func unless(_ calm: Bool) -> Animation? { calm ? nil : self }
}
