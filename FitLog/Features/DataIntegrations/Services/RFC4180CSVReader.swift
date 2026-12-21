//
//  RFC4180CSVReader.swift
//  FitLog
//
//  Pure-Swift RFC 4180 reader. Handles UTF-8 BOM, CRLF/LF, quoted commas and
//  newlines, escaped quotes, blank trailing lines, and malformed rows.
//

import Foundation

enum RFC4180CSVReader {
    struct Record: Equatable, Sendable {
        /// 1-based line number where this record started in the source text.
        var rowNumber: Int
        var fields: [String]
    }

    struct Document: Equatable, Sendable {
        var delimiter: Character
        var records: [Record]
        var warnings: [CSVImportWarning]
    }

    /// Parses `data` as UTF-8 CSV. Returns nil only when the bytes are not UTF-8.
    static func read(_ data: Data) -> Document? {
        guard var text = String(data: data, encoding: .utf8) else { return nil }
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }
        return read(text)
    }

    static func read(_ text: String) -> Document {
        let probe = firstPhysicalLine(in: text)
        let delimiter = detectDelimiter(in: probe)
        return parse(text, delimiter: delimiter)
    }

    static func detectDelimiter(in line: String) -> Character {
        var commas = 0
        var semicolons = 0
        var inQuotes = false
        // Iterate scalars so a CRLF grapheme is not treated as ordinary text.
        let scalars = line.unicodeScalars
        var index = scalars.startIndex
        while index < scalars.endIndex {
            let scalar = scalars[index]
            if scalar == "\"" {
                let next = scalars.index(after: index)
                if inQuotes, next < scalars.endIndex, scalars[next] == "\"" {
                    index = next
                } else {
                    inQuotes.toggle()
                }
            } else if !inQuotes {
                if scalar == "," { commas += 1 }
                else if scalar == ";" { semicolons += 1 }
            }
            index = scalars.index(after: index)
        }
        return semicolons > commas ? ";" : ","
    }

    static func normalizeHeader(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    static func headerMap(_ header: [String]) -> [String: Int] {
        var map: [String: Int] = [:]
        for (index, raw) in header.enumerated() {
            let key = normalizeHeader(raw)
            if !key.isEmpty, map[key] == nil {
                map[key] = index
            }
        }
        return map
    }

    static func column(_ row: [String], _ header: [String: Int], _ names: String...) -> String {
        for name in names {
            if let index = header[name], index < row.count {
                return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return ""
    }

    static func hasAnyHeader(_ header: [String: Int], _ names: String...) -> Bool {
        names.contains { header[$0] != nil }
    }

    // MARK: - Parse

    private static func parse(_ text: String, delimiter: Character) -> Document {
        var records: [Record] = []
        var warnings: [CSVImportWarning] = []
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        var atFieldStart = true
        var rowNumber = 1
        var recordStartRow = 1
        // Swift treats CRLF as one Character, so CSV line breaks must be read as scalars.
        let scalars = text.unicodeScalars
        let delimiterScalar: Unicode.Scalar = delimiter == ";" ? ";" : ","
        var index = scalars.startIndex
        var sawContent = false

        func finishField() {
            fields.append(current)
            current = ""
            atFieldStart = true
        }

        func finishRecord() {
            finishField()
            let isBlank = fields.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if !isBlank {
                records.append(Record(rowNumber: recordStartRow, fields: fields))
            }
            fields = []
            current = ""
            atFieldStart = true
            sawContent = false
        }

        while index < scalars.endIndex {
            let scalar = scalars[index]
            if scalar == "\"" {
                sawContent = true
                let next = scalars.index(after: index)
                if inQuotes, next < scalars.endIndex, scalars[next] == "\"" {
                    current.append("\"")
                    index = next
                } else if inQuotes {
                    inQuotes = false
                    atFieldStart = false
                } else if atFieldStart {
                    inQuotes = true
                } else {
                    current.unicodeScalars.append(scalar)
                    atFieldStart = false
                    warnings.append(
                        CSVImportWarning(
                            rowNumber: rowNumber,
                            message: "Unexpected quote in an unquoted field."
                        )
                    )
                }
            } else if !inQuotes, scalar == delimiterScalar {
                sawContent = true
                finishField()
            } else if !inQuotes, scalar == "\n" || scalar == "\r" {
                if scalar == "\r" {
                    let next = scalars.index(after: index)
                    if next < scalars.endIndex, scalars[next] == "\n" {
                        index = next
                    }
                }
                if sawContent || !fields.isEmpty || !current.isEmpty {
                    finishRecord()
                }
                rowNumber += 1
                recordStartRow = rowNumber
            } else {
                sawContent = true
                current.unicodeScalars.append(scalar)
                if !inQuotes, !(atFieldStart && scalar.properties.isWhitespace) {
                    atFieldStart = false
                }
            }
            index = scalars.index(after: index)
        }

        if inQuotes {
            warnings.append(
                CSVImportWarning(
                    rowNumber: recordStartRow,
                    message: "Unclosed quoted field at end of file."
                )
            )
        }
        if sawContent || !fields.isEmpty || !current.isEmpty {
            finishRecord()
        }

        return Document(delimiter: delimiter, records: records, warnings: warnings)
    }

    private static func firstPhysicalLine(in text: String) -> String {
        var line = ""
        for scalar in text.unicodeScalars {
            if scalar == "\n" || scalar == "\r" { break }
            line.unicodeScalars.append(scalar)
        }
        return line
    }
}
