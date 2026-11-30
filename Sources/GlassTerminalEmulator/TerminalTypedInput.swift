//
//  TerminalTypedInput.swift
//  Glass Power Tools — GlassTerminalEmulator
//
//  Agent tabs (phase 2): a person typing in a tab an agent drives takes it over, and the agent's sends wait until it
//  is handed back. Choosing the tab, clicking or scrolling in it is no typing, yet each sends the program bytes: the
//  focus reports it asked for (DECSET 1004) and mouse reports (X10, SGR 1006, urxvt 1015). The VM run of 2026-11-28
//  caught OpenCode's focus-in taking its tab over the moment it was chosen.
//

import Foundation

public enum TerminalTypedInput {
    /// Whether `bytes` hold anything but focus and mouse reports: a key, a paste, a line the app typed for someone.
    public static func isTyped<Bytes: Collection>(_ bytes: Bytes) -> Bool where Bytes.Element == UInt8 {
        let bytes = Array(bytes)
        var index = 0
        while index < bytes.count {
            guard let end = reportEnd(in: bytes, at: index) else { return true }
            index = end
        }
        return false
    }

    /// Past the focus or mouse report that starts at `start`; nil when none does.
    static func reportEnd(in bytes: [UInt8], at start: Int) -> Int? {
        let body: Int
        if bytes[start] == 0x1B, start + 1 < bytes.count, bytes[start + 1] == 0x5B {
            body = start + 2
        } else if bytes[start] == 0x9B {
            body = start + 1
        } else {
            return nil
        }
        guard body < bytes.count else { return nil }
        switch bytes[body] {
        case 0x49, 0x4F:
            // CSI I, CSI O: focus in, focus out.
            return body + 1
        case 0x4D:
            // X10: CSI M and three bytes.
            return body + 4 <= bytes.count ? body + 4 : nil
        case 0x3C:
            // SGR: CSI < button ; column ; row, then M (press) or m (release).
            return numbers(in: bytes, from: body + 1, ending: [0x4D, 0x6D])
        default:
            // urxvt: CSI button ; column ; row M.
            return numbers(in: bytes, from: body, ending: [0x4D])
        }
    }

    /// Past three `;`-separated numbers from `start` and one of `ending`; nil when that isn't what is there.
    private static func numbers(in bytes: [UInt8], from start: Int, ending: Set<UInt8>) -> Int? {
        var fields = 1
        var digits = 0
        var index = start
        while index < bytes.count {
            let byte = bytes[index]
            if (0x30...0x39).contains(byte) {
                digits += 1
            } else if byte == 0x3B {
                guard digits > 0 else { return nil }
                fields += 1
                digits = 0
            } else {
                return ending.contains(byte) && fields == 3 && digits > 0 ? index + 1 : nil
            }
            index += 1
        }
        return nil
    }
}
