import AppKit
import SwiftUI

struct MenuContentView: View {
    @ObservedObject var monitor: DasdMonitor

    var body: some View {
        Text("当前: \(monitor.status.currentUsageText)")
        Text("阈值: \(monitor.status.thresholdText)")
        Text("上次: \(monitor.status.lastKillText)")
        Text("检查: \(monitor.status.lastCheckText)")

        Divider()

        Button("刷新") {
            monitor.refresh()
        }
        .keyboardShortcut("r")

        Button("退出") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
