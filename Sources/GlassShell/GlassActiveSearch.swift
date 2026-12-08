//
//  GlassActiveSearch.swift
//  Glass Power Tools — GlassShell
//
//  **Active, narrowed as you type.** The owner (2026-12-01): "We also need a search/filter in the active list on all
//  devices. 50+ session is a lot to pilfer."
//
//  A row is found by what it shows — its name and the line under it — and by what it stands for: its machine's name
//  and other names, the window or set it is listed in and that one's device, a window's tabs, and what runs in it (a
//  terminal's program and its coding agent, "codex", "claude"), which its capability supplies (`searchTerms`). Each word
//  typed must be found in one of those, by the library's own rule (`GlassLibrarySearch`), so "alpha codex" finds Codex at
//  work on alpha, and "ipad" every set on the iPad with what it holds.
//
//  A driver and its workers (agent tabs) stay together: one of them found shows all of them, the tree intact. A
//  machine's notes — not checked, terminals closed — show only when the machine itself is what was searched for.
//

import Foundation
import GlassConnectionKit

/// What Active shows for a search. Pure, so what is found is tested without a screen.
struct GlassActiveSearch {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    /// Nothing typed but spaces: everything shows.
    var isEmpty: Bool { GlassLibrarySearch.words(text).isEmpty }

    /// The machines with what the search finds on each, in the same order; a machine with nothing found is left out.
    @MainActor
    func filter(_ machines: [GlassActiveMachine]) -> [GlassActiveMachine] {
        guard !isEmpty else { return machines }
        return machines.compactMap { machine in
            let names = [machine.name] + machine.otherNames
            let isMachine = finds(names)
            // A window or set by its name and its device's (2026-12-02): all of it; else the sessions in it found.
            let groups = machine.groups.compactMap { group -> GlassActiveGroup? in
                let context = names + [group.name] + group.devices.map(\.name)
                if finds(context) { return group }
                var found = group
                found.rows = rows(group.rows, context: context)
                return found.rows.isEmpty ? nil : found
            }
            // What shows is what can be chosen: a session found in a group, or a set found by its name, among the
            // machine's own.
            let shown = Set(groups.flatMap(\.listed))
            let runningFound = Set(running(machine.running, names: names).map(\.id))
            let found = GlassActiveMachine(
                id: machine.id, name: machine.name,
                sessions: machine.sessions.filter { shown.contains($0.id) || finds(names + Self.fields(of: $0)) },
                running: machine.running.filter { shown.contains($0.id) || runningFound.contains($0.id) },
                notChecked: isMachine ? machine.notChecked : nil,
                closed: isMachine ? machine.closed : nil,
                otherNames: machine.otherNames,
                groups: groups)
            return isMachine || !found.sessions.isEmpty || !found.running.isEmpty || !found.groups.isEmpty ? found : nil
        }
    }

    /// A machine's running sessions the search finds by their own words, a driver and its workers kept together: the
    /// workers are drawn under their driver and open with it, so one found brings the rest.
    private func running(_ sessions: [GlassRunningSession], names: [String]) -> [GlassRunningSession] {
        let found = Set(sessions.filter { finds(names + Self.fields(of: $0)) }.map { $0.lead ?? $0.id })
        return sessions.filter { found.contains($0.lead ?? $0.id) }
    }

    /// A group's rows the search finds, by their own words or what they are listed in, a driver and its workers kept
    /// together.
    @MainActor
    private func rows(_ rows: [GlassActiveGroup.Row], context: [String]) -> [GlassActiveGroup.Row] {
        let found = Set(rows.filter { finds(context + Self.fields(of: $0)) }.map(Self.family))
        return rows.filter { found.contains(Self.family($0)) }
    }

    /// A row's own words: a running session's, something open here's, a shell's name and line.
    @MainActor
    static func fields(of row: GlassActiveGroup.Row) -> [String] {
        switch row {
        case .running(let session): fields(of: session)
        case .open(let session): fields(of: session)
        case .shell(let shell): [shell.title, shell.detail]
        }
    }

    /// Which driver a row goes with: its own id, or its driver's.
    private static func family(_ row: GlassActiveGroup.Row) -> String {
        row.running.map { $0.lead ?? $0.id } ?? row.id
    }

    private func finds(_ fields: [String]) -> Bool {
        GlassLibrarySearch.matchesEveryWord(text, in: fields)
    }

    /// A window or session open here: its name and the line under it, its tabs' names and what its capability adds.
    /// Not a tab's state line, which Active never shows.
    @MainActor
    static func fields(of session: GlassOpenSession) -> [String] {
        [session.title] + [session.subtitle].compactMap { $0 } + (session.searchTerms?() ?? [])
            + session.tabs.flatMap { [$0.title] + ($0.searchTerms?() ?? []) }
    }

    /// A session running on a machine: its name, the line under it, and what its capability adds.
    static func fields(of session: GlassRunningSession) -> [String] {
        [session.title] + [session.subtitle].compactMap { $0 } + session.searchTerms
    }
}
