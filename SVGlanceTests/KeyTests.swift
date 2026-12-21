import AppKit
import Testing

@MainActor
struct SpaceKeyTests {
    private func press(_ code: CGKeyCode, _ flags: CGEventFlags = []) throws -> SpaceKey.Press? {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true))
        event.flags = flags
        return SpaceKey.press(event)
    }

    @Test func onlyTakesTheQuickLookKeys() throws {
        #expect(try press(49) == .look)
        #expect(try press(53) == .escape)
        #expect(try press(49, .maskCommand) == nil, "Spotlight")
        #expect(try press(49, .maskAlternate) == nil, "Quick Look in full screen")
        #expect(try press(0) == nil)
    }
}
