//
//  TestScratch.swift
//  Glass Power Tools — tests
//
//  A test's own temporary folder, gone when the test ends; earlier runs' leftovers swept.
//
//  Until 2026-12-13 a dozen suites made folders in the temporary directory and never removed them:
//  one run of the package suite left about 80, and the developer's temporary folder held 200 from
//  one day's runs. The same copy of this file lives in each test target that makes folders, as
//  TestDefaults.swift does for defaults suites.
//

import Foundation

/// Swift Testing makes a new suite value for each test and drops it when the test ends, passed or
/// failed. A suite keeps one of these in a stored property, and the folder goes with the value.
///
/// **Earlier runs too.** A model can still be writing after its test has ended (the host catalog
/// makes its folder again to take its lock), and a run that is stopped drops nothing. So the first
/// one made in a process also deletes earlier runs' folders, at least ten minutes old so that a run
/// in progress is never touched. At most one run's worth can remain.
nonisolated final class TestScratch: Sendable {
    static let prefix = "glass-test-"
    let root: URL

    init(_ label: String) {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Self.prefix)\(label)-\(UUID().uuidString)", isDirectory: true)
        _ = Self.sweptEarlierRuns
    }

    /// A new, empty folder of this test's own. Each call makes another.
    func folder() throws -> URL {
        let url = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private static let sweptEarlierRuns: Void = {
        let files = FileManager.default
        let directory = files.temporaryDirectory
        let cutoff = Date().addingTimeInterval(-600)
        let names = (try? files.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasPrefix(TestScratch.prefix)
            && name.range(of: "-[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$",
                          options: .regularExpression) != nil {
            let url = directory.appendingPathComponent(name, isDirectory: true)
            guard let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  modified < cutoff else { continue }
            try? files.removeItem(at: url)
        }
    }()
}
