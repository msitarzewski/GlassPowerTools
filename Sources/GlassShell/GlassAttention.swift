//
//  GlassAttention.swift
//  Glass Power Tools — GlassShell
//
//  What a tab wants of the person, wherever it is shown, and how that looks: a bar at the leading edge of its row or
//  its card, in the colour of the one that matters most (the owner, 2026-11-28, choosing mockup E "with the full green
//  for done": "This will need to transfer to every version across all platforms too"). Its mark says only that it is
//  working, by pulsing ("The mark, pulsing is for working. The orange background is too much now").
//
//  It replaced three ways of saying one thing: an orange glow beneath a row or a card (`GlassBell`, 2026-11-03), the
//  mark turned orange for an agent waiting (agent tabs, phase 1), and a bar under the mark (2026-11-28, the same
//  morning). Where the system draws the item — a tab bar's or a menu's — a symbol in the colour stands in
//  (`symbolName`); where a mark alone stands for the tab — an orb's ring — the colour glows behind the mark.
//

import SwiftUI

public enum GlassAttention: Int, Comparable, Sendable, CaseIterable {
    /// Its agent waits for the person: a permission, a question, a login.
    case needsYou
    /// Its agent stopped with an error, unseen since.
    case error
    /// Its terminal rang its bell out of sight, unseen since.
    case bell
    /// Its agent finished out of sight, unseen since.
    case done
    /// A person took it over from the agent that drives it (agent tabs): that agent's messages wait.
    case takenOver

    /// The more urgent first: an agent waiting outweighs one finished.
    public static func < (lhs: GlassAttention, rhs: GlassAttention) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The one that matters most of several; nil when none does.
    public static func first(_ attentions: some Sequence<GlassAttention?>) -> GlassAttention? {
        attentions.compactMap { $0 }.min()
    }

    /// The bar's colour: the system's, so each follows light and dark.
    public var color: Color {
        switch self {
        case .needsYou: .orange
        case .error: .red
        case .bell: GlassBell.color
        case .done: .green
        case .takenOver: .gray
        }
    }

    /// Said after the tab's name by VoiceOver, and shown where words are.
    public var word: String {
        switch self {
        case .needsYou: "Needs you"
        case .error: "Error"
        case .bell: GlassBell.accessibilityWord
        case .done: "Done"
        case .takenOver: "Taken over"
        }
    }

    /// Where the system draws the item and no bar can go: a tab bar's icon, a menu's.
    public var symbolName: String {
        switch self {
        case .needsYou: "hand.raised.fill"
        case .error: "exclamationmark.triangle.fill"
        case .bell: "bell.fill"
        case .done: "checkmark.circle.fill"
        case .takenOver: "person.fill"
        }
    }
}

/// The bar's sizes: a row's, and a card's or a tile's, which is larger.
public enum GlassAttentionBarStyle: Sendable {
    /// At a list row's leading edge, out in the row's margin by `margin` points so it keeps clear of the mark.
    case row(margin: CGFloat = 8)
    /// Inside a card's leading edge: a card's edge is its own (a carousel's tiles are each clipped to themselves).
    case card

    var width: CGFloat {
        switch self {
        case .row: 3
        case .card: 4
        }
    }

    var vertical: CGFloat {
        switch self {
        case .row: 4
        case .card: 12
        }
    }

    var offset: CGFloat {
        switch self {
        case .row(let margin): -margin
        case .card: 6
        }
    }
}

public extension View {
    /// The bar at its leading edge in `attention`'s colour; nothing while it wants nothing.
    func glassAttentionBar(_ attention: GlassAttention?, _ style: GlassAttentionBarStyle = .row()) -> some View {
        overlay(alignment: .leading) {
            if let attention {
                Capsule()
                    .fill(attention.color)
                    .frame(width: style.width)
                    .padding(.vertical, style.vertical)
                    .offset(x: style.offset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: attention)
    }

    /// The colour glowing behind a mark that alone stands for its tab (an orb's ring), the mark in its own colour.
    func glassAttentionGlow(_ attention: GlassAttention?) -> some View {
        background {
            if let attention {
                Circle()
                    .fill(attention.color)
                    .scaleEffect(1.25)
                    .blur(radius: 5)
                    .opacity(0.75)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
