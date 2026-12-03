import ActivityKit
import Foundation
import Observation
import OSLog

struct RecoveryRun: Codable, Equatable {
    let id: UUID
    let preset: Int
    let seconds: Int
    let start: Date

    var deadline: Date { start.addingTimeInterval(TimeInterval(seconds)) }
}

@MainActor @Observable
final class RecoveryTimer {
    enum Phase: String, Codable {
        case ready, running, stopped, expired, acknowledged

        var label: String {
            switch self {
            case .ready: "Pronto"
            case .running: "In corso"
            case .stopped: "Fermato"
            case .expired, .acknowledged: "Tempo scaduto"
            }
        }
    }

    private static let defaultPresets = [30, 60, 90]
    static let durationRange = 1...5999

    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "it.boes.gym", category: "Live Activity")
    private var islandTask: Task<Void, Never>?
    private(set) var presets: [Int]
    private(set) var selectedPreset = 1
    private(set) var run: RecoveryRun?
    private(set) var phase: Phase = .ready

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        presets = Self.validPresets(defaults.array(forKey: "presets") as? [Int]) ?? Self.defaultPresets
        if let data = defaults.data(forKey: "recoveryRun"),
           let saved = try? JSONDecoder().decode(RecoveryRun.self, from: data),
           presets.indices.contains(saved.preset), Self.durationRange.contains(saved.seconds) {
            run = saved
            selectedPreset = saved.preset
            phase = saved.deadline > .now ? .running : .expired
        }
    }

    var remainingDeadline: Date? { phase == .running ? run?.deadline : nil }

    func select(_ index: Int, at now: Date = .now) {
        finishIfDue(at: now)
        if phase == .running, selectedPreset == index {
            run = nil
            phase = .stopped
        } else {
            selectedPreset = index
            run = RecoveryRun(id: UUID(), preset: index, seconds: presets[index], start: now)
            phase = .running
        }
        rememberRun()
        synchronizeActivity()
    }

    func updatePresets(_ newDurations: [Int]) {
        guard let valid = Self.validPresets(newDurations) else { return }
        presets = valid
        defaults.set(valid, forKey: "presets")
    }

    func finishIfDue(at now: Date = .now) {
        guard phase == .running, let run, now >= run.deadline else { return }
        phase = .expired
    }

    func acknowledge() {
        guard phase == .expired else { return }
        phase = .acknowledged
        run = nil
        rememberRun()
        synchronizeActivity()
    }

    func refresh() {
        finishIfDue()
        synchronizeActivity()
    }

    func waitForDeadline(_ deadline: Date?) async {
        guard let deadline else { return }
        do {
            while deadline > .now {
                try await Task.sleep(for: .seconds(deadline.timeIntervalSinceNow + 0.02))
            }
            guard !Task.isCancelled, remainingDeadline == deadline else { return }
            finishIfDue()
        } catch {
            // A preset was stopped or replaced while this task was asleep.
        }
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private static func validPresets(_ values: [Int]?) -> [Int]? {
        guard let values, values.count == 3, values.allSatisfy(durationRange.contains) else { return nil }
        return values
    }

    private func rememberRun() {
        if let run, let data = try? JSONEncoder().encode(run) {
            defaults.set(data, forKey: "recoveryRun")
        } else {
            defaults.removeObject(forKey: "recoveryRun")
        }
    }

    private func synchronizeActivity() {
        islandTask?.cancel()
        let current = run
        islandTask = Task {
            for activity in Activity<RecoveryActivityAttributes>.activities where activity.attributes.timerID != current?.id {
                guard !Task.isCancelled else { return }
                await activity.end(nil, dismissalPolicy: .immediate)
            }

            guard !Task.isCancelled, let current, phase == .running, current.deadline > .now,
                  ActivityAuthorizationInfo().areActivitiesEnabled,
                  !Activity<RecoveryActivityAttributes>.activities.contains(where: { $0.attributes.timerID == current.id })
            else { return }

            let content = ActivityContent(
                state: RecoveryActivityAttributes.ContentState(start: current.start, deadline: current.deadline),
                staleDate: current.deadline
            )
            do {
                _ = try Activity.request(attributes: RecoveryActivityAttributes(timerID: current.id), content: content)
            } catch {
                logger.error("Unable to start timer Live Activity: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
