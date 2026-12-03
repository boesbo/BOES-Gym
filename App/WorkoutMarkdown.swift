import Foundation
import Markdown

struct ExerciseInterval: Equatable {
    let lower: Int
    let upper: Int

    var text: String { lower == upper ? String(lower) : "\(lower)–\(upper)" }

    static func parse(_ input: String, minimum: Int = 1) -> Self? {
        guard let match = input.wholeMatch(of: #/\s*([0-9]+)(?:\s*[-–—]\s*([0-9]+))?\s*/#),
              let lower = Int(match.1), lower >= minimum else { return nil }
        if let end = match.2 {
            guard let upper = Int(end), upper >= lower else { return nil }
            return Self(lower: lower, upper: upper)
        }
        return Self(lower: lower, upper: lower)
    }

    func shifted(by amount: Int, minimum: Int) -> Self? {
        let (first, firstOverflow) = lower.addingReportingOverflow(amount)
        let (last, lastOverflow) = upper.addingReportingOverflow(amount)
        guard !firstOverflow, !lastOverflow, first >= minimum else { return nil }
        return Self(lower: first, upper: last)
    }
}

struct ExerciseRepetitions: Equatable {
    let interval: ExerciseInterval
    let perSide: Bool

    var text: String { interval.text + (perSide ? " per lato" : "") }

    static func parse(_ input: String) -> Self? {
        guard let match = input.wholeMatch(of: #/\s*([0-9]+(?:\s*[-–—]\s*[0-9]+)?)(\s+per\s+lato)?\s*/#),
              let interval = ExerciseInterval.parse(String(match.1)) else { return nil }
        return Self(interval: interval, perSide: match.2 != nil)
    }
}

struct ExerciseValues: Equatable {
    var sets: Int
    var reps: ExerciseRepetitions
    var weight: Decimal?
    var recovery: Int?

    static func count(_ input: String, minimum: Int = 1) -> Int? {
        let value = input.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }),
              let count = Int(value), count >= minimum else { return nil }
        return count
    }

    static func parseWeight(_ input: String) -> Decimal? {
        let value = input.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard value.wholeMatch(of: /(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)/) != nil,
              let weight = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")), !weight.isNaN
        else { return nil }
        return weight
    }

    static func displayWeight(_ weight: Decimal) -> String {
        NSDecimalNumber(decimal: weight).stringValue.replacingOccurrences(of: ".", with: ",")
    }
}

struct EditableExercise: Identifiable {
    let id: Int
    let name: String
    let values: ExerciseValues
    let metadataLine: Int?
    let detail: String?
    let rewrite: (ExerciseValues) -> [Int: String]

    var matchingName: String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .precomposedStringWithCanonicalMapping.lowercased()
    }
}

struct ExerciseSelection: Identifiable {
    let exercise: EditableExercise
    let matches: [EditableExercise]
    let lines: [MarkdownLine]
    var id: Int { exercise.id }

    func updatedSource(_ values: ExerciseValues, all: Bool) -> String {
        let targets = all ? [exercise] + matches : [exercise]
        var replacements: [Int: String] = [:]
        for target in targets {
            replacements.merge(target.rewrite(values)) { previous, _ in previous }
        }
        return lines.enumerated().map { index, line in
            (replacements[index] ?? line.text) + line.ending
        }.joined()
    }
}

struct MarkdownLine {
    let text: String
    let ending: String
}

struct WorkoutMarkdown {
    let document: Document
    let title: String
    let titleIsHeading: Bool
    private let lines: [MarkdownLine]
    private let exercises: [Int: EditableExercise]

    init(_ source: String) {
        document = Document(parsing: source)
        let first = document.child(at: 0)
        titleIsHeading = first is Heading
        title = Self.title(of: first)

        var index = source.startIndex
        var parsedLines: [MarkdownLine] = []
        while let boundary = source[index...].firstIndex(where: \.isNewline) {
            parsedLines.append(MarkdownLine(text: String(source[index..<boundary]), ending: String(source[boundary])))
            index = source.index(after: boundary)
        }
        parsedLines.append(MarkdownLine(text: String(source[index...]), ending: ""))
        lines = parsedLines
        var found: [Int: EditableExercise] = [:]
        Self.findExercises(in: document, lines: parsedLines, result: &found)
        exercises = found
    }

    static func title(in source: String) -> String {
        title(of: Document(parsing: source).child(at: 0))
    }

    private static func title(of first: (any Markup)?) -> String {
        let title = ((first as? Heading)?.plainText ?? (first as? Paragraph)?.plainText ?? "")
            .split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return title.isEmpty ? "Scheda senza titolo" : title
    }

    func exercise(for markup: any Markup) -> EditableExercise? {
        guard let line = markup.range?.lowerBound.line else { return nil }
        return exercises[line - 1]
    }

    func select(_ exercise: EditableExercise) -> ExerciseSelection {
        let matches = exercises.values.filter {
            $0.id != exercise.id && $0.matchingName == exercise.matchingName && $0.values == exercise.values
        }.sorted { $0.id < $1.id }
        return ExerciseSelection(exercise: exercise, matches: matches, lines: lines)
    }

    private static func findExercises(in markup: any Markup, lines: [MarkdownLine], result: inout [Int: EditableExercise]) {
        if let table = markup as? Table {
            guard let columns = WorkoutColumns(table) else { return }
            var recoveryHeader: [Int: String] = [:]
            if columns.recovery == nil, let header = table.head.range?.lowerBound.line ?? table.range?.lowerBound.line,
               lines.indices.contains(header - 1), lines.indices.contains(header) {
                recoveryHeader[header - 1] = appendTableCells(["Recupero (s)"], to: lines[header - 1].text)
                recoveryHeader[header] = appendTableCells(["---:"], to: lines[header].text)
            }
            for row in table.body.rows {
                guard let location = row.range?.lowerBound, lines.indices.contains(location.line - 1) else { continue }
                let id = location.line - 1
                result[id] = tableExercise(row, raw: lines[id].text, id: id, column: location.column,
                                           columns: columns, recoveryHeader: recoveryHeader)
            }
            return
        }
        if let item = markup as? ListItem, item.checkbox == nil,
           let paragraph = item.child(at: 0) as? Paragraph, paragraph.range?.lowerBound.line == paragraph.range?.upperBound.line,
           let line = item.range?.lowerBound.line, lines.indices.contains(line - 1) {
            result[line - 1] = listExercise(item, id: line - 1, lines: lines)
        }
        for child in markup.children {
            findExercises(in: child, lines: lines, result: &result)
        }
    }

    private struct WorkoutColumns {
        let name: Int
        let sets: Int?
        let reps: Int
        let weight: Int
        let recovery: Int?
        let count: Int

        init?(_ table: Table) {
            let headings = Array(table.head.cells).map { cell in
                cell.plainText.lowercased().replacingOccurrences(of: "×", with: " x ")
                    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }
            guard let name = headings.firstIndex(of: "esercizio"),
                  let weight = headings.firstIndex(where: { ["peso (kg)", "carico", "carico (kg)"].contains($0) })
            else { return nil }
            let separateSets = headings.firstIndex(of: "serie")
            let recovery = headings.firstIndex(where: { ["recupero (s)", "recupero", "recupero (secondi)"].contains($0) })
            let repHeading = separateSets == nil ? "serie x ripetizioni" : "ripetizioni"
            let expected = (separateSets == nil ? 3 : 4) + (recovery == nil ? 0 : 1)
            guard headings.count == expected, let reps = headings.firstIndex(of: repHeading) else { return nil }
            self.name = name
            sets = separateSets
            self.reps = reps
            self.weight = weight
            self.recovery = recovery
            count = expected
        }
    }

    private static func tableExercise(_ row: Table.Row, raw: String, id: Int, column: Int,
                                      columns: WorkoutColumns, recoveryHeader: [Int: String]) -> EditableExercise? {
        let bytes = raw.utf8
        guard let start = bytes.index(bytes.startIndex, offsetBy: max(0, column - 1), limitedBy: bytes.endIndex),
              let rowStart = String.Index(start, within: raw) else { return nil }
        let cells = tableCells(in: raw, from: rowStart)
        guard cells.count <= columns.count else { return nil }
        let cellTexts = Array(row.cells).map { $0.plainText.trimmingCharacters(in: .whitespaces) }
        func cell(_ index: Int) -> String { cellTexts.indices.contains(index) ? cellTexts[index] : "" }
        let name = cell(columns.name)
        let weightText = cell(columns.weight)
        let weightMatch = weightText.wholeMatch(of: #/((?:[0-9]+(?:[.,][0-9]+)?|[.,][0-9]+))(\s*[kK][gG])?/#)
        let weight = weightMatch.flatMap { ExerciseValues.parseWeight(String($0.1)) }
        guard !name.isEmpty, weightText.isEmpty || weight != nil else { return nil }
        let weightUnit = weightMatch?.2.map(String.init) ?? ""

        let setsText: String
        let repsText: String
        let multiplication: String
        if let index = columns.sets {
            setsText = cell(index)
            repsText = cell(columns.reps)
            multiplication = " × "
        } else {
            guard let combined = cell(columns.reps).wholeMatch(of: #/([0-9]+)(\s*[×xX]\s*)(.+)/#) else { return nil }
            setsText = String(combined.1)
            multiplication = String(combined.2)
            repsText = String(combined.3)
        }
        guard let sets = ExerciseValues.count(setsText), let reps = ExerciseRepetitions.parse(repsText) else { return nil }
        let recovery = RecoveryNotation(columns.recovery.map(cell) ?? "")
        let values = ExerciseValues(sets: sets, reps: reps, weight: weight, recovery: recovery.seconds)

        return EditableExercise(id: id, name: name, values: values, metadataLine: nil, detail: recovery.detail) { next in
            var edits: [Int: String] = [:]
            if let index = columns.sets {
                if next.sets != sets { edits[index] = String(next.sets) }
                if next.reps != reps { edits[columns.reps] = next.reps.text }
            } else if next.sets != sets || next.reps != reps {
                let series = next.sets == sets ? setsText : String(next.sets)
                let repetitions = next.reps == reps ? repsText : next.reps.text
                edits[columns.reps] = series + multiplication + repetitions
            }
            if next.weight != weight {
                edits[columns.weight] = next.weight.map { NSDecimalNumber(decimal: $0).stringValue + weightUnit } ?? ""
            }
            var replacements: [Int: String] = [:]
            if next.recovery != recovery.seconds {
                if let index = columns.recovery {
                    edits[index] = recovery.formatted(next.recovery)
                } else if let seconds = next.recovery {
                    replacements = recoveryHeader
                    edits[columns.count] = String(seconds)
                }
            }
            replacements[id] = rewriteTableRow(raw, cells: cells, edits: edits)
            return replacements
        }
    }

    private static func rewriteTableRow(_ raw: String, cells: [Range<String.Index>], edits: [Int: String]) -> String {
        var result = ""
        var start = raw.startIndex
        for index in edits.keys.sorted() where cells.indices.contains(index) {
            let range = cells[index]
            let cell = raw[range]
            let value = edits[index] ?? ""
            if let first = cell.firstIndex(where: { !$0.isWhitespace }),
               let last = cell.lastIndex(where: { !$0.isWhitespace }) {
                result += raw[start..<first]
                let existing = raw[first...last]
                result += !value.isEmpty && existing.hasPrefix("**") && existing.hasSuffix("**") ? "**\(value)**" : value
                start = raw.index(after: last)
            } else {
                result += raw[start..<range.lowerBound] + " \(value) "
                start = range.upperBound
            }
        }
        result += raw[start...]
        if let column = edits.keys.max(), column >= cells.count {
            result = appendTableCells((cells.count...column).map { edits[$0] ?? "" }, to: result)
        }
        return result
    }

    private static func appendTableCells(_ values: [String], to row: String) -> String {
        let end = row.lastIndex(where: { !$0.isWhitespace }).map { row.index(after: $0) } ?? row.endIndex
        let prefix = row[..<end]
        let lastCell = tableCells(in: row, from: row.startIndex).last
        let hasClosingPipe = prefix.last == "|" && lastCell?.upperBound != row.endIndex
        let added = values.map { " \($0) " }.joined(separator: "|")
        return prefix + (hasClosingPipe ? added + "|" : " |" + added.dropLast()) + row[end...]
    }

    private static func tableCells(in raw: String, from rowStart: String.Index) -> [Range<String.Index>] {
        var boundaries: [String.Index] = []
        var escaped = false
        for index in raw[rowStart...].indices {
            let character = raw[index]
            if character == "|", !escaped { boundaries.append(index) }
            escaped = character == "\\" && !escaped
        }
        var ranges: [Range<String.Index>] = []
        var start = rowStart
        for pipe in boundaries {
            let contents = start..<pipe
            if start != rowStart || !raw[contents].allSatisfy(\.isWhitespace) { ranges.append(contents) }
            start = raw.index(after: pipe)
        }
        if boundaries.isEmpty || !raw[start...].allSatisfy(\.isWhitespace) {
            ranges.append(start..<raw.endIndex)
        }
        return ranges
    }

    private static func listExercise(_ item: ListItem, id: Int, lines: [MarkdownLine]) -> EditableExercise? {
        let raw = lines[id].text
        guard let groups = raw.wholeMatch(of: #/(?<prefix>\s*(?:[-+*]|[0-9]+[.)])\s+)(?<name>.+?)(?<beforeSets>\s*[·:–—-]\s*|\s+)(?<sets>[0-9]+)(?<between>\s*[×xX]\s*)(?<reps>[0-9]+(?:\s*[-–—]\s*[0-9]+)?)(?<side>\s+per\s+lato)?(?:(?<beforeWeight>\s*[·@–—-]\s*|\s+)(?<weight>[0-9]+(?:[.,][0-9]+)?)(?<unit>\s*[kK][gG]))?(?:(?<beforeRest>\s*[·@–—-]\s*[rR]ecupero\s+)(?<rest>\S.*?))?(?<trailing>\s*)/#)?.output,
              let sets = ExerciseValues.count(String(groups.sets)),
              let interval = ExerciseInterval.parse(String(groups.reps)) else { return nil }
        let name = (try? AttributedString(markdown: String(groups.name), options: .init(interpretedSyntax: .inlineOnly)))
            .map { String($0.characters) } ?? String(groups.name)
        let weight = groups.weight.flatMap { ExerciseValues.parseWeight(String($0)) }
        guard groups.weight == nil || weight != nil else { return nil }
        let note = groups.rest == nil ? legacyNote(in: item, lines: lines) : nil
        let useNoteReps = note?.interval.lower == interval.lower && interval.lower == interval.upper
        let reps = ExerciseRepetitions(interval: useNoteReps ? note?.interval ?? interval : interval,
                                       perSide: groups.side != nil || note?.perSide == true)
        let recovery = note?.recovery ?? RecoveryNotation(groups.rest.map(String.init) ?? "")
        let values = ExerciseValues(sets: sets, reps: reps, weight: weight, recovery: recovery.seconds)
        var details: [String] = []
        if let note, note.interval != reps.interval {
            details.append("\(note.interval.text) ripetizioni" + (note.perSide ? " per lato" : ""))
        }
        if let detail = recovery.detail { details.append(detail) }

        return EditableExercise(id: id, name: name, values: values, metadataLine: note?.line,
                                detail: details.isEmpty ? nil : details.joined(separator: " · ")) { next in
            let newSets = next.sets == sets ? String(groups.sets) : String(next.sets)
            let newReps = next.reps == reps ? String(groups.reps) : useNoteReps
                ? String(next.reps.interval.lower) : next.reps.interval.text
            let weightText = next.weight == weight ? groups.weight.map(String.init)
                : next.weight.map { NSDecimalNumber(decimal: $0).stringValue }
            let suffix = weightText.map { String(groups.beforeWeight ?? " · ") + $0 + String(groups.unit ?? " kg") } ?? ""
            var row = "\(groups.prefix)\(groups.name)\(groups.beforeSets)\(newSets)\(groups.between)\(newReps)\(groups.side ?? "")\(suffix)"
            if let note {
                row += groups.trailing
                return [id: row, note.line: note.rewrite(reps: useNoteReps ? next.reps.interval : note.interval,
                                                         recovery: next.recovery)]
            }
            if next.recovery == recovery.seconds, let original = groups.rest, let lead = groups.beforeRest {
                row += lead + original
            } else {
                let rest = recovery.formatted(next.recovery, defaultUnit: " s")
                if !rest.isEmpty { row += String(groups.beforeRest ?? " · recupero ") + rest }
            }
            return [id: row + groups.trailing]
        }
    }

    private struct RecoveryNotation {
        let seconds: Int?
        let unit: String
        let context: String

        var detail: String? { context.isEmpty ? nil : "Recupero \(context)" }

        init(_ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if let match = trimmed.wholeMatch(of: #/([0-9]+(?:\s*[-–—]\s*[0-9]+)?)(\s*(?:secondi|sec\.?|s|″|”|"))?(\s+.+)?/#),
               let duration = ExerciseInterval.parse(String(match.1), minimum: 0) {
                seconds = duration.lower
                unit = match.2.map(String.init) ?? ""
                context = match.3?.trimmingCharacters(in: .whitespaces) ?? ""
            } else {
                seconds = nil
                unit = ""
                context = trimmed
            }
        }

        func formatted(_ seconds: Int?, defaultUnit: String = "") -> String {
            let duration = seconds.map { String($0) + (unit.isEmpty ? defaultUnit : unit) } ?? ""
            return [duration, context].filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    private struct LegacyExerciseNote {
        let line: Int
        let raw: String
        let interval: ExerciseInterval
        let perSide: Bool
        let recovery: RecoveryNotation
        let prefix: String
        let repetitions: String
        let recoveryLead: String?
        let recoveryText: String?

        init?(raw: String, line: Int) {
            guard let parts = raw.wholeMatch(of: #/(?<prefix>\s*(?:[-+*]|[0-9]+[.)])\s+)(?<reps>[0-9]+(?:\s*[-–—]\s*[0-9]+)?)(?<label>\s+ripetizioni)(?<side>\s+per\s+lato)?(?:(?<lead>\s*[·-]\s*[rR]ecupero\s+)(?<rest>.+))?\s*/#)?.output,
                  let interval = ExerciseInterval.parse(String(parts.reps)) else { return nil }
            self.line = line
            self.raw = raw
            self.interval = interval
            perSide = parts.side != nil
            recoveryText = parts.rest.map(String.init)
            recovery = RecoveryNotation(recoveryText ?? "")
            prefix = String(parts.prefix)
            repetitions = String(parts.label) + String(parts.side ?? "")
            recoveryLead = parts.lead.map(String.init)
        }

        func rewrite(reps: ExerciseInterval, recovery next: Int?) -> String {
            if reps == interval && next == recovery.seconds { return raw }
            let text = next == recovery.seconds ? recoveryText ?? "" : recovery.formatted(next, defaultUnit: " s")
            let rest = text.isEmpty ? "" : (recoveryLead ?? " · recupero ") + text
            return prefix + reps.text + repetitions + rest
        }
    }

    private static func legacyNote(in item: ListItem, lines: [MarkdownLine]) -> LegacyExerciseNote? {
        for child in item.children.dropFirst() where child is UnorderedList || child is OrderedList {
            for entry in child.children {
                guard let note = entry as? ListItem, note.checkbox == nil, note.childCount == 1,
                      let paragraph = note.child(at: 0) as? Paragraph,
                      let location = paragraph.range?.lowerBound, location.line == paragraph.range?.upperBound.line,
                      lines.indices.contains(location.line - 1) else { continue }
                if let metadata = LegacyExerciseNote(raw: lines[location.line - 1].text, line: location.line - 1) {
                    return metadata
                }
            }
        }
        return nil
    }
}
