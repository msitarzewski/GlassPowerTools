//
//  TerminalKeyboardSlideTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  iPhone and iPad: the on-screen keyboard slides the terminal up rather than resizing or scaling it (the owner,
//  2026-12-02: "On a mobile device, you can't not see what you're typing"). The rule for how far, as a function: the
//  cursor's row and two more clear the keyboard and the type-ahead chips floating on it; never more than the keyboard
//  covers; never so far that the cursor's row leaves the top. Sizes from an iPhone 17 Pro upright: 40 rows of 17
//  points, the keyboard and its bar covering 300 of them.
//

import CoreGraphics
import Foundation
import Testing
@testable import GlassTerminalEmulator

@Suite("The keyboard slides the terminal")
struct TerminalKeyboardSlideTests {
    private static let row: CGFloat = 17
    private static let height: CGFloat = 40 * row

    private func slide(overlap: CGFloat = 300, cursorRow: Int, height: CGFloat = Self.height,
                       pixelScale: CGFloat = 1) -> CGFloat {
        SwiftTermKeyboardSlide.offset(overlap: overlap, cursorRowBottom: CGFloat(cursorRow + 1) * Self.row,
                                      rowHeight: Self.row, visibleHeight: height,
                                      marginRows: SwiftTermKeyboardSlide.marginRows, pixelScale: pixelScale)
    }

    @Test("a short session, its cursor high up, doesn't move")
    func shortSession() {
        #expect(slide(cursorRow: 0) == 0)
        #expect(slide(cursorRow: 4) == 0)
        // The last row that clears: its foot and two rows more at 374, the keyboard's top at 380.
        #expect(slide(cursorRow: 19) == 0)
        #expect(slide(cursorRow: 20) == 11, "a row further down: up by what it and its margin reach past 380")
    }

    @Test("a cursor on the last row moves it up by all the keyboard covers")
    func cursorAtTheBottom() {
        #expect(slide(cursorRow: 39) == 300)
        #expect(slide(cursorRow: 37) == 300, "two rows above the last: the margin is the rows below it")
    }

    @Test("a cursor in the middle moves it just far enough")
    func cursorMidScreen() {
        // Row 25's foot at 442, two rows more 476, the room above the keyboard 380.
        #expect(slide(cursorRow: 25) == 96)
        #expect(slide(cursorRow: 30) == 181)
    }

    @Test("never past the top of the cursor's row")
    func neverPastTheCursorsRow() {
        // A keyboard leaving 30 points, less than the cursor's row and its margin: the cursor's row at the very top.
        let tight = slide(overlap: 650, cursorRow: 10)
        #expect(tight == 170, "row 10's top")
        #expect(CGFloat(11) * Self.row - tight == Self.row, "the cursor's whole row in sight")
        #expect(slide(overlap: 650, cursorRow: 0) == 0, "a cursor on the first row: nothing moves")
        #expect(slide(overlap: 2_000, cursorRow: 39) == 663, "covered past the top: still the cursor's row's top")
    }

    @Test("no keyboard, no slide")
    func noKeyboard() {
        #expect(slide(overlap: 0, cursorRow: 39) == 0)
        #expect(slide(overlap: -20, cursorRow: 39) == 0)
        let drawing = CGRect(x: 0, y: 0, width: 402, height: Self.height)
        #expect(SwiftTermKeyboardSlide.overlap(keyboard: nil, chipsHeight: 40, drawing: drawing) == 0,
                "a hardware keyboard: no frame at all, and the chips don't count without one")
        #expect(SwiftTermKeyboardSlide.overlap(keyboard: CGRect(x: 0, y: 874, width: 402, height: 0), chipsHeight: 0,
                                               drawing: drawing) == 0, "a keyboard gone: no height")
        // An iPad's floating keyboard over the middle of the terminal: not over its foot, so nothing moves.
        let floating = CGRect(x: 100, y: 300, width: 320, height: 250)
        #expect(SwiftTermKeyboardSlide.overlap(keyboard: floating, chipsHeight: 0, drawing: drawing) == 0)
        // A keyboard beside the terminal, as in another window: nothing.
        let beside = CGRect(x: 500, y: 520, width: 400, height: 354)
        #expect(SwiftTermKeyboardSlide.overlap(keyboard: beside, chipsHeight: 0, drawing: drawing) == 0)
    }

    @Test("the keyboard covers from its top to the drawing's foot")
    func keyboardOverlap() {
        let drawing = CGRect(x: 0, y: 0, width: 402, height: Self.height)
        let keyboard = CGRect(x: 0, y: 380, width: 402, height: 494)
        #expect(SwiftTermKeyboardSlide.overlap(keyboard: keyboard, chipsHeight: 0, drawing: drawing) == 300)
        // Only its bar, alone at the foot of the screen, over a strip below the drawing: nothing covered.
        let bar = CGRect(x: 0, y: 700, width: 402, height: 174)
        #expect(SwiftTermKeyboardSlide.overlap(keyboard: bar, chipsHeight: 0, drawing: drawing) == 0)
        #expect(SwiftTermKeyboardSlide.overlap(keyboard: bar, chipsHeight: 40, drawing: drawing) == 20,
                "the chips above the bar reach 20 points into the drawing")
        // Covering more than the whole drawing: the drawing's height at most.
        let tall = CGRect(x: 0, y: -100, width: 402, height: 1_000)
        #expect(SwiftTermKeyboardSlide.overlap(keyboard: tall, chipsHeight: 0, drawing: drawing) == Self.height)
    }

    @Test("the type-ahead chips' row counts as the keyboard does")
    func chipsCount() {
        let drawing = CGRect(x: 0, y: 0, width: 402, height: Self.height)
        let keyboard = CGRect(x: 0, y: 420, width: 402, height: 454)
        let bare = SwiftTermKeyboardSlide.overlap(keyboard: keyboard, chipsHeight: 0, drawing: drawing)
        let chips = SwiftTermKeyboardSlide.overlap(keyboard: keyboard, chipsHeight: 40, drawing: drawing)
        #expect(bare == 260)
        #expect(chips == 300, "40 points of chips above the keyboard's top")
        #expect(slide(overlap: bare, cursorRow: 39) == 260)
        #expect(slide(overlap: chips, cursorRow: 39) == 300, "the cursor's row clears the chips too")
        #expect(slide(overlap: bare, cursorRow: 25) == 56)
        #expect(slide(overlap: chips, cursorRow: 25) == 96)
    }

    @Test("on its side: what little room there is goes to the cursor's row")
    func onItsSide() {
        // An iPhone 17 Pro on its side: 18 rows of 17 points, the keyboard and its bar leaving 66.
        let height = 18 * Self.row
        let overlap = height - 66
        let atTheFoot = slide(overlap: overlap, cursorRow: 17, height: height)
        #expect(atTheFoot == overlap, "the last row the cursor's: it, at the room's foot")
        #expect(CGFloat(18) * Self.row - atTheFoot <= 66)
        let halfway = slide(overlap: overlap, cursorRow: 8, height: height)
        #expect(halfway == 121, "row 8's foot and two rows more at the room's foot")
        #expect(halfway <= CGFloat(8) * Self.row, "the cursor's row's top in sight")
    }

    @Test("it moves on whole pixels")
    func wholePixels() {
        // A row of 50 pixels at 3x: 16⅔ points.
        let row: CGFloat = 50.0 / 3
        let offset = SwiftTermKeyboardSlide.offset(overlap: 300.2, cursorRowBottom: 26 * row, rowHeight: row,
                                                   visibleHeight: 40 * row, pixelScale: 3)
        #expect((offset * 3).rounded() == offset * 3)
        // Rounded up: the margin rows never left a part of a pixel under the keyboard.
        #expect(26 * row + 2 * row - offset <= 40 * row - 300.2)
    }
}
