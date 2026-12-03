import ActivityKit
import Foundation

struct RecoveryActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let start: Date
        let deadline: Date

        var interval: ClosedRange<Date> { start...deadline }
    }

    let timerID: UUID
}
