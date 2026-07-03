import Foundation

struct WatchdogStatus: Equatable, Sendable {
    var currentMemoryMB: Int?
    var processCount: Int
    var thresholdMB: Int?
    var metric: String?
    var lastCheck: Date?
    var lastKill: Date?
    var lastKillMemoryMB: Int?
    var lastKillPID: Int?
    var stateFileExists: Bool

    static let empty = WatchdogStatus(
        currentMemoryMB: nil,
        processCount: 0,
        thresholdMB: nil,
        metric: nil,
        lastCheck: nil,
        lastKill: nil,
        lastKillMemoryMB: nil,
        lastKillPID: nil,
        stateFileExists: false
    )

    var currentUsageText: String {
        guard let currentMemoryMB else {
            return "未知"
        }
        if processCount == 0 {
            return "未运行"
        }
        return ByteFormatter.memoryText(megabytes: currentMemoryMB)
    }

    var thresholdText: String {
        guard let thresholdMB else {
            return "未知"
        }
        return ByteFormatter.memoryText(megabytes: thresholdMB)
    }

    var lastKillText: String {
        guard let lastKill else {
            return "无"
        }

        let time = TimeFormatter.time.string(from: lastKill)
        if let lastKillMemoryMB {
            return "\(time) \(ByteFormatter.memoryText(megabytes: lastKillMemoryMB))"
        }
        return time
    }

    var lastCheckText: String {
        guard let lastCheck else {
            return stateFileExists ? "未知" : "无状态"
        }
        return TimeFormatter.time.string(from: lastCheck)
    }
}
