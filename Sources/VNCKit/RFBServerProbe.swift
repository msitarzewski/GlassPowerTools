import Foundation

/// Whether a machine shares its screen, and whether it is a Mac doing so: what answers on its Screen
/// Sharing port.
///
/// An RFB server speaks first: twelve bytes naming its protocol version (RFC 6143 §7.1.1). Apple's
/// Screen Sharing announces its own revision, `RFB 003.889` (`RFBProtocolVersion.apple`). The probe
/// reads that greeting and closes: it sends nothing, so no sign-in starts and the machine shows no
/// request. Asked when a desktop saved as Remote Desktop could not reach its machine, and while a new
/// desktop's address is typed (2026-12-06: a Mac saved as Remote Desktop said only "Check the
/// connection").
public enum RFBServerProbe {
    public enum Answer: Equatable, Sendable {
        /// Apple's Screen Sharing: a Mac.
        case mac
        /// Another VNC server.
        case vnc
    }

    /// The port Screen Sharing and VNC listen on (RFC 6143 §4, display 0).
    public static let screenSharingPort: UInt16 = 5900
    /// Long enough for a machine across the internet, short enough to stand in a failure's way.
    public static let defaultTimeout: Duration = .seconds(2)

    /// What a greeting says about its server; nil for anything that is not an RFB 3.x greeting.
    public static func answer(greeting: [UInt8]) -> Answer? {
        guard let version = try? RFBProtocolVersion.parse(greeting) else { return nil }
        return version == .apple ? .mac : .vnc
    }

    /// What answers on `host`'s port, or nil when nothing does, or something that is not RFB does,
    /// within `timeout`.
    public static func probe(host: String, port: UInt16 = screenSharingPort,
                             timeout: Duration = defaultTimeout) async -> Answer? {
        guard let channel = try? RFBNetworkChannel(host: host, port: port) else { return nil }
        let answer = await withTaskGroup(of: Answer?.self) { group in
            group.addTask {
                do {
                    try await channel.open()
                    return answer(greeting: try await channel.read(12))
                } catch { return nil }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            // Closing ends whichever is still waiting: a pending connect or read returns at once.
            await channel.close()
            group.cancelAll()
            return first
        }
        return answer
    }
}
