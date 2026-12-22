//
//  TerminalTabMark.swift
//  Glass Power Tools — GlassTerminal
//
//  A terminal tab's icon wherever tabs are listed: the Mac window's sidebar and Vision Pro's (the
//  owner, 2026-10-21: "instead of a generic terminal icon, we replace it with the running agent and
//  color it as required... then pulse it as work is happening"). The coding agent running in the
//  tab, in the agent's own colour, else a terminal in the window's; pulsing while a terminal in the
//  tab prints. It replaces the wave the Mac drew under a busy row, so both platforms say it the same
//  way. Show All Windows keeps its wave: a card is not a row.
//
//  The agents' marks are template pictures, not SF Symbols, so Apple's symbol effects can't move
//  them: the pulse is the mark's own opacity, the same for a mark and a symbol.
//

import SwiftUI
import GlassShell
import GlassTerminalEmulator

struct TerminalTabMark: View {
    /// The agent running in the tab, if any.
    let agent: TerminalAgent?
    /// The colour with no agent, or with an agent whose mark has no colour of its own (Cursor's,
    /// Kimi's are black): the window's tint or its workgroup's.
    let color: Color
    /// A terminal in the tab printed in the last moment.
    let working: Bool
    /// Its side in points; nil is a list's symbol at the row's text size.
    var size: CGFloat? = nil
    /// What its tab wants, glowing behind it, where the mark alone stands for the tab (an orb's ring); a row shows it
    /// as the bar at its edge instead, and passes nil (`GlassAttention`). The mark keeps its own colour either way: it
    /// says only that the tab is working (the owner, 2026-11-28).
    var attention: GlassAttention? = nil
    /// How many helpers its agent has at work in the background (Claude Code's background agents): a count at the
    /// mark's top corner, in its colour, while there are any (the owner, 2026-11-28: "It'd be cool to see how many
    /// background agents are running per tab. Maybe a badge?"). The mark pulses meanwhile: they are work.
    var helpers: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The mark's side, as a list's symbol is drawn at the row's text size.
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 16

    var body: some View {
        let tint = agent?.accent?.color ?? color
        let mark = icon
            .foregroundStyle(tint)
            .glassAttentionGlow(attention)
        Group {
            // Breathing as an animation between its two ends, which SwiftUI runs at the display's own rate without
            // drawing the mark again. It was the mark drawn again up to 30 times a second, stepping, and standing
            // still whenever the app was busy: likely part of what the owner saw in the orb dock (2026-11-02:
            // "low framerate … what looks like a 4 bit color animation").
            if working && !reduceMotion {
                mark.phaseAnimator([Self.full, Self.faint]) { mark, opacity in
                    mark.opacity(opacity)
                } animation: { _ in
                    .easeInOut(duration: Self.breath / 2)
                }
            } else {
                mark
            }
        }
        // Over the mark, not beside it: the row's text and the tree's lines keep their places. Still while the mark
        // breathes, so the number stays readable.
        .overlay(alignment: .topTrailing) {
            if helpers > 0 {
                let badge = (size ?? side) * 0.68
                Text(helpers > 99 ? "99+" : "\(helpers)")
                    .font(.system(size: badge * 0.72, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, badge * 0.22)
                    .frame(minWidth: badge, minHeight: badge)
                    .background(Capsule().fill(tint))
                    .overlay(Capsule().strokeBorder(.background, lineWidth: 1))
                    .fixedSize()
                    .offset(x: badge * 0.45, y: -badge * 0.4)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: helpers)
        .accessibilityHidden(true)
    }

    /// The count said with a tab's other words.
    static func helpersWords(_ count: Int) -> String? {
        switch count {
        case 0: nil
        case 1: "1 background agent"
        default: "\(count) background agents"
        }
    }

    @ViewBuilder
    private var icon: some View {
        if let agent {
            agent.markImage
                .resizable()
                .scaledToFit()
                .frame(width: size ?? side, height: size ?? side)
        } else if let size {
            Image(systemName: "apple.terminal")
                .font(.system(size: size * 0.85, weight: .semibold))
        } else {
            Image(systemName: "apple.terminal")
        }
    }

    /// A breath every 1.4 seconds, between full and a third: seen at a glance, and never gone.
    static let breath: Double = 1.4
    static let full: Double = 1
    static let faint: Double = 0.3
}

/// A terminal session's mark, kept current by itself: its agent as its title or its tmux pane names it,
/// pulsing while it prints; what it wants glowing behind it, when `showsAttention` (an orb's ring, in the dock or
/// where the window shrank). Vision Pro's sidebar rows and the window's orb draw it, so both say the
/// same of each terminal (the owner, 2026-10-21: "make sure they represent the llm cli like the
/// sidebar does").
struct TerminalSessionMark: View {
    let session: TerminalSession
    let color: Color
    var size: CGFloat? = nil
    /// Where the mark alone stands for the tab, so what it wants shows behind it; a row has its bar instead.
    var showsAttention = false

    var body: some View {
        // Read first: drawn again as output starts and stops, by then with the title an agent set. An agent's own word
        // for its state comes first where it gives one (agent tabs, phase 1): working pulses.
        let model = session.terminalHostModel
        let working = Self.working(session)
        TerminalTabMark(agent: GlassTerminalCapability.agent(of: session), color: color, working: working, size: size,
                        attention: showsAttention ? model.attention : nil,
                        helpers: model.programStatus.helpersWorking)
    }
}

extension TerminalSessionMark {
    /// The mark pulses: an agent's own word for its state where it gives one, else the terminal printing. A collapsed
    /// row's count asks it of the tabs it hides (D126).
    static func working(_ session: TerminalSession) -> Bool {
        let model = session.terminalHostModel
        return TerminalTabActivity.of([model.programStatus]).map { $0 == .working } ?? model.outputActivity.isActive
    }

    /// Drawn where the shell asks (`GlassSessionMarkPlacement`): alone on an orb's ring, at its side, what it wants
    /// behind it; at the head of a row (Active's), at the row's text size, the row's bar saying what it wants.
    static func placed(_ placement: GlassSessionMarkPlacement, session: TerminalSession, color: Color) -> AnyView {
        switch placement {
        case .alone(let side): AnyView(TerminalSessionMark(session: session, color: color, size: side, showsAttention: true))
        case .row: AnyView(TerminalSessionMark(session: session, color: color))
        }
    }
}

extension TerminalTabMark {
    /// A tmux session running on a machine, as its listing says (Active's running rows): its agent in its colour, still,
    /// since the listing is minutes old at most (`GlassShellModel.runningSessionsMaxAge`), and not a pulse; its bell
    /// glowing behind it alone on an orb's ring where the bell is kept (`TerminalTmux.bellOption`).
    static func placed(_ placement: GlassSessionMarkPlacement, listed: TerminalTmux.Session) -> AnyView {
        let agent = GlassTerminalCapability.agent(of: listed)
        switch placement {
        case .alone(let side):
            return AnyView(TerminalTabMark(agent: agent, color: .secondary, working: false, size: side,
                                           attention: listed.bell ? .bell : nil))
        case .row:
            return AnyView(TerminalTabMark(agent: agent, color: .secondary, working: false))
        }
    }
}
