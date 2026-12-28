//
//  InSessionCoachCatalogResolver.swift
//  FitLog
//
//  Case-insensitive catalog lookup by UUID or canonical exercise name.
//

import Foundation

enum InSessionCoachCatalogResolver {
    static func resolve(
        exerciseId: UUID?,
        exerciseName: String?,
        catalog: [Exercise]
    ) -> Exercise? {
        if let exerciseId, let match = catalog.first(where: { $0.id == exerciseId }) {
            return match
        }
        guard let exerciseName else { return nil }
        let needle = canonicalName(exerciseName)
        guard !needle.isEmpty else { return nil }

        if let exact = catalog.first(where: { canonicalName($0.name) == needle }) {
            return exact
        }
        return nil
    }

    static func canonicalName(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
