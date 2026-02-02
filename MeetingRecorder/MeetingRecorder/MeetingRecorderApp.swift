import SwiftUI
import AVFoundation
import ScreenCaptureKit

@main
struct MeetingRecorderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Menu bar only app — no window
        Settings { EmptyView() }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var meetingDetector: MeetingDetector!
    var audioRecorder: AudioRecorderManager!
    var isRecording = false
    var recordingMenuItem: NSMenuItem!
    var autoModeMenuItem: NSMenuItem!
    var autoMode = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hide dock icon — menu bar only
        NSApp.setActivationPolicy(.accessory)

        audioRecorder = AudioRecorderManager()
        meetingDetector = MeetingDetector()

        setupMenuBar()
        startMeetingPolling()

        // Request microphone permission upfront
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            if !granted {
                print("⚠️ Microphone permission denied")
            }
        }
    }

    func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "mic.circle", accessibilityDescription: "Meeting Recorder")
        }

        let menu = NSMenu()

        recordingMenuItem = NSMenuItem(title: "Not Recording", action: nil, keyEquivalent: "")
        recordingMenuItem.isEnabled = false
        menu.addItem(recordingMenuItem)

        menu.addItem(NSMenuItem.separator())

        autoModeMenuItem = NSMenuItem(title: "Auto-Detect Meetings", action: #selector(toggleAutoMode), keyEquivalent: "a")
        autoModeMenuItem.target = self
        autoModeMenuItem.state = .on
        menu.addItem(autoModeMenuItem)

        menu.addItem(NSMenuItem.separator())

        let manualStart = NSMenuItem(title: "Start Recording", action: #selector(manualStart), keyEquivalent: "r")
        manualStart.target = self
        menu.addItem(manualStart)

        let manualStop = NSMenuItem(title: "Stop Recording", action: #selector(manualStop), keyEquivalent: "s")
        manualStop.target = self
        menu.addItem(manualStop)

        menu.addItem(NSMenuItem.separator())

        let openFolder = NSMenuItem(title: "Open Recordings Folder", action: #selector(openRecordingsFolder), keyEquivalent: "o")
        openFolder.target = self
        menu.addItem(openFolder)

        menu.addItem(NSMenuItem.separator())

        let quit = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
    }

    func startMeetingPolling() {
        Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self, self.autoMode else { return }
            let meetingActive = self.meetingDetector.isMeetingActive()

            DispatchQueue.main.async {
                if meetingActive && !self.isRecording {
                    self.startRecording(reason: self.meetingDetector.lastDetectedMeeting)
                } else if !meetingActive && self.isRecording && self.autoMode {
                    // Grace period — wait 15s before stopping to handle brief tab switches
                    DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                        if !self.meetingDetector.isMeetingActive() && self.isRecording {
                            self.stopRecording()
                        }
                    }
                }
            }
        }
    }

    func startRecording(reason: String) {
        guard !isRecording else { return }
        isRecording = true
        audioRecorder.startRecording(meetingName: reason)
        updateUI(recording: true, meetingName: reason)
        print("🔴 Recording started: \(reason)")
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        audioRecorder.stopRecording()
        updateUI(recording: false, meetingName: "")
        print("⏹ Recording stopped")
    }

    func updateUI(recording: Bool, meetingName: String) {
        if recording {
            statusItem.button?.image = NSImage(systemSymbolName: "record.circle.fill", accessibilityDescription: "Recording")
            statusItem.button?.image?.isTemplate = false
            recordingMenuItem.title = "Recording: \(meetingName)"
        } else {
            statusItem.button?.image = NSImage(systemSymbolName: "mic.circle", accessibilityDescription: "Meeting Recorder")
            recordingMenuItem.title = "Not Recording"
        }
    }

    @objc func toggleAutoMode() {
        autoMode.toggle()
        autoModeMenuItem.state = autoMode ? .on : .off
    }

    @objc func manualStart() {
        startRecording(reason: "Manual Recording")
    }

    @objc func manualStop() {
        stopRecording()
    }

    @objc func openRecordingsFolder() {
        let folder = AudioRecorderManager.recordingsDirectory
        NSWorkspace.shared.open(folder)
    }

    @objc func quitApp() {
        if isRecording { stopRecording() }
        NSApp.terminate(nil)
    }
}
