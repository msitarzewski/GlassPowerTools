import Foundation

/// What the library's search fields find, in one place, so the host list and Active find things the same way: what
/// was typed, without the spaces around it, anywhere in a row's words, ignoring case. An empty search finds everything.
public enum GlassLibrarySearch {
    /// The search as typed, without the spaces around it.
    public static func query(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether the search, taken whole, is in any of `fields`: the host list's rule ("web 1" finds "web 1", not "web
    /// server 1").
    public static func matches(_ text: String, in fields: [String]) -> Bool {
        let query = query(text)
        guard !query.isEmpty else { return true }
        return fields.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    /// The search's words, in the order typed.
    public static func words(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Whether each word of the search is in one of `fields`, each word by the host list's rule: "alpha codex" finds
    /// Codex at work on alpha, the machine's name in one field and the agent's in another. Active's rule, where one
    /// row brings together a session, its window, its machine and what runs in it (the owner, 2026-12-01: "50+
    /// session is a lot to pilfer").
    public static func matchesEveryWord(_ text: String, in fields: [String]) -> Bool {
        words(text).allSatisfy { matches($0, in: fields) }
    }
}
