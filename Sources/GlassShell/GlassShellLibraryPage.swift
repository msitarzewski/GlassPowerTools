//
//  GlassShellLibraryPage.swift
//  Glass Power Tools — GlassShell
//
//  What a page shows under what it opens (D93): the library, except on an iPhone Duo's second page beside the first,
//  which shows what is opened from the first page's library, and says so while nothing is open on it (the owner,
//  2026-12-03, of two libraries side by side: "The landscape dual pane view is a mess. It shows two sidebars,
//  essentially"). Each capability's bootstrap stays around it on both pages, so what is opened shows over it as it
//  does over a library.
//

import SwiftUI
import GlassLayers
import GlassConnectionUI

public struct GlassShellLibraryPage: View {
    private let model: GlassShellModel
    @Environment(\.glassPageHoldsLibrary) private var holdsLibrary

    public init(model: GlassShellModel) { self.model = model }

    public var body: some View {
        if holdsLibrary {
            GlassShellLibraryView(model: model)
        } else {
            GlassOpenedPagePlaceholder()
        }
    }
}

/// The second page with nothing open on it.
struct GlassOpenedPagePlaceholder: View {
    var body: some View {
        // Painted as the library's window is, so the two pages read as one window.
        GlassLayeredWindow(paintsTheme: GlassWindowGlass.paintsTheme(GlassShellLibraryView.navigationOpacity)) {
            ContentUnavailableView("Nothing Is Open Here",
                                   systemImage: "rectangle.righthalf.inset.filled",
                                   description: Text("What you open from your library shows on this page."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                #if os(iOS)
                // The library's list's own ground beside it: black in dark mode, where the window's is grey.
                .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
                #endif
        }
        .accessibilityIdentifier("glass-opened-page-empty")
    }
}
