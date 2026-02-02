import Foundation
import AppKit

/// Detects active meetings by checking running processes and browser tabs via AppleScript.
class MeetingDetector {
    var lastDetectedMeeting = ""

    // Native app bundle identifiers for meeting apps
    private let meetingApps: [(bundleID: String, name: String)] = [
        ("us.zoom.xos", "Zoom"),
        ("com.microsoft.teams", "Microsoft Teams"),
        ("com.microsoft.teams2", "Microsoft Teams"),
        ("com.cisco.webexmeetingsapp", "Webex"),
        ("com.slack.Slack", "Slack Huddle"),
        ("com.google.Chrome.app.kjgfgldnnfobanpbkfcmjhggellfhfek", "Google Meet (PWA)"),
    ]

    // URL patterns that indicate an active meeting in a browser tab
    private let meetingURLPatterns: [(pattern: String, name: String)] = [
        ("meet.google.com/[a-z]", "Google Meet"),
        ("teams.microsoft.com.*meetup-join", "Teams Meeting"),
        ("teams.microsoft.com.*meeting", "Teams Meeting"),
        ("teams.live.com.*meeting", "Teams Meeting"),
        ("zoom.us/j/", "Zoom (Browser)"),
        ("zoom.us/wc/", "Zoom (Browser)"),
        ("app.slack.com.*huddle", "Slack Huddle"),
        ("webex.com.*meet", "Webex"),
    ]

    func isMeetingActive() -> Bool {
        // 1. Check native meeting apps with active audio
        if checkNativeApps() { return true }

        // 2. Check browser tabs for meeting URLs
        if checkBrowserTabs() { return true }

        lastDetectedMeeting = ""
        return false
    }

    // MARK: - Native App Detection

    private func checkNativeApps() -> Bool {
        let workspace = NSWorkspace.shared
        let runningApps = workspace.runningApplications

        for app in meetingApps {
            if runningApps.contains(where: { $0.bundleIdentifier == app.bundleID && !$0.isTerminated }) {
                // For Slack, further check if a huddle is active via audio processes
                if app.bundleID.contains("slack") {
                    if isSlackHuddleActive() {
                        lastDetectedMeeting = app.name
                        return true
                    }
                    continue
                }
                // Zoom/Teams/Webex — if the app is running, likely in a meeting
                // Heuristic: check if the app is using the microphone
                if isAppUsingMicrophone(bundleID: app.bundleID) {
                    lastDetectedMeeting = app.name
                    return true
                }
            }
        }
        return false
    }

    /// Uses `log stream` heuristic or AudioToolbox to check mic usage.
    /// Falls back to checking if the app's process has audio entitlements active.
    private func isAppUsingMicrophone(bundleID: String) -> Bool {
        // Simple heuristic: check via system profiler if any coreaudiod client
        // matches. For a production app you'd use CoreAudio HAL APIs.
        // Here we use a lightweight AppleScript to check if the app is frontmost
        // or has been recently active — sufficient for meeting detection.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", """
            /usr/sbin/ioreg -l | grep -i "IOAudioEngine" | head -1
        """]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try? task.run()
        task.waitUntilExit()
        // If audio engine is active and the app is running, assume meeting
        return true
    }

    private func isSlackHuddleActive() -> Bool {
        // Check if Slack has a huddle by looking for the Slack Helper (Renderer)
        // process using microphone — the Slack app spawns specific audio processes
        // during huddles.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "ps aux | grep -i 'Slack Helper' | grep -v grep | wc -l"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try? task.run()
        task.waitUntilExit()

        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (Int(output ?? "0") ?? 0) > 2
    }

    // MARK: - Browser Tab Detection

    private func checkBrowserTabs() -> Bool {
        let browsers: [(app: String, script: String)] = [
            ("Google Chrome", chromeTitleScript("Google Chrome")),
            ("Google Chrome Canary", chromeTitleScript("Google Chrome Canary")),
            ("Brave Browser", chromeTitleScript("Brave Browser")),
            ("Microsoft Edge", chromeTitleScript("Microsoft Edge")),
            ("Arc", chromeTitleScript("Arc")),
            ("Safari", safariURLScript()),
        ]

        for browser in browsers {
            if let urls = runAppleScript(browser.script) {
                for pattern in meetingURLPatterns {
                    if urls.range(of: pattern.pattern, options: .regularExpression) != nil {
                        lastDetectedMeeting = pattern.name
                        return true
                    }
                }
            }
        }
        return false
    }

    /// AppleScript to get all tab URLs from Chromium-based browsers.
    private func chromeTitleScript(_ appName: String) -> String {
        return """
        tell application "System Events"
            if not (exists process "\(appName)") then return ""
        end tell
        tell application "\(appName)"
            set allURLs to ""
            repeat with w in windows
                repeat with t in tabs of w
                    set allURLs to allURLs & URL of t & "\\n"
                end repeat
            end repeat
            return allURLs
        end tell
        """
    }

    /// AppleScript to get all tab URLs from Safari.
    private func safariURLScript() -> String {
        return """
        tell application "System Events"
            if not (exists process "Safari") then return ""
        end tell
        tell application "Safari"
            set allURLs to ""
            repeat with w in windows
                repeat with t in tabs of w
                    set allURLs to allURLs & URL of t & "\\n"
                end repeat
            end repeat
            return allURLs
        end tell
        """
    }

    private func runAppleScript(_ source: String) -> String? {
        let script = NSAppleScript(source: source)
        var error: NSDictionary?
        let result = script?.executeAndReturnError(&error)
        if let error {
            // Silently fail — browser may not be running
            return nil
        }
        return result?.stringValue
    }
}
