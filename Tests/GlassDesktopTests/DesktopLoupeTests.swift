import CoreGraphics
import Testing
@testable import GlassDesktop

/// The Magnifier's lens (the owner, 2026-12-21): what is under the pointer, in its middle, everywhere on the screen.
@Suite("The magnifier under the pointer")
struct DesktopLoupeTests {
    /// The second display of a Mac's two, so its corner is not the framebuffer's.
    private let picture = DesktopRegion(origin: .init(x: 2000, y: 100), size: DesktopSize(width: 1000, height: 600))

    @Test("away from the edges the lens is filled, the pointer in its middle")
    func middle() throws {
        let source = try #require(DesktopLoupeGeometry.source(pointer: .init(x: 2500, y: 400), span: 200, in: picture))
        #expect(source.region == DesktopRegion(origin: .init(x: 2400, y: 300), size: DesktopSize(width: 200, height: 200)))
        #expect(source.placement == CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    @Test("by an edge the pointer keeps the middle, and nothing of the display beside it shows",
          arguments: [(2000, 100), (2999, 699), (2000, 699), (2999, 100), (2030, 400)])
    func edges(x: Int, y: Int) throws {
        let span = 200
        let source = try #require(DesktopLoupeGeometry.source(pointer: .init(x: x, y: y), span: span, in: picture))
        let region = source.region
        #expect(region.origin.x >= 2000 && region.origin.y >= 100)
        #expect(region.origin.x + region.size.width <= 3000 && region.origin.y + region.size.height <= 700)
        // Where the pointer's pixel lands in the lens.
        let across = source.placement.minX + Double(x - region.origin.x) / Double(region.size.width) * source.placement.width
        let down = source.placement.minY + Double(y - region.origin.y) / Double(region.size.height) * source.placement.height
        #expect(abs(across - 0.5) < 1e-9 && abs(down - 0.5) < 1e-9)
        // And at one scale both ways.
        #expect(abs(source.placement.width * Double(span) - Double(region.size.width)) < 1e-9)
        #expect(abs(source.placement.height * Double(span) - Double(region.size.height)) < 1e-9)
    }

    @Test("a pointer off the picture has nothing under it")
    func outside() {
        #expect(DesktopLoupeGeometry.source(pointer: .init(x: 100, y: 100), span: 200, in: picture) == nil)
    }

    @Test("the lens shows the picture two and a half times larger")
    func spans() {
        // 0.25 points to a pixel; 200 points of lens at 2.5 times that.
        #expect(DesktopLoupeGeometry.span(diameter: 200, scale: 0.25) == 320)
        #expect(DesktopLoupeGeometry.span(diameter: 200, scale: 0) == 8)
        #expect(DesktopLoupeGeometry.span(diameter: 200, scale: .nan) == 8)
        #expect(DesktopLoupeGeometry.diameter(in: CGSize(width: 390, height: 220)) == 165)
        #expect(DesktopLoupeGeometry.diameter(in: CGSize(width: 1300, height: 900)) == 280)
    }

    @Test("the lens is on the pointer, and clear of a finger pressing the screen")
    func places() {
        let pointer = CGPoint(x: 300, y: 300)
        #expect(DesktopLoupeGeometry.center(pointer: pointer, diameter: 160, clearOfFinger: false) == pointer)
        #expect(DesktopLoupeGeometry.center(pointer: pointer, diameter: 160, clearOfFinger: true) == CGPoint(x: 300, y: 176))
        #expect(DesktopLoupeGeometry.center(pointer: CGPoint(x: 300, y: 50), diameter: 160, clearOfFinger: true)
                == CGPoint(x: 300, y: 174))
    }
}
