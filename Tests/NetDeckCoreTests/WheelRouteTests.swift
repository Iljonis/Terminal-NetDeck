@testable import NetDeckCore
import Testing

struct WheelRouteTests {
    @Test func enElBuferAlternoLaRuedaSonFlechas() {
        #expect(WheelRoute.resolve(shift: false, alternateBuffer: true, alternateScroll: true) == .arrows)
        #expect(WheelRoute.resolve(shift: true, alternateBuffer: true, alternateScroll: true) == .none)
        #expect(WheelRoute.resolve(shift: false, alternateBuffer: true, alternateScroll: false) == .none)
        #expect(WheelRoute.resolve(shift: false, alternateBuffer: false, alternateScroll: true) == .scrollback)
        #expect(WheelRoute.keys(up: true, applicationCursor: false, lines: 2) == "\u{1b}[A\u{1b}[A")
        #expect(WheelRoute.keys(up: false, applicationCursor: true, lines: 1) == "\u{1b}OB")
    }
}
