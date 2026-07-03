import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

@main
struct DasdWatchdogMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var monitor = DasdMonitor()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(monitor: monitor)
                .onAppear {
                    monitor.refresh()
                }
        } label: {
            Label(monitor.menuTitle, systemImage: monitor.systemImageName)
        }
        .menuBarExtraStyle(.menu)
    }
}
