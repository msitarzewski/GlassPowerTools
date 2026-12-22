//
//  GlassAgentTree.swift
//  Glass Power Tools — GlassShell
//
//  The tree of agents in a list (agent tabs, `tasks/2026-11/2026-11-27_agent-tabs.md`): a line from a driver's mark
//  down to each of its workers', turning into theirs (the owner, 2026-11-28: "creating a more precise aligned tree for
//  nested agents would be cool"). The Mac sidebar's tabs drew it first; Active's rows draw it for workers listed under
//  their driver (the owner, 2026-11-28: "show the workers under the lead, faded and unselectable … Linked like the tab
//  view"). Each row draws its part, past its top and foot by the list's spacing so the parts meet, measured from the
//  row's mark (`glassAgentTreeMark`), which a label sets by its title's first line, not the row's middle.
//
//  An agent's tabs collapse under it (D126; the owner, 2026-12-20: "We should be able to 'turn up' a tab with kids to
//  simplify the tab display"): the count of the tabs hidden takes the place of the line down from its mark, and a
//  click on the row's leading edge, where its status bar is, collapses and expands them (`GlassAgentFold`).
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

/// A row's place in its list's tree of agents.
public enum GlassAgentTreeBranch: Equatable, Sendable {
    case none
    /// A driver with a worker under it: a line down from its mark.
    case trunk
    /// A worker with another of its driver's under it: the line comes in from above, turns to its mark, and goes on.
    case tee
    /// Its driver's last worker: the line comes in from above and turns to its mark.
    case last

    /// How far a worker's row is set in: enough for the line to turn into its mark.
    public static let indent: CGFloat = 22

    /// The branch of the row at `index`, in the list's order: only where a worker's rows are together under its
    /// driver. A worker away from its driver keeps its indent and loses its line, which would otherwise cross other rows.
    public static func of<ID: Equatable>(_ index: Int, in rows: [(id: ID, driver: ID?)]) -> GlassAgentTreeBranch {
        guard rows.indices.contains(index) else { return .none }
        let row = rows[index]
        let next = index + 1 < rows.count ? rows[index + 1] : nil
        guard let driver = row.driver else { return next?.driver == row.id ? .trunk : .none }
        // Joined to its driver through the rows above: each the driver, or another of its workers.
        var above = index - 1
        while above >= 0, rows[above].driver == driver { above -= 1 }
        guard above >= 0, rows[above].id == driver else { return .none }
        return next?.driver == driver ? .tee : .last
    }
}

/// Where a row's mark is, for the tree's lines to meet it.
public struct GlassAgentTreeMarkBounds: PreferenceKey {
    public static let defaultValue: Anchor<CGRect>? = nil
    public static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

extension View {
    /// This is the row's mark, which the tree's lines meet.
    public func glassAgentTreeMark() -> some View {
        anchorPreference(key: GlassAgentTreeMarkBounds.self, value: .bounds) { $0 }
    }

    /// The row's part of the tree's lines, behind it. `reach`: how far past its own top and foot the line goes, the
    /// list's spacing between rows, so one row's part meets the next's. `collapsed`: an agent's row with tabs hidden
    /// under it, whose count stands where its line starts, breathing while one of them works.
    public func glassAgentTreeLines(_ branch: GlassAgentTreeBranch, reach: CGFloat,
                                    collapsed: GlassAgentCollapsed? = nil) -> some View {
        backgroundPreferenceValue(GlassAgentTreeMarkBounds.self) { mark in
            GlassAgentTreeLines(branch: branch, mark: mark, reach: reach, collapsed: collapsed)
        }
    }

    /// Where a click collapses or expands the tabs an agent's row opened (D126; the owner: "A click on the far left side
    /// where status is acts as the click to fold/unfold"): the row's leading edge, from its status bar `outset` out past it
    /// to its mark, and under the mark, where its count or line starts. Nothing for a row with no tabs under it (`collapsed`
    /// nil). `name`: the row's, for VoiceOver.
    public func glassAgentFoldTarget(_ collapsed: Bool?, hidden: Int, name: String, outset: CGFloat = 8,
                                     identifier: String? = nil, toggle: @escaping () -> Void) -> some View {
        overlayPreferenceValue(GlassAgentTreeMarkBounds.self) { mark in
            if let collapsed, let mark {
                GlassAgentFoldTarget(collapsed: collapsed, hidden: hidden, name: name, mark: mark, outset: outset,
                                     identifier: identifier, toggle: toggle)
            }
        }
    }
}

/// Collapsing an agent's tabs under it (D126). Pure, so each platform's sidebar asks it the same way: which rows show, and
/// for each collapsed agent's row, how many are hidden, what they want and whether one works.
public struct GlassAgentFold<ID: Hashable> {
    /// One row of the list, in its order. What it wants and whether it works are asked only of a tab under a collapsed
    /// row, so a list with nothing collapsed redraws for none of it.
    public struct Row {
        public var id: ID
        /// The row whose agent opened this one's; nil for none.
        public var driver: ID?
        public var attention: () -> GlassAttention?
        public var working: () -> Bool
        /// The tab in front: shown though its agent's tabs are collapsed, so you see where you are.
        public var inFront: Bool

        public init(id: ID, driver: ID?, inFront: Bool = false, attention: @escaping () -> GlassAttention?,
                    working: @escaping () -> Bool) {
            self.id = id
            self.driver = driver
            self.inFront = inFront
            self.attention = attention
            self.working = working
        }
    }

    /// The rows shown, in order.
    public let shown: [ID]
    /// The rows that have tabs under them: each can collapse, or is collapsed.
    public let leads: Set<ID>
    /// The rows collapsed, as asked.
    public let collapsing: Set<ID>
    /// Each collapsed agent's row that hides tabs: what it says of them.
    public let collapsed: [ID: GlassAgentCollapsed]

    /// `collapsing`: the agents' rows collapsed. A tab under one is hidden unless its agent waits for you (the owner:
    /// "I like unfold, but only the tab that needs attention") or it is the tab in front.
    public init(_ rows: [Row], collapsing: Set<ID>) {
        self.collapsing = collapsing
        let tabs = rows.map { (id: $0.id, driver: $0.driver) }
        let ids = Set(tabs.map(\.id))
        leads = Set(tabs.compactMap(\.driver).filter(ids.contains))
        var hidden = Set<ID>()
        var families: [ID: [ID]] = [:]
        for lead in rows.map(\.id) where collapsing.contains(lead) {
            let family = GlassAgentFamily.following([lead], in: tabs).filter { $0 != lead }
            families[lead] = family
            hidden.formUnion(family)
        }
        let byID = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        hidden = hidden.filter { id in byID[id].map { !$0.inFront && $0.attention() != .needsYou } ?? false }
        shown = rows.map(\.id).filter { !hidden.contains($0) }
        var collapsed: [ID: GlassAgentCollapsed] = [:]
        for (lead, family) in families {
            let under = family.filter(hidden.contains).compactMap { byID[$0] }
            guard !under.isEmpty else { continue }
            collapsed[lead] = .init(hidden: under.count, attention: GlassAttention.first(under.map { $0.attention() }),
                                    working: under.contains { $0.working() })
        }
        self.collapsed = collapsed
    }

    /// The bar for `row`: its own want, or for a collapsed agent's row the one that matters most of its own and its
    /// hidden tabs' (the owner chose "Count + state").
    public func attention(of id: ID, own: GlassAttention?) -> GlassAttention? {
        guard let under = collapsed[id] else { return own }
        return GlassAttention.first([own, under.attention])
    }

    /// Whether `id`'s row has tabs under it, and if so whether they're collapsed: what its fold target shows.
    public func folded(_ id: ID) -> Bool? {
        leads.contains(id) ? collapsing.contains(id) : nil
    }

    /// The tree's branch of each row shown, by the tab whose agent opened it.
    public func branches(drivers: [ID: ID]) -> [ID: GlassAgentTreeBranch] {
        let rows = shown.map { (id: $0, driver: drivers[$0]) }
        return Dictionary(rows.indices.map { (rows[$0].id, GlassAgentTreeBranch.of($0, in: rows)) },
                          uniquingKeysWith: { first, _ in first })
    }
}

/// What a collapsed agent's row says of the tabs hidden under it (D126).
public struct GlassAgentCollapsed: Equatable, Sendable {
    public var hidden: Int
    /// What they want, the one that matters most.
    public var attention: GlassAttention?
    /// One of them works: the count breathes.
    public var working: Bool

    public init(hidden: Int, attention: GlassAttention?, working: Bool) {
        self.hidden = hidden
        self.attention = attention
        self.working = working
    }
}

/// An agent's tabs (D125): the tabs chosen, every tab an agent among them opened, and every tab one of those opened, in
/// the list's order. They move between windows together, and collapse under it (D126). A tab's `driver` is the tab whose
/// agent opened it; nil for none. Ids in `chosen` the list doesn't hold are left out.
public enum GlassAgentFamily {
    public static func following<ID: Hashable>(_ chosen: Set<ID>, in tabs: [(id: ID, driver: ID?)]) -> [ID] {
        var family = chosen.intersection(tabs.map(\.id))
        // Each pass takes in the tabs opened by one already taken; at most one pass a tab, so a loop of drivers ends.
        var grew = !family.isEmpty
        while grew {
            grew = false
            for tab in tabs where !family.contains(tab.id) {
                if let driver = tab.driver, family.contains(driver) {
                    family.insert(tab.id)
                    grew = true
                }
            }
        }
        return tabs.map(\.id).filter(family.contains)
    }
}

/// The click that collapses or expands an agent's tabs: clear, over the row's leading edge and under its mark, never the
/// mark or the row's words, which select the tab. Looked at on Vision Pro it lights; on a Mac its help says what it does.
struct GlassAgentFoldTarget: View {
    let collapsed: Bool
    let hidden: Int
    let name: String
    let mark: Anchor<CGRect>
    let outset: CGFloat
    let identifier: String?
    let toggle: () -> Void

    var body: some View {
        GeometryReader { space in
            let bounds = space[mark]
            let width = bounds.maxX + GlassAgentTreeLines.gap + outset, height = space.size.height
            // In the button's own space, which starts `outset` before the row: the strip from there to the mark, the row's
            // height, and the column under the mark.
            let shape = GlassAgentFoldShape(rects: [
                CGRect(x: 0, y: 0, width: max(0, bounds.minX - GlassAgentTreeLines.gap + outset), height: height),
                CGRect(x: 0, y: bounds.maxY, width: width, height: max(0, height - bounds.maxY)),
            ])
            ZStack(alignment: .topLeading) {
            Button(action: toggle) {
                // The shape on the label, where the button's own press is: on the button around it, the press went to
                // the shape's view and never reached the button (2026-12-20, the simulators' first run).
                Color.clear
                    .frame(width: width, height: height)
                    .contentShape(shape)
                    #if os(visionOS)
                    .contentShape(.hoverEffect, shape)
                    #endif
            }
            .buttonStyle(.plain)
            #if os(visionOS)
            .hoverEffect(.highlight)
            #endif
            .accessibilityLabel(collapsed ? GlassAgentFoldWords.expand(hidden) : GlassAgentFoldWords.collapse)
            .accessibilityValue(name)
            .accessibilityIdentifier(identifier ?? "")
            // After the button's own words: visionOS wraps a view with help in one more, which words after it name too,
            // a second Collapse for VoiceOver (2026-12-20, the first UI run).
            .help(collapsed ? GlassAgentFoldWords.expand(hidden) : GlassAgentFoldWords.collapse)
            #if os(macOS)
            // The Mac's row offers Collapse and Expand as its own actions and says what it hides; its label, value and
            // identifier come after this target, and named this button too, a second element for one tab.
            .accessibilityHidden(true)
            #endif
            .offset(x: -outset)
            #if os(macOS)
            // The Mac's list draws the status bar in its own margin, outside the row's view, where AppKit gives the row
            // no click: the click is caught before the list's, out to the sidebar's edge (`GlassAgentFoldClicks`). In
            // the row's own space, over the row.
            GlassAgentFoldClicks(areas: Self.macAreas(mark: bounds, height: height), toggle: toggle)
                .frame(width: space.size.width, height: height)
                .accessibilityHidden(true)
            #endif
            }
        }
    }
}

/// What collapsing an agent's tabs is called, in its row's menu, its fold target's help and VoiceOver (D126): the Mac's
/// words for a disclosure, and the help's for the tabs an agent opened.
public enum GlassAgentFoldWords {
    public static let collapse = "Collapse the Tabs It Opened"
    public static func expand(_ hidden: Int) -> String {
        switch hidden {
        case 1: "Expand the Tab It Opened"
        case 2...: "Expand the \(hidden) Tabs It Opened"
        default: "Expand the Tabs It Opened"
        }
    }
    public static let collapseSymbol = "rectangle.compress.vertical"
    public static let expandSymbol = "rectangle.expand.vertical"
    /// Said with a collapsed row, after its own state.
    public static func hiddenWords(_ hidden: Int) -> String {
        hidden == 1 ? "1 tab collapsed under it" : "\(hidden) tabs collapsed under it"
    }
}

extension GlassAgentFoldTarget {
    /// How far left of a Mac sidebar row a click still folds: across the list's margin, where the status bar is, to the
    /// sidebar's edge.
    static let macReach: CGFloat = 24

    /// Where a click folds on the Mac, in the row's space: left of the mark from the sidebar's edge, the row's height;
    /// and under the mark.
    static func macAreas(mark: CGRect, height: CGFloat) -> [CGRect] {
        [CGRect(x: -macReach, y: 0, width: max(0, macReach + mark.minX - GlassAgentTreeLines.gap), height: height),
         CGRect(x: -macReach, y: mark.maxY, width: macReach + mark.maxX + GlassAgentTreeLines.gap,
                height: max(0, height - mark.maxY))]
    }
}

#if os(macOS)
/// A click at a Mac sidebar row's leading edge, where its status bar is, or under its mark, seen before the list gets it
/// (as `MacSidebarClickFocus` watches the sidebar's clicks): it collapses or expands the tabs the row's agent opened,
/// and the list never selects the row for it. `areas` are in this view's space, whose top left is the target's, and may
/// reach past it into the list's margin, where the row's own view takes no clicks. A click with ⌘, ⇧, ⌥ or ⌃ goes to the
/// list as before; a double click folds once.
struct GlassAgentFoldClicks: NSViewRepresentable {
    let areas: [CGRect]
    let toggle: () -> Void

    func makeNSView(context: Context) -> Watcher { Watcher() }
    func updateNSView(_ view: Watcher, context: Context) {
        view.areas = areas
        view.toggle = toggle
    }
    static func dismantleNSView(_ view: Watcher, coordinator: ()) { view.stop() }

    final class Watcher: NSView {
        var areas: [CGRect] = []
        var toggle: (() -> Void)?
        private var monitor: Any?

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                self?.handle(event) ?? event
            }
        }

        /// A mouse-down before the window gets it: nil when it folded (or was the second of a double click there), so
        /// the list never selects for it; otherwise the event, for the list.
        func handle(_ event: NSEvent) -> NSEvent? {
            guard event.type == .leftMouseDown, let window, event.window === window,
                  GlassAgentFoldClicks.folds(at: convert(event.locationInWindow, from: nil), areas: areas,
                                             shown: isHiddenOrHasHiddenAncestor ? .zero : visibleRect,
                                             modifiers: event.modifierFlags) else { return event }
            if event.clickCount == 1 { toggle?() }
            return nil
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    /// Whether a click at `point` folds: in one of `areas`, at a height where the row is in sight (`shown`, its visible
    /// part; empty while hidden or scrolled away), with no modifier key.
    static func folds(at point: CGPoint, areas: [CGRect], shown: CGRect, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard !shown.isEmpty, point.y >= shown.minY, point.y < shown.maxY,
              modifiers.intersection([.command, .shift, .option, .control]).isEmpty else { return false }
        return areas.contains { $0.contains(point) }
    }
}
#endif

/// Two rectangles as one shape: where the fold target takes a click.
private struct GlassAgentFoldShape: Shape {
    let rects: [CGRect]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for part in rects where part.width > 0 && part.height > 0 { path.addRect(part) }
        return path
    }
}

/// The lines behind one row: down from a driver's mark, and in a worker's row down from above, turning into its mark.
/// Opaque, so where two rows' parts overlap nothing shows darker. The line runs under the driver's mark's middle: a
/// worker's mark is the same distance in from its indent as the driver's from the edge.
struct GlassAgentTreeLines: View {
    let branch: GlassAgentTreeBranch
    let mark: Anchor<CGRect>?
    let reach: CGFloat
    var collapsed: GlassAgentCollapsed? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The room left between a line and the mark it meets.
    static let gap: CGFloat = 3
    /// The count's height, under the mark: a line from it starts below.
    static let countHeight: CGFloat = 12

    var body: some View {
        if branch != .none || collapsed != nil, let mark {
            GeometryReader { space in
                let bounds = space[mark]
                let x = bounds.midX - (branch == .trunk ? 0 : GlassAgentTreeBranch.indent)
                let top = -reach, foot = space.size.height + reach
                // A collapsed agent's count stands where its line starts; a line to a tab shown under it starts below.
                let start = bounds.maxY + Self.gap + (collapsed == nil ? 0 : Self.countHeight + Self.gap)
                ZStack(alignment: .topLeading) {
                Path { path in
                    switch branch {
                    case .none:
                        break
                    case .trunk:
                        path.move(to: CGPoint(x: x, y: start))
                        path.addLine(to: CGPoint(x: x, y: foot))
                    case .tee, .last:
                        path.move(to: CGPoint(x: x, y: top))
                        path.addLine(to: CGPoint(x: x, y: branch == .tee ? foot : bounds.midY))
                        path.move(to: CGPoint(x: x, y: bounds.midY))
                        path.addLine(to: CGPoint(x: bounds.minX - Self.gap, y: bounds.midY))
                    }
                }
                .stroke(Color.gray, lineWidth: 1)
                if let collapsed {
                    count(collapsed)
                        .position(x: bounds.midX, y: bounds.maxY + Self.gap + Self.countHeight / 2)
                }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// How many tabs are hidden, in the line's grey, breathing as a working mark does while one of them works.
    @ViewBuilder
    private func count(_ collapsed: GlassAgentCollapsed) -> some View {
        let text = Text(collapsed.hidden > 99 ? "99+" : "\(collapsed.hidden)")
            .font(.system(size: Self.countHeight - 1, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Color.gray)
            .fixedSize()
        if collapsed.working && !reduceMotion {
            text.phaseAnimator([1.0, 0.3]) { text, opacity in
                text.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 0.7)
            }
        } else {
            text
        }
    }
}
