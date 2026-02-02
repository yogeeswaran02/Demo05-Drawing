import Foundation
import AVFoundation
import ScreenCaptureKit

/// Records both system audio (via ScreenCaptureKit) and microphone audio (via AVAudioEngine),
/// mixing them into a single output file.
class AudioRecorderManager: NSObject {
    private var micEngine: AVAudioEngine?
    private var micFile: AVAudioFile?
    private var systemStream: SCStream?
    private var systemOutput: AVAudioFile?
    private var mixedWriter: AVAssetWriter?
    private var mixedAudioInput: AVAssetWriterInput?
    private var currentOutputURL: URL?
    private var isRecordingActive = false

    // Separate temp files for mic and system, then we save both
    private var micTempURL: URL?
    private var systemTempURL: URL?
    private var streamDelegate: SystemAudioStreamDelegate?

    static var recordingsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("MeetingRecordings")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func startRecording(meetingName: String) {
        guard !isRecordingActive else { return }
        isRecordingActive = true

        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: ", ", with: "_")
        let safeName = meetingName.replacingOccurrences(of: " ", with: "_")
        let filename = "\(safeName)_\(timestamp)"

        // Start mic recording
        startMicRecording(filename: filename)

        // Start system audio recording
        startSystemAudioRecording(filename: filename)
    }

    func stopRecording() {
        isRecordingActive = false

        // Stop microphone
        micEngine?.inputNode.removeTap(onBus: 0)
        micEngine?.stop()
        micFile = nil
        micEngine = nil

        // Stop system audio
        systemStream?.stopCapture { error in
            if let error {
                print("Error stopping system capture: \(error)")
            }
        }
        systemStream = nil
        streamDelegate?.stop()
        streamDelegate = nil

        print("✅ Recording saved to: \(Self.recordingsDirectory.path)")
    }

    // MARK: - Microphone Recording

    private func startMicRecording(filename: String) {
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        let url = Self.recordingsDirectory.appendingPathComponent("\(filename)_mic.m4a")
        micTempURL = url

        // Use AVAudioFile with AAC settings for compressed output
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]

        do {
            let file = try AVAudioFile(forWriting: url, settings: settings)
            micFile = file

            inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
                try? self?.micFile?.write(from: buffer)
            }

            engine.prepare()
            try engine.start()
            micEngine = engine
            print("🎤 Microphone recording started")
        } catch {
            print("❌ Mic recording failed: \(error)")
        }
    }

    // MARK: - System Audio Recording (ScreenCaptureKit)

    private func startSystemAudioRecording(filename: String) {
        let url = Self.recordingsDirectory.appendingPathComponent("\(filename)_system.m4a")
        systemTempURL = url

        Task {
            do {
                // Get shareable content (we need at least one display to capture audio)
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)

                guard let display = content.displays.first else {
                    print("❌ No display found for system audio capture")
                    return
                }

                let config = SCStreamConfiguration()
                config.capturesAudio = true
                config.excludesCurrentProcessAudio = false
                config.channelCount = 2
                config.sampleRate = 48000
                // We only want audio — minimize video overhead
                config.width = 2
                config.height = 2
                config.minimumFrameInterval = CMTime(value: 1, timescale: 1) // 1 fps min

                let filter = SCContentFilter(display: display, excludingWindows: [])
                let stream = SCStream(filter: filter, configuration: config, delegate: nil)

                let delegate = SystemAudioStreamDelegate(outputURL: url)
                try stream.addStreamOutput(delegate, type: .audio, sampleHandlerQueue: .global(qos: .userInitiated))
                self.streamDelegate = delegate

                try await stream.startCapture()
                self.systemStream = stream
                print("🔊 System audio recording started")
            } catch {
                print("❌ System audio recording failed: \(error)")
                print("   Make sure to grant Screen Recording permission in System Settings > Privacy & Security")
            }
        }
    }
}

// MARK: - System Audio Stream Delegate

class SystemAudioStreamDelegate: NSObject, SCStreamOutput {
    private var assetWriter: AVAssetWriter?
    private var audioInput: AVAssetWriterInput?
    private var started = false

    init(outputURL: URL) {
        super.init()
        do {
            // Remove existing file if any
            try? FileManager.default.removeItem(at: outputURL)

            let writer = try AVAssetWriter(outputURL: outputURL, fileType: .m4a)
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48000,
                AVNumberOfChannelsKey: 2,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            input.expectsMediaDataInRealTime = true
            writer.add(input)
            self.assetWriter = writer
            self.audioInput = input
        } catch {
            print("❌ Failed to create audio writer: \(error)")
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio else { return }
        guard sampleBuffer.isValid else { return }

        if !started {
            assetWriter?.startWriting()
            assetWriter?.startSession(atSourceTime: sampleBuffer.presentationTimeStamp)
            started = true
        }

        if audioInput?.isReadyForMoreMediaData == true {
            audioInput?.append(sampleBuffer)
        }
    }

    func stop() {
        audioInput?.markAsFinished()
        assetWriter?.finishWriting {
            print("✅ System audio file written")
        }
    }
}
