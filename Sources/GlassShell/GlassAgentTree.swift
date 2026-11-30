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

import SwiftUI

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
    /// list's spacing between rows, so one row's part meets the next's.
    public func glassAgentTreeLines(_ branch: GlassAgentTreeBranch, reach: CGFloat) -> some View {
        backgroundPreferenceValue(GlassAgentTreeMarkBounds.self) { mark in
            GlassAgentTreeLines(branch: branch, mark: mark, reach: reach)
        }
    }
}

/// The lines behind one row: down from a driver's mark, and in a worker's row down from above, turning into its mark.
/// Opaque, so where two rows' parts overlap nothing shows darker. The line runs under the driver's mark's middle: a
/// worker's mark is the same distance in from its indent as the driver's from the edge.
struct GlassAgentTreeLines: View {
    let branch: GlassAgentTreeBranch
    let mark: Anchor<CGRect>?
    let reach: CGFloat

    /// The room left between a line and the mark it meets.
    static let gap: CGFloat = 3

    var body: some View {
        if branch != .none, let mark {
            GeometryReader { space in
                let bounds = space[mark]
                let x = bounds.midX - (branch == .trunk ? 0 : GlassAgentTreeBranch.indent)
                let top = -reach, foot = space.size.height + reach
                Path { path in
                    switch branch {
                    case .none:
                        break
                    case .trunk:
                        path.move(to: CGPoint(x: x, y: bounds.maxY + Self.gap))
                        path.addLine(to: CGPoint(x: x, y: foot))
                    case .tee, .last:
                        path.move(to: CGPoint(x: x, y: top))
                        path.addLine(to: CGPoint(x: x, y: branch == .tee ? foot : bounds.midY))
                        path.move(to: CGPoint(x: x, y: bounds.midY))
                        path.addLine(to: CGPoint(x: bounds.minX - Self.gap, y: bounds.midY))
                    }
                }
                .stroke(Color.gray, lineWidth: 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
