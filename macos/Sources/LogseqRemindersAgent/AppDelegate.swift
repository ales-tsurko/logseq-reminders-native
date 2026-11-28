import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var agent: Agent?
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AgentPaths.ensure()
        let logger = AgentLogger()
        logger.log("Launching Logseq Reminders agent")

        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .automaticTerminationDisabled, .suddenTerminationDisabled],
            reason: "Deliver Logseq reminders"
        )

        agent = Agent(logger: logger)
        agent?.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        agent?.stop()
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
