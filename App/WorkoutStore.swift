import Foundation
import Observation

struct WorkoutDay: Equatable {
    let year: Int
    let month: Int
    let day: Int

    private static var calendar: Calendar { Calendar(identifier: .gregorian) }

    init(_ date: Date) {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 1
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    init?(isoDate: String) {
        let parts = isoDate.split(separator: "-")
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]),
              let day = Int(parts[2]), (1...9999).contains(year),
              let date = Self.calendar.date(from: DateComponents(year: year, month: month, day: day))
        else { return nil }
        self.init(date)
        guard self.isoDate == isoDate else { return nil }
    }

    var isoDate: String { String(format: "%04d-%02d-%02d", year, month, day) }
    var date: Date { Self.calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .now }

    func usage(on today: Date) -> String {
        let calendar = Self.calendar
        let days = calendar.dateComponents([.day], from: date, to: calendar.startOfDay(for: today)).day ?? 0
        switch days {
        case ..<(-1): return "Inizia tra \(-days) giorni"
        case -1: return "Inizia domani"
        case 0: return "Da oggi"
        case 1: return "Da 1 giorno"
        case 2...6: return "Da \(days) giorni"
        case 7...13: return "1 settimana"
        default: return "\(days / 7) settimane"
        }
    }
}

struct WorkoutSheet: Identifiable, Equatable {
    let id: String
    var startDay: WorkoutDay
    var markdown: String

    var fileContents: String { "---\ndata-inizio: \(startDay.isoDate)\n---\n\n" + markdown }

    init(id: String, startDay: WorkoutDay, markdown: String) {
        self.id = id
        self.startDay = startDay
        self.markdown = markdown
    }

    init(file: URL) throws {
        let source = try String(contentsOf: file, encoding: .utf8)
        let parts = source.split(maxSplits: 4, omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let dateKey = "data-inizio: "
        guard parts.count == 5, parts[0] == "---", parts[1].hasPrefix(dateKey), parts[2] == "---", parts[3].isEmpty,
              let startDay = WorkoutDay(isoDate: String(parts[1].dropFirst(dateKey.count)))
        else { throw WorkoutError.unreadable }
        self.init(id: file.deletingPathExtension().lastPathComponent, startDay: startDay, markdown: String(parts[4]))
    }
}

enum WorkoutError: LocalizedError {
    case unreadable, changed, empty, saveFailed

    var errorDescription: String? {
        switch self {
        case .unreadable: "Impossibile leggere una o più schede salvate."
        case .changed: "La scheda è cambiata. Riapri l’esercizio per modificarlo."
        case .empty: "Scrivi il contenuto della scheda in Markdown."
        case .saveFailed: "Impossibile salvare la scheda. Riprova."
        }
    }
}

@MainActor @Observable
final class WorkoutStore {
    private let directory: URL
    private(set) var sheets: [WorkoutSheet] = []
    private(set) var loadError: String?
    private var lastFileNumber = 0

    var current: WorkoutSheet? { sheets.last }

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "BOES Gym/Schede", directoryHint: .isDirectory)) {
        self.directory = directory
        reload()
    }

    func sheet(id: WorkoutSheet.ID) -> WorkoutSheet? {
        sheets.first { $0.id == id }
    }

    func save(id: WorkoutSheet.ID?, startDay: WorkoutDay, markdown: String) throws -> WorkoutSheet {
        guard !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw WorkoutError.empty }
        let updated: WorkoutSheet
        let index: Int?
        if let id {
            guard let existing = sheets.firstIndex(where: { $0.id == id }) else { throw WorkoutError.changed }
            index = existing
            updated = WorkoutSheet(id: id, startDay: startDay, markdown: markdown)
        } else {
            index = nil
            let fileID = String(format: "%012lld", Int64(lastFileNumber + 1)) + "-" + UUID().uuidString
            updated = WorkoutSheet(id: fileID, startDay: startDay, markdown: markdown)
        }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try updated.fileContents.write(to: directory.appending(path: updated.id + ".md"), atomically: true, encoding: .utf8)
        } catch {
            throw WorkoutError.saveFailed
        }

        if let index {
            sheets[index] = updated
        } else {
            lastFileNumber += 1
            sheets.append(updated)
        }
        return updated
    }

    func updateMarkdown(of sheet: WorkoutSheet, to markdown: String) throws {
        guard self.sheet(id: sheet.id) == sheet else { throw WorkoutError.changed }
        _ = try save(id: sheet.id, startDay: sheet.startDay, markdown: markdown)
    }

    private func reload() {
        let manager = FileManager.default
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            let files = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
                .filter { $0.pathExtension == "md" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for file in files {
                if let number = Int(file.lastPathComponent.prefix(while: \.isNumber)), number < 999_999_999_999 {
                    lastFileNumber = max(lastFileNumber, number)
                }
                do {
                    sheets.append(try WorkoutSheet(file: file))
                } catch {
                    loadError = WorkoutError.unreadable.localizedDescription
                }
            }
        } catch {
            loadError = WorkoutError.unreadable.localizedDescription
        }
    }
}
