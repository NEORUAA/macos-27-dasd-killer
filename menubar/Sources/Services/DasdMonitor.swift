import Foundation

@MainActor
final class DasdMonitor: ObservableObject {
    @Published private(set) var status: WatchdogStatus = .empty

    private let stateURL = URL(fileURLWithPath: "/var/tmp/dasd-watchdog.state")
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    deinit {
        timer?.invalidate()
    }

    var menuTitle: String {
        guard let currentMemoryMB = status.currentMemoryMB else {
            return "dasd"
        }
        if status.processCount == 0 {
            return "dasd off"
        }
        if let thresholdMB = status.thresholdMB, currentMemoryMB >= thresholdMB {
            return "dasd \(ByteFormatter.compactMemoryText(megabytes: currentMemoryMB))"
        }
        return ByteFormatter.compactMemoryText(megabytes: currentMemoryMB)
    }

    var systemImageName: String {
        guard let currentMemoryMB = status.currentMemoryMB,
              let thresholdMB = status.thresholdMB,
              status.processCount > 0 else {
            return "memorychip"
        }

        return currentMemoryMB >= thresholdMB ? "exclamationmark.triangle" : "memorychip"
    }

    func refresh() {
        Task.detached(priority: .utility) { [stateURL] in
            let state = StateFileReader.read(url: stateURL)

            let status = WatchdogStatus(
                currentMemoryMB: state.int("current_memory_mb") ?? state.int("current_rss_mb"),
                processCount: state.int("process_count") ?? 0,
                thresholdMB: state.int("threshold_mb") ?? 1024,
                metric: state.values["metric"],
                lastCheck: state.date("last_check_epoch"),
                lastKill: state.date("last_kill_epoch"),
                lastKillMemoryMB: state.int("last_kill_memory_mb") ?? state.int("last_kill_rss_mb"),
                lastKillPID: state.int("last_kill_pid"),
                stateFileExists: state.exists
            )

            await MainActor.run {
                self.status = status
            }
        }
    }
}
