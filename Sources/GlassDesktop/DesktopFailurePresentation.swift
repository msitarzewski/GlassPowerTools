import Foundation
import VNCKit

struct DesktopFailurePresentation: Equatable {
    let title: String
    let message: String
    let details: String
    /// The machine shares its screen instead: the way forward is Use Screen Sharing, not reconnecting.
    var offersScreenSharing = false

    init(hadDesktop: Bool, details: String) {
        title = hadDesktop ? "Connection Lost" : "Unable to Connect"
        message = hadDesktop
            ? "The remote desktop connection was interrupted. You can reconnect or close this window."
            : "The remote desktop could not be opened. Check the connection and try again."
        self.details = String(details.prefix(4096))
    }

    private init(title: String, message: String, details: String, offersScreenSharing: Bool = false) {
        self.title = title
        self.message = message
        self.details = String(details.prefix(4096))
        self.offersScreenSharing = offersScreenSharing
    }

    /// The machine is on a tailnet and Tailscale is off on this device (2026-11-10): what to do is turn it on.
    static func needsTailscale(_ message: String) -> DesktopFailurePresentation {
        DesktopFailurePresentation(title: "Tailscale Is Off", message: message, details: message)
    }

    /// A desktop saved as Remote Desktop whose machine refused it and answers Screen Sharing instead
    /// (2026-12-06: a Mac said only "Check the connection"). What it is, and what to do.
    static func screenSharingInstead(_ answer: RFBServerProbe.Answer, name: String, details: String) -> DesktopFailurePresentation {
        switch answer {
        case .mac:
            DesktopFailurePresentation(
                title: "This Mac Uses Screen Sharing",
                message: "\(name) is a Mac, and a Mac shares its screen with Screen Sharing, not Remote Desktop. Switch this desktop to Screen Sharing and sign in with your Mac account.",
                details: details, offersScreenSharing: true)
        case .vnc:
            DesktopFailurePresentation(
                title: "Remote Desktop Isn't On",
                message: "\(name) didn't answer Remote Desktop, but it does share its screen over VNC. Switch this desktop to Screen Sharing (VNC) to connect.",
                details: details, offersScreenSharing: true)
        }
    }
}
