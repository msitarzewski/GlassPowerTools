//
//  GlassAttentionFilter.swift
//  Glass Power Tools — GlassShell
//
//  Show All Windows narrowed to what wants the person (the owner, 2026-12-22: "Seems more like a filter, right? Make
//  the same filter available everywhere this view is available"): one filter and one control for the Mac's overlay,
//  the pane on iPhone and iPad, and Vision Pro's window and Around You. The cards, their groups and their order stay
//  as they are; it only leaves out the ones that don't match.
//
//  It reads the state each card's bar already shows (`GlassAttention`), so a card is in a filter for the reason its bar
//  gives, and leaves it when the bar does.
//

import SwiftUI

public enum GlassAttentionFilter: Int, CaseIterable, Sendable {
    case all
    /// Something stopped until the person looks: an agent waiting on them, one that ended with an error, a bell. An
    /// error and a bell belong here too, or the filter would hide a failed agent from someone checking on them.
    case needsYou
    /// An agent finished out of sight: to be looked over, not urgent.
    case finished

    public var title: String {
        switch self {
        case .all: "All"
        case .needsYou: "Needs You"
        case .finished: "Finished"
        }
    }

    public func includes(_ attention: GlassAttention?) -> Bool {
        switch self {
        case .all: true
        case .needsYou: attention == .needsYou || attention == .error || attention == .bell
        case .finished: attention == .done
        }
    }

    /// The control's words: the filter and how many it would show, no number for none.
    public func label(count: Int) -> String {
        count > 0 ? "\(title) \(count)" : title
    }

    /// The next one, round to the first: the Mac's Tab key, and Shift-Tab `backward`.
    public func next(backward: Bool = false) -> GlassAttentionFilter {
        let all = Self.allCases
        return all[(rawValue + (backward ? all.count - 1 : 1)) % all.count]
    }

    /// What to say when the filter leaves nothing; nil for All, where each view has its own words.
    public var emptyTitle: String? {
        switch self {
        case .all: nil
        case .needsYou: "Nothing Needs You"
        case .finished: "Nothing Finished"
        }
    }

    public var emptyDescription: String {
        switch self {
        case .all: ""
        case .needsYou: "No terminal is waiting for you. Choose All to see everything open."
        case .finished: "No agent has finished since you last looked. Choose All to see everything open."
        }
    }

    public var emptySymbolName: String {
        switch self {
        case .all: "rectangle.3.group"
        case .needsYou, .finished: "checkmark.circle"
        }
    }

    /// What a view shows: each group with the items that match, and no group left with none.
    @MainActor
    static func machines(_ machines: [GlassActiveMachine], by filter: GlassAttentionFilter) -> [GlassActiveMachine] {
        guard filter != .all else { return machines }
        return machines.compactMap { machine in
            let sessions = machine.sessions.filter { filter.includes($0.wants) }
            return sessions.isEmpty ? nil : GlassActiveMachine(id: machine.id, name: machine.name, sessions: sessions)
        }
    }
}

/// All, Needs You, Finished, each with its count: the same control wherever Show All Windows is.
public struct GlassAttentionFilterPicker: View {
    @Binding private var filter: GlassAttentionFilter
    private let attentions: [GlassAttention?]

    /// `attentions` is what each card that could be shown wants, before this filter.
    public init(filter: Binding<GlassAttentionFilter>, attentions: [GlassAttention?]) {
        _filter = filter
        self.attentions = attentions
    }

    public var body: some View {
        Picker("Show", selection: $filter) {
            ForEach(GlassAttentionFilter.allCases, id: \.self) { choice in
                Text(choice.label(count: attentions.count { choice.includes($0) })).tag(choice)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        #if os(macOS)
        .fixedSize()
        #else
        .frame(maxWidth: 440)
        #endif
        .accessibilityIdentifier("all-windows-filter")
    }
}
