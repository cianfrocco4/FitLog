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
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let appDir = root.appending(path: "FitLog")
        let fixtureURL = testsDir.appending(path: "Fixtures/datamanager-coupling-baseline.json")
        guard FileManager.default.fileExists(atPath: appDir.path),
              FileManager.default.fileExists(atPath: fixtureURL.path) else {
            // Sources and fixtures are present on the CI simulator checkout via #filePath.
            // Skip only if that checkout is missing, which can happen on Xcode Cloud.
            return
        }

        let baseline = try JSONDecoder().decode(CouplingBaseline.self, from: Data(contentsOf: fixtureURL))
        let measured = try CouplingScanner.scan(appDir: appDir)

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
