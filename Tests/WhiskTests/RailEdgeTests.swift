import CoreGraphics
import Testing

@testable import Whisk

@Suite struct RailEdgeTests {
    @Test func edge_speed_eases_in_and_is_symmetric() {
        func speed(_ x: CGFloat) -> CGFloat { RailMotion.velocity(x: x, width: 1200, limit: 2600) }
        #expect(speed(0) == -2600)
        #expect(speed(1199) > 2500)
        #expect(speed(1199) > speed(1180))
        #expect(speed(1180) > speed(1150))
        #expect(speed(1150) == -speed(50))
        #expect(speed(600) == 0)
        #expect(speed(-1) == 0)
    }

    @Test func wheel_maps_vertical_only_and_preserves_native_horizontal_gestures() {
        #expect(RailMotion.wheel(x: 0, y: -1, precise: false) == 80)
        #expect(RailMotion.wheel(x: 0, y: 2, precise: false) == -160)
        #expect(RailMotion.wheel(x: 1, y: -7, precise: true) == 7)
        #expect(RailMotion.wheel(x: 7, y: 1, precise: true) == nil)
    }
}
