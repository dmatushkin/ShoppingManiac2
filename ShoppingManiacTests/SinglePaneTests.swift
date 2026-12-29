import SwiftUI
import Testing
@testable import ShoppingManiac

struct SinglePaneTests {
    private let size = CGSize(width: 800, height: 600)

    @Test("An absent or out-of-bounds fold leaves the full pane available")
    func uninterrupted() {
        #expect(EdgeInsets(avoiding: nil, in: size) == EdgeInsets())
        let outside = CGRect(x: 805, y: 0, width: 30, height: 600)
        #expect(EdgeInsets(avoiding: outside, in: size) == EdgeInsets())
    }

    @Test("A book fold respects the actual space on each side, including clipped regions")
    func verticalDivision() {
        let centered = CGRect(x: 390, y: -10, width: 20, height: 620)
        let trailing = CGRect(x: 780, y: 0, width: 80, height: 600)
        #expect(EdgeInsets(avoiding: centered, in: size) == EdgeInsets(top: 0, leading: 410, bottom: 0, trailing: 0))
        #expect(EdgeInsets(avoiding: trailing, in: size) == EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 20))
    }

    @Test("A tabletop fold uses the larger uninterrupted height")
    func horizontalDivision() {
        let above = CGRect(x: 0, y: 200, width: 800, height: 40)
        let centered = CGRect(x: 0, y: 280, width: 800, height: 40)
        let below = CGRect(x: 0, y: 400, width: 800, height: 40)
        #expect(EdgeInsets(avoiding: above, in: size) == EdgeInsets(top: 240, leading: 0, bottom: 0, trailing: 0))
        #expect(EdgeInsets(avoiding: centered, in: size) == EdgeInsets(top: 320, leading: 0, bottom: 0, trailing: 0))
        #expect(EdgeInsets(avoiding: below, in: size) == EdgeInsets(top: 0, leading: 0, bottom: 200, trailing: 0))
    }
}
