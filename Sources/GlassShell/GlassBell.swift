//
//  GlassBell.swift
//  Glass Power Tools — GlassShell
//
//  A terminal's unseen bell: its colour and its word. It shows as one of the things a tab can want of the person,
//  a bar at the leading edge of its row or its card (`GlassAttention`, 2026-11-28); until then an orange glow beneath
//  the tab, and the tab's icon turned orange on an orb (the owner, 2026-11-03).
//  The notice itself is `TerminalBellNotice`: kept with the terminal, cleared once it is in sight.
//

import SwiftUI

public enum GlassBell {
    /// The bell's colour, everywhere.
    public static let color = Color.orange
    /// Said after a tab's name by VoiceOver.
    public static let accessibilityWord = "Bell rang"
}
