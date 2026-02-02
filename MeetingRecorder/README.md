# Meeting Audio Recorder

A macOS menu bar app that automatically detects and records audio from meetings (Google Meet, Microsoft Teams, Zoom, Slack Huddle, Webex).

## Features

- **Auto-detection** — Monitors browser tabs and native apps for active meetings
- **Dual audio capture** — Records both system audio (ScreenCaptureKit) and microphone (AVAudioEngine)
- **Menu bar app** — Runs quietly in the menu bar, no dock icon
- **Manual override** — Start/stop recording manually anytime
- **15-second grace period** — Won't stop recording if you briefly switch tabs

## Supported Meeting Platforms

| Platform | Native App | Browser |
|----------|-----------|---------|
| Google Meet | — | Chrome, Edge, Arc, Brave, Safari |
| Microsoft Teams | ✅ | ✅ |
| Zoom | ✅ | ✅ |
| Slack Huddle | ✅ | ✅ |
| Webex | ✅ | ✅ |

## Requirements

- macOS 13.0 (Ventura) or later
- Xcode 15+ or Swift 5.9+

## Build & Run

### Option 1: Swift Package Manager (command line)

```bash
cd MeetingRecorder
swift build -c release
# Run the app
.build/release/MeetingRecorder
```

### Option 2: Xcode

1. Open `Package.swift` in Xcode (`xed .` from the MeetingRecorder directory)
2. Select the `MeetingRecorder` scheme
3. Press **Cmd+R** to build and run

## Permissions Required

On first launch, macOS will prompt for these permissions (System Settings > Privacy & Security):

1. **Microphone** — To record your voice
2. **Screen Recording** — To capture system audio via ScreenCaptureKit
3. **Automation/Accessibility** — To read browser tab URLs for meeting detection

## How It Works

1. Every 5 seconds, the app checks:
   - Running processes for meeting apps (Zoom, Teams, Slack, Webex)
   - Browser tabs (Chrome, Edge, Arc, Brave, Safari) for meeting URLs
2. When a meeting is detected, recording starts automatically
3. Two files are saved per recording:
   - `{MeetingName}_{timestamp}_mic.m4a` — Your microphone audio
   - `{MeetingName}_{timestamp}_system.m4a` — System/meeting audio
4. Files are saved to `~/Documents/MeetingRecordings/`

## Menu Bar Controls

- **Auto-Detect Meetings** (⌘A) — Toggle automatic detection on/off
- **Start Recording** (⌘R) — Manual recording start
- **Stop Recording** (⌘S) — Manual recording stop
- **Open Recordings Folder** (⌘O) — Open the output directory
- **Quit** (⌘Q) — Stop recording and exit
