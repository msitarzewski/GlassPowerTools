//
//  GlassDeviceKind.swift
//  Glass Power Tools — GlassShell
//
//  What kind of device something is open on, for the icon Active draws on its row (the owner, 2026-12-02, of Active
//  listing another device's windows as rows of their own over faded "Also in" rows: "This is weird. Can we just add an
//  'open on' icon that represents the device it's open on?"). Each device publishes its kind with its windows
//  (`GlassLayoutWindow.deviceKind`). A window published by an earlier build has only its device's name, which is what
//  the system calls the device until someone names it ("iPhone", "Apple Vision Pro"), so the kind is guessed from that.
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if os(macOS)
import IOKit.ps
#endif

public enum GlassDeviceKind: String, Sendable, CaseIterable {
    case macDesktop, macLaptop, iPad, iPhone, visionPro

    /// Its SF Symbol.
    public var symbolName: String {
        switch self {
        case .macDesktop: "desktopcomputer"
        case .macLaptop: "laptopcomputer"
        case .iPad: "ipad"
        case .iPhone: "iphone"
        case .visionPro: "vision.pro"
        }
    }

    /// The kind a record says, or else one guessed from the device's name; nil when neither says.
    public init?(record: String?, name: String) {
        if let record, let kind = Self(rawValue: record) {
            self = kind
            return
        }
        let name = name.lowercased()
        if name.contains("iphone") {
            self = .iPhone
        } else if name.contains("ipad") {
            self = .iPad
        } else if name.contains("vision") {
            self = .visionPro
        } else if name.contains("macbook") {
            self = .macLaptop
        } else if name.contains("mac") {
            // "Mac", "iMac", "Mac mini", "Mac Studio", "Mac Pro".
            self = .macDesktop
        } else {
            return nil
        }
    }

    /// This device's kind. A Mac with a battery of its own is a laptop.
    @MainActor
    public static var current: GlassDeviceKind {
        #if os(macOS)
        hasInternalBattery ? .macLaptop : .macDesktop
        #elseif os(visionOS)
        .visionPro
        #elseif canImport(UIKit)
        UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone
        #else
        .macDesktop
        #endif
    }

    #if os(macOS)
    private static let hasInternalBattery: Bool = {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return sources.contains { source in
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
                as? [String: Any] else { return false }
            return description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
        }
    }()
    #endif
}
