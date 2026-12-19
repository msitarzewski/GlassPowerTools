//
//  GlassOrbDockGeometry.swift
//  Glass Power Tools — GlassShell
//
//  The orb dock's geometry, apart from drawing it, so it is tested without a headset (D88; the owner,
//  2026-10-26). Orbs stand in one line, a row or a column as the person chooses (2026-11-05; until then they
//  flowed into rows as the dock's shape allowed, and the dock snapped around them when resized); a carried
//  orb lands on the one under it, in any direction; a dot's name opens toward the side with room ("When
//  a docked window's tab is too close to the right to reliably show, it should show to the left instead
//  and not get cropped"); and a window from a tall dock comes back beside it ("it should appear to the
//  left or right depending on dock position").
//

import CoreGraphics
import Foundation

/// Which way the dock lays out its orbs: a row, or a column (the owner, 2026-11-05: "We need to provide an orientation
/// selection for the dock. horizontal or vertical, then honor that when adding/removing windows/sessions"). Until then
/// the orbs wrapped into rows within whatever size the dock was left at: a dock once resized, or one whose own shrink
/// was taken for the person's, put the next window docked on a new row. Now the dock is one line of orbs, which grows
/// and shrinks along its way as orbs come and go and scrolls past its longest; a size given by hand isn't kept (his
/// choices: scroll along it; fit the orbs; the Mac's dock and Vision Pro's alike). The same on both, this device's.
public enum GlassOrbDockOrientation: String, CaseIterable, Sendable {
    case horizontal
    case vertical

    public static let key = "com.glasspowertools.orbs.dockOrientation"

    public var title: String {
        switch self {
        case .horizontal: "Horizontal"
        case .vertical: "Vertical"
        }
    }

    /// The setting in `defaults`; horizontal until chosen.
    public static func current(in defaults: UserDefaults) -> Self {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .horizontal
    }
}

/// Every open window in the dock, not only the ones put away (the owner, 2026-11-13: "a toggle to allow all windows to
/// show in the dock all the time"). His choices: on the Mac's dock and Vision Pro's alike; an open window's orb brings
/// it forward; the orbs of windows put away at full strength and open windows' fainter. Off, the dock holds what was put
/// away and goes when that's nothing; on, it stays up. This device's.
public enum GlassOrbDockEveryWindow {
    public static let key = "com.glasspowertools.orbs.everyWindow"
    /// How strongly an open window's orb is drawn, beside one put away at full strength.
    public static let openOpacity = 0.5

    /// The setting in `defaults`; off until chosen.
    public static func isOn(in defaults: UserDefaults) -> Bool { defaults.bool(forKey: key) }

    /// The windows the dock lists, by dock id: those put away, then, with the setting on, every other open one, each
    /// once, in the order they came. Arranged after by the person's order (`GlassOrbDockOrder`).
    public static func windows(docked: [String], open: [String], everyWindow: Bool) -> [String] {
        guard everyWindow else { return docked }
        var seen = Set(docked)
        return docked + open.filter { seen.insert($0).inserted }
    }

    /// The opacity of an orb holding `ids`: full while the setting is off, while any of them is put away, or while
    /// any of them wants the person (`wants`, Vision Pro's bar); fainter when every one is open and quiet (a machine's
    /// orb holds several).
    public static func opacity(of ids: [String], docked: (String) -> Bool, everyWindow: Bool, wants: Bool = false) -> Double {
        guard everyWindow, !wants, !ids.contains(where: docked) else { return 1 }
        return openOpacity
    }
}

/// Vision Pro's dock as a bar of every window, rebuilt for what it was made for (D119; the owner, 2026-12-16: "It was
/// initially built as a way for me to see windows and tabs as they need attention. The version we have right now isn't
/// working... it has to be resized manually as windows are added to it... It's too big on vision pro, like it needs a
/// 1/2 size version (or a slider with 5 stops). It doesn't stay in position when the last window moves and the
/// connections shows up"). Always a row: visionOS keeps a window's bar where it is and grows the window up from it, so
/// a column climbed out of sight, while a row of one height only widens around its bar. It takes the size of its orbs,
/// at one of five sizes; nothing is resized by hand or kept. Past its widest it scrolls.
public enum GlassOrbBar {
    /// An orb's room at full size: with a ring of tabs, without one, and its height (a ring's width and a little).
    public static let ringedWidth: CGFloat = 280
    public static let plainWidth: CGFloat = 200
    public static let height: CGFloat = 320
    /// Connections at the bar's start, the app's icon in its orb: the room it has alone (`GlassConnectionsWindowSize`),
    /// its circle a window orb's. It was drawn at three quarters from 0.4.705 (the owner, 2026-12-19: "The Connection
    /// icon is significantly smaller than the orb for a machine?", then "Connections same size"); a third larger
    /// before that.
    public static let connectionsWidth: CGFloat = GlassConnectionsWindowSize.orbSide
    /// Between the bar's edge and its orbs, and between Connections and the first orb, at full size.
    public static let inset: CGFloat = 16
    public static let connectionsGap: CGFloat = 16
    /// Its widest, about six orbs with rings at full size; past it, it scrolls. Not scaled: smaller orbs, more of them.
    public static let widest: CGFloat = 1700
    /// The narrowest window visionOS makes.
    public static let narrowest: CGFloat = 320
    /// How far forward an orb whose window wants the person stands, at full size, toward the person and out of the
    /// line: the window's tabs glow already, and the orbs keep their places (a line that reordered itself would shuffle
    /// as agents go between working and waiting). The bar's only depth to see (the owner, 2026-12-19: "I don't see a
    /// pattern in the use of depth", then "depth only for needs you"): what keeps names over what they cross is a few
    /// points (`step`, `GlassOrbRing.lift`), where it was 5 a step along the line and 12 to 16 for dots.
    public static let wantsLift: CGFloat = 48

    /// How far in front of the line an orb `steps` from its end stands: each a little in front of the ones after it,
    /// toward where names open, so a name lies over the next orb's dots (the owner, 2026-10-26: "I was looking at the
    /// one on the left and the one to the right opened"). More than a ring's own span apart; drawing order does not do
    /// it, as each dot is a layer of its own.
    public static func standOff(steps: Int) -> CGFloat { CGFloat(max(steps, 0)) * step }
    public static let step: CGFloat = GlassOrbRing.orderSpan + 0.5

    /// The bar's five sizes, half to whole, and the one it starts at.
    public static let sizeKey = "com.glasspowertools.orbs.dockSize.stop"
    public static let scales: [CGFloat] = [0.5, 0.625, 0.75, 0.875, 1]
    public static let defaultStop = 2

    /// The scale at `stop`, held to the five (a stored value from elsewhere, `defaults write`, can be anything).
    public static func scale(atStop stop: Int) -> CGFloat {
        scales[min(max(stop, 0), scales.count - 1)]
    }

    /// Connections' room, then each orb's, at `scale`.
    public static func sizes(ringed: [Bool], scale: CGFloat) -> [CGSize] {
        [CGSize(width: connectionsWidth * scale, height: height * scale)]
            + ringed.map { CGSize(width: ($0 ? ringedWidth : plainWidth) * scale, height: height * scale) }
    }

    /// The bar around Connections and orbs (`ringed`, one each) at `scale`: every orb, or the whole ones that fit in
    /// `widest`; one orb high; never narrower than visionOS makes a window.
    public static func size(ringed: [Bool], scale: CGFloat, widest: CGFloat = widest) -> CGSize {
        GlassOrbLine.fitted(sizes(ringed: ringed, scale: scale), .horizontal, inset: inset * scale,
                            gapAfterFirst: connectionsGap * scale, longest: widest,
                            minimum: CGSize(width: narrowest, height: 0))
    }

    /// The bar closes only when Shrink to Orb no longer goes into it and nothing waits in it. Until 0.4.705 it closed
    /// whenever only Connections was left, and opened again wherever visionOS put it.
    public static func closes(inDock: Bool, holdsAWindow: Bool, holdsConnections: Bool) -> Bool {
        !inDock && !holdsAWindow && !holdsConnections
    }
}

/// The dock's orbs in one line, Connections first and set apart: left to right in a row, each standing on the row's
/// middle; top to bottom in a column, each on the column's middle.
public enum GlassOrbLine {
    /// Frames for items of `sizes`, in order, along `orientation`. The first is set apart by `gapAfterFirst`.
    public static func frames(of sizes: [CGSize], _ orientation: GlassOrbDockOrientation,
                              gapAfterFirst: CGFloat = 0) -> [CGRect] {
        let thickness = sizes.map { orientation == .horizontal ? $0.height : $0.width }.max() ?? 0
        var along: CGFloat = 0
        return sizes.enumerated().map { index, size in
            if index == 1 { along += gapAfterFirst }
            defer { along += orientation == .horizontal ? size.width : size.height }
            switch orientation {
            case .horizontal:
                return CGRect(x: along, y: (thickness - size.height) / 2, width: size.width, height: size.height)
            case .vertical:
                return CGRect(x: (thickness - size.width) / 2, y: along, width: size.width, height: size.height)
            }
        }
    }

    /// What the line of `sizes` takes up.
    public static func size(of sizes: [CGSize], _ orientation: GlassOrbDockOrientation,
                            gapAfterFirst: CGFloat = 0) -> CGSize {
        let frames = frames(of: sizes, orientation, gapAfterFirst: gapAfterFirst)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    /// The dock's size around the line: every orb, or the whole orbs that fit in `longest` along it (at least the first),
    /// the rest scrolled to; one orb thick; `inset` between the edge and the orbs; never under `minimum`. Whole points,
    /// rounded up, so the same orbs fit again in what it is given.
    public static func fitted(_ sizes: [CGSize], _ orientation: GlassOrbDockOrientation, inset: CGFloat,
                              gapAfterFirst: CGFloat = 0, longest: CGFloat = .greatestFiniteMagnitude,
                              minimum: CGSize = .zero) -> CGSize {
        let frames = frames(of: sizes, orientation, gapAfterFirst: gapAfterFirst)
        guard !frames.isEmpty else { return minimum }
        let ends = frames.map { orientation == .horizontal ? $0.maxX : $0.maxY }
        let room = longest - 2 * inset
        let length = ends.last { $0 <= room + 0.5 } ?? ends[0]
        let thickness = frames.map { orientation == .horizontal ? $0.maxY : $0.maxX }.max() ?? 0
        let size = orientation == .horizontal
            ? CGSize(width: length, height: thickness) : CGSize(width: thickness, height: length)
        return CGSize(width: max((size.width + 2 * inset).rounded(.up), minimum.width),
                      height: max((size.height + 2 * inset).rounded(.up), minimum.height))
    }
}

/// The dock's longest along its line, as the person's hand last left it (the owner, 2026-11-05: "we are artificially
/// constraining the dock size. if it will fit one more and i rezize to ftt, that should be the new max width"). Until
/// then each dock has a longest of its own, past which it scrolls; a dock dragged longer shows the orbs that now fit and
/// keeps that longest, and one dragged shorter keeps a shorter one. The dock still fits its orbs within it, one orb
/// thick: fewer orbs, shorter. A row's and a column's are kept apart, on this device.
/// Who is moving the Mac's dock: the dock itself, springing to its orbs, or a hand on its edge. The owner, 2026-11-19,
/// after a relaunch with six windows in the dock: "the dock only showed 4 orbs... even after I tried to resize. I
/// clicked an orb and was then able to resize"; asked how it should be, "launch at whatever I set it to or smaller as
/// necessary". The hand wins: its drag stops a spring under way, the dock waits for it to let go before fitting itself
/// again, and only its drag changes the length the dock keeps. A spring counts as the dock's own for its length and a
/// moment more, never longer: a count of springs under way, which a spring whose display link stopped never took back,
/// could hold off every drag after it until the next orb came or went.
public struct GlassOrbDockMotion: Equatable, Sendable {
    /// When the spring under way started, and how long it runs.
    public private(set) var springStart: TimeInterval?
    public private(set) var springLength: TimeInterval = 0
    /// A hand is on the dock's edge.
    public private(set) var handHolds = false
    /// The dock is setting its own frame this moment.
    public var settingFrame = false

    /// How long past its own length a spring still counts as the dock's.
    public static let grace: TimeInterval = 0.5

    public init() {}

    /// A move or a size change now is the dock's own, not the person's.
    public func isDocksOwn(at now: TimeInterval) -> Bool {
        if settingFrame { return true }
        guard let springStart else { return false }
        return now - springStart < springLength + Self.grace
    }

    public mutating func springStarted(at now: TimeInterval, lasting length: TimeInterval) {
        springStart = now
        springLength = length
    }

    public mutating func springEnded() { springStart = nil }

    /// AppKit began a live resize: a hand's while the mouse button is down (the dock's own springs set frames without
    /// animating them, which AppKit doesn't tell as a live resize). True when a spring under way is to stop for it.
    public mutating func liveResizeStarted(mouseDown: Bool) -> Bool {
        guard mouseDown else { return false }
        handHolds = true
        defer { springStart = nil }
        return springStart != nil
    }

    /// The live resize ended: true when it was a hand's, whose length the dock keeps.
    public mutating func liveResizeEnded() -> Bool {
        defer { handHolds = false }
        return handHolds
    }

    /// The dock may fit itself to its orbs: not while a hand holds its edge.
    public var mayFit: Bool { !handHolds }
}

public enum GlassOrbDockLongest {
    public static func key(_ orientation: GlassOrbDockOrientation) -> String {
        "com.glasspowertools.orbs.dockLongest." + orientation.rawValue
    }

    /// The longest kept for `orientation`, if the person has set one.
    public static func kept(_ orientation: GlassOrbDockOrientation, in defaults: UserDefaults) -> CGFloat? {
        let value = defaults.double(forKey: key(orientation))
        return value > 0 ? CGFloat(value) : nil
    }

    public static func keep(_ longest: CGFloat, _ orientation: GlassOrbDockOrientation, in defaults: UserDefaults) {
        defaults.set(Double(longest), forKey: key(orientation))
    }

    /// The longest a hand leaves the dock at, `length` along its line: up to the end of the orb nearest where it let go,
    /// so an orb more than half shown is shown whole and one less than half goes; past every orb, the length itself,
    /// room for orbs still to come. Never less than the first's, nor more than `largest`.
    public static func fromHand(_ length: CGFloat, sizes: [CGSize], _ orientation: GlassOrbDockOrientation,
                                inset: CGFloat, gapAfterFirst: CGFloat, largest: CGFloat) -> CGFloat {
        let ends = GlassOrbLine.frames(of: sizes, orientation, gapAfterFirst: gapAfterFirst)
            .map { (orientation == .horizontal ? $0.maxX : $0.maxY) + 2 * inset }
        guard let first = ends.first, let last = ends.last else { return min(length, largest) }
        let starts = [first] + ends.dropLast()
        let longest: CGFloat
        if length >= last {
            longest = length
        } else if let shown = ends.indices.last(where: { length >= (starts[$0] + ends[$0]) / 2 }) {
            longest = ends[shown]
        } else {
            longest = first
        }
        return min(max(longest, first), largest).rounded(.up)
    }
}

public extension GlassOrbDockOrder {
    /// Where an orb carried to `point` lands among orbs at `frames` (the carried one among them): on
    /// the one under it; before them all over `before` (Connections) or ahead of the first; after
    /// them all anywhere else.
    static func landing(at point: CGPoint, frames: [CGRect], before: CGRect? = nil) -> Landing {
        if let index = frames.firstIndex(where: { $0.contains(point) }) { return .on(index) }
        if before?.contains(point) == true { return .first }
        guard let first = frames.first else { return .last }
        if point.y < first.minY || (point.y < first.maxY && point.x < first.minX) { return .first }
        return .last
    }
}

/// The room either side of an orb's middle, within the dock.
public struct GlassOrbNameRoom: Equatable, Sendable {
    public var leading: CGFloat
    public var trailing: CGFloat

    public init(leading: CGFloat, trailing: CGFloat) {
        self.leading = leading
        self.trailing = trailing
    }
}

/// Which way a dot's name opens from it.
public enum GlassOrbNameSide {
    /// From the dot's middle to the end of its widest name: the dot's half, the gap, the name and the
    /// capsule's end (`GlassSessionOrbView.openingDot`).
    public static func reach(dotDiameter: CGFloat, nameWidth: CGFloat) -> CGFloat {
        dotDiameter / 2 + 4 + nameWidth + 16
    }

    /// Whether it opens toward the leading side: when the room past the dot toward the trailing
    /// edge is less than a name needs, and the leading side has more.
    public static func opensLeading(trailingRoom: CGFloat, leadingRoom: CGFloat, needs: CGFloat) -> Bool {
        trailingRoom < needs && leadingRoom > trailingRoom
    }
}

/// A ring's dots as `GlassOrbRingLayout` lays them out: evenly around the orb from its top, in the
/// ring's own space, x growing toward the trailing side (mirrored with the layout in a right-to-left
/// language).
public enum GlassOrbRing {
    /// The middle of dot `index` of `count`, `radius` from the orb's.
    public static func center(of index: Int, count: Int, radius: CGFloat) -> CGPoint {
        let angle = -Double.pi / 2 + 2 * Double.pi * Double(index) / Double(max(count, 1))
        return CGPoint(x: radius * cos(angle), y: radius * sin(angle))
    }

    /// How far dot `index` is toward the leading side, from 0 (the trailing-most) to 1 (the leading-most): standing a
    /// little further off its orb, so a name opening toward the trailing side lies over the dots it crosses (`lift`).
    public static func standing(of index: Int, count: Int) -> CGFloat {
        (1 - center(of: index, count: count, radius: 1).x) / 2
    }

    /// How far dot `index` of `count` stands off its orb: `onOrb`, and up to `orderSpan` more the further it lies to the
    /// leading side, so an open name lies over the dots it crosses on its way to the trailing side instead of under
    /// them (the owner, 2026-10-26: "I was looking at the one on the left and the one to the right opened"). The same in
    /// a right-to-left language: the layout is mirrored. Until 2026-12-19 it was 12 to 16 points, which the owner saw
    /// as depth with no pattern ("depth only for needs you"); 2 to 3 is too little to read as depth.
    public static func lift(of index: Int, count: Int) -> CGFloat {
        onOrb + orderSpan * standing(of: index, count: count)
    }
    /// Glass laid on glass needs to stand off it. On the orb's own plane a dot's capsule went clear, the orb showed
    /// through an open name, and a dot's mark dimmed behind its own glass (the visionOS 27.2 simulator, 2026-12-19);
    /// open names must stay over the orb (the owner: "they need to remain on top!").
    public static let onOrb: CGFloat = 2
    /// Between the trailing-most dot and the leading-most. Drawing order does not do it: each dot standing off its orb
    /// is a layer of its own, and with all of them at `onOrb` a later dot covered an earlier one's open name whatever
    /// its `zIndex` (the simulator, 2026-10-26 and 2026-12-19).
    public static let orderSpan: CGFloat = 1

    /// The dots drawn over dot `index`'s open name that lie across it, whose capsule is
    /// `width` long from its dot's far edge. Only a name opening toward the leading side
    /// (`GlassOrbNameSide`) has any: they make way while it is open, rather than cover it (the owner,
    /// 2026-10-27: "left seems to overlap even when looking at the right").
    public static func makingWay(for index: Int, count: Int, opensLeading: Bool, width: CGFloat,
                                 radius: CGFloat, dotDiameter: CGFloat) -> [Int] {
        let dot = center(of: index, count: count, radius: radius)
        // The capsule is its dot's circle drawn along a line to the far end.
        let end = dot.x + (opensLeading ? -1 : 1) * max(width - dotDiameter, 0)
        let (low, high) = (min(dot.x, end), max(dot.x, end))
        return (0..<count).filter { other in
            guard other != index, standing(of: other, count: count) > standing(of: index, count: count) else { return false }
            let point = center(of: other, count: count, radius: radius)
            // More than a point of the dot over the capsule.
            return hypot(point.x - min(max(point.x, low), high), point.y - dot.y) < dotDiameter - 1
        }
    }
}

/// Where a window comes back from the dock.
public enum GlassOrbDockSide: String, Equatable, Sendable {
    case above, leading, trailing

    /// Turned this far, the head is turned to the dock; less, the dock is straight ahead.
    public static let turned = 10 * Double.pi / 180

    /// A wide dock's window comes back above it. A tall one's comes back beside it: away from where
    /// the person turned to see it when the head is known (in Focus Mode, the only place visionOS
    /// tells it), with the dock off to their left (the head turned left, a positive heading) to its
    /// trailing side, off to their right to its leading side; ahead of them, or with no heading
    /// known, on the side they chose in Settings (`otherwise`).
    public static func returning(tall: Bool, headYaw: Double?, otherwise: GlassOrbDockSide = .trailing) -> GlassOrbDockSide {
        guard tall else { return .above }
        guard let headYaw, headYaw.isFinite, abs(headYaw) >= turned else { return otherwise == .above ? .trailing : otherwise }
        return headYaw > 0 ? .trailing : .leading
    }

    /// A heading for a direction the head faces: 0 down −z, positive turned left (RealityKit's).
    public static func heading(forwardX x: Double, forwardZ z: Double) -> Double { atan2(-x, -z) }
}

/// What a pinch and hold on the dock's Connections orb offers (the owner, 2026-10-26: favorites and
/// recents, and Settings): the favorite machines, then up to `recentCount` others by when they were
/// last connected, newest first; only machines with a service this device can open.
public enum GlassOrbDockMenu {
    public static let recentCount = 5

    public static func machines<ID: Hashable>(_ ids: [ID], isFavorite: (ID) -> Bool, lastConnected: (ID) -> Date?,
                                              canOpen: (ID) -> Bool) -> (favorites: [ID], recents: [ID]) {
        let openable = ids.filter(canOpen)
        let favorites = openable.filter(isFavorite)
        let recents = openable
            .filter { !isFavorite($0) && lastConnected($0) != nil }
            .sorted { (lastConnected($0) ?? .distantPast) > (lastConnected($1) ?? .distantPast) }
        return (favorites, Array(recents.prefix(recentCount)))
    }
}
