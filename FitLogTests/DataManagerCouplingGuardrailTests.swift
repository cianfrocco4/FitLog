//
//  DataManagerCouplingGuardrailTests.swift
//  FitLogTests
//
//  Ratchet: DataManager coupling in FitLog/ must not exceed the checked-in baseline.
//  If a later PR lowers a count on purpose, lower the fixture in the same PR.
//

import Foundation
import Testing
@testable import FitLog

struct CouplingBaseline: Codable, Equatable {
    var environmentDataManagerFiles: Int
    var filesMentioningDataManager: Int
    var dataManagerOccurrencesOutside: Int
    var leakedStoreRefsOutside: Int
    var filesUsingEnvironmentModelContext: [String]
}

@Suite
struct DataManagerCouplingGuardrailTests {
    @Test func coupling_doesNotExceedBaseline() throws {
        let checkout = try CouplingGuardrailCheckout.requireAvailable()
        let baseline = try JSONDecoder().decode(CouplingBaseline.self, from: Data(contentsOf: checkout.fixtureURL))
        let measured = try CouplingScanner.scan(appDir: checkout.appDir)

        #expect(measured.environmentDataManagerFiles <= baseline.environmentDataManagerFiles)
        #expect(measured.filesMentioningDataManager <= baseline.filesMentioningDataManager)
        #expect(measured.dataManagerOccurrencesOutside <= baseline.dataManagerOccurrencesOutside)
        #expect(measured.leakedStoreRefsOutside <= baseline.leakedStoreRefsOutside)
        #expect(
            Set(measured.filesUsingEnvironmentModelContext)
                .isSubset(of: Set(baseline.filesUsingEnvironmentModelContext))
        )
    }
}

enum CouplingGuardrailCheckout {
    static let missingSourceTreeSkipMessage =
        "Source tree not present in Xcode Cloud test-without-building sandbox"

    struct Paths {
        let appDir: URL
        let fixtureURL: URL
    }

    /// `#filePath` is a host checkout path. Xcode Cloud `test-without-building`
    /// runs on a different machine, so those paths are not readable there.
    static func requireAvailable(
        filePath: String = #filePath,
        fileManager: FileManager = .default,
        bundle: Bundle = Bundle(for: CouplingGuardrailBundleToken.self)
    ) throws -> Paths {
        let testsDir = URL(fileURLWithPath: filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let appDir = root.appending(path: "FitLog")
        let fixtureURL = testsDir.appending(path: "Fixtures/datamanager-coupling-baseline.json")

        if fileManager.fileExists(atPath: root.path),
           fileManager.fileExists(atPath: appDir.path),
           fileManager.fileExists(atPath: fixtureURL.path) {
            return Paths(appDir: appDir, fixtureURL: fixtureURL)
        }

        if let bundledFixture = bundle.url(forResource: "datamanager-coupling-baseline", withExtension: "json"),
           fileManager.fileExists(atPath: bundledFixture.path),
           fileManager.fileExists(atPath: appDir.path) {
            return Paths(appDir: appDir, fixtureURL: bundledFixture)
        }

        // These suites use Swift Testing. A thrown XCTSkip is recorded as a
        // failure, so cancel the test with the same sandbox message instead.
        try Test.cancel(Comment(rawValue: missingSourceTreeSkipMessage))
    }
}

private final class CouplingGuardrailBundleToken: NSObject {}

enum CouplingScanner {
    static func scan(appDir: URL) throws -> CouplingBaseline {
        let environmentPattern = try NSRegularExpression(pattern: #"@Environment\(DataManager\.self\)"#)
        let mentionPattern = try NSRegularExpression(pattern: #"\bDataManager\b"#)
        let storePattern = try NSRegularExpression(
            pattern: #"\.(workoutStore|sessionStore|exerciseStore|programStore|dynamicProgramStore|splitPresetStore|prStore|coachChatStore|readinessStore)\b"#
        )
        let modelContextPattern = try NSRegularExpression(pattern: #"@Environment\(\\.modelContext\)"#)

        var environmentFiles = 0
        var mentioningFiles = 0
        var occurrences = 0
        var leaked = 0
        var modelContextFiles: [String] = []

        let enumerator = FileManager.default.enumerator(
            at: appDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )

        while let item = enumerator?.nextObject() as? URL {
            guard item.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: item, encoding: .utf8)
            let range = NSRange(text.startIndex..<text.endIndex, in: text)

            if environmentPattern.firstMatch(in: text, range: range) != nil {
                environmentFiles += 1
            }
            if modelContextPattern.firstMatch(in: text, range: range) != nil {
                modelContextFiles.append(item.lastPathComponent)
            }

            if item.lastPathComponent == "DataManager.swift" {
                continue
            }

            let mentionCount = mentionPattern.numberOfMatches(in: text, range: range)
            if mentionCount > 0 {
                mentioningFiles += 1
                occurrences += mentionCount
            }
            leaked += storePattern.numberOfMatches(in: text, range: range)
        }

        return CouplingBaseline(
            environmentDataManagerFiles: environmentFiles,
            filesMentioningDataManager: mentioningFiles,
            dataManagerOccurrencesOutside: occurrences,
            leakedStoreRefsOutside: leaked,
            filesUsingEnvironmentModelContext: modelContextFiles.sorted()
        )
    }
}
