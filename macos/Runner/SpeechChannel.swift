import Cocoa
import FlutterMacOS
import Speech
import AVFoundation

/// Swift MethodChannel wrapper for SFSpeechRecognizer + AVAudioEngine.
///
/// Channel name: "aurora.notes/speech"
///
/// Dart → Swift methods:
///   startListening  → null on success, FlutterError on failure
///   stopListening   → {"text": String, "audioPath": String}
///   requestPermission → Bool
///
/// Swift → Dart callbacks (via channel.invokeMethod):
///   onPartialResult  {"text": String}
class SpeechChannel: NSObject, SFSpeechRecognizerDelegate {
    static let channelName = "aurora.notes/speech"

    private let channel: FlutterMethodChannel
    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private var audioFile: AVAudioFile?
    private var audioOutputPath: String?
    private var lastPartialText: String = ""

    init(messenger: FlutterBinaryMessenger) {
        self.channel = FlutterMethodChannel(
            name: SpeechChannel.channelName,
            binaryMessenger: messenger
        )
        super.init()

        // Prefer Chinese; fall back to device locale if zh-CN unavailable.
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
            ?? SFSpeechRecognizer()
        speechRecognizer?.delegate = self

        channel.setMethodCallHandler { [weak self] call, result in
            self?.handle(call: call, result: result)
        }
    }

    // MARK: - Dispatch

    private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "requestPermission":
            requestPermission(result: result)
        case "startListening":
            startListening(result: result)
        case "stopListening":
            stopListening(result: result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - requestPermission

    private func requestPermission(result: @escaping FlutterResult) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                result(status == .authorized)
            }
        }
    }

    // MARK: - startListening

    private func startListening(result: @escaping FlutterResult) {
        stopAudioEngine()
        lastPartialText = ""

        let currentStatus = SFSpeechRecognizer.authorizationStatus()

        // If already authorized, start immediately without triggering a TCC request.
        // This avoids a crash on macOS 26 when the app is launched via `flutter run`
        // (responsible process chain: VS Code → dart → app confuses TCC on first run).
        if currentStatus == .authorized {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                guard let recognizer = self.speechRecognizer, recognizer.isAvailable else {
                    result(FlutterError(code: "NOT_AVAILABLE", message: "语音识别当前不可用", details: nil))
                    return
                }
                do {
                    try self.startAudioEngineInternal()
                    result(nil)
                } catch {
                    result(FlutterError(code: "START_FAILED", message: error.localizedDescription, details: nil))
                }
            }
            return
        }

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            guard let self = self else { return }
            DispatchQueue.main.async {
                guard status == .authorized else {
                    result(FlutterError(
                        code: "PERMISSION_DENIED",
                        message: "语音识别权限未授予。请前往「系统设置 → 隐私与安全性 → 语音识别」手动开启，或运行 Release 版 App 以触发正常授权弹窗。",
                        details: nil
                    ))
                    return
                }
                guard let recognizer = self.speechRecognizer, recognizer.isAvailable else {
                    result(FlutterError(
                        code: "NOT_AVAILABLE",
                        message: "语音识别当前不可用",
                        details: nil
                    ))
                    return
                }
                do {
                    try self.startAudioEngineInternal()
                    result(nil)
                } catch {
                    result(FlutterError(
                        code: "START_FAILED",
                        message: error.localizedDescription,
                        details: nil
                    ))
                }
            }
        }
    }

    private func startAudioEngineInternal() throws {
        // Prepare output WAV file path.
        let dir = NSTemporaryDirectory()
        let filename = "aurora_voice_\(Int(Date().timeIntervalSince1970)).wav"
        audioOutputPath = (dir as NSString).appendingPathComponent(filename)

        // Create recognition request.
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        recognitionRequest = request

        // Tap the input node; feed buffers to both STT and audio file.
        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        if let path = audioOutputPath {
            let url = URL(fileURLWithPath: path)
            audioFile = try AVAudioFile(forWriting: url, settings: format.settings)
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
            try? self?.audioFile?.write(from: buffer)
        }

        audioEngine.prepare()
        try audioEngine.start()

        // Start recognition; emit partial results to Dart.
        recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, error in
            guard let self = self else { return }
            if let result = result {
                let text = result.bestTranscription.formattedString
                self.lastPartialText = text
                DispatchQueue.main.async {
                    self.channel.invokeMethod("onPartialResult", arguments: ["text": text])
                }
            }
            if error != nil || result?.isFinal == true {
                self.stopAudioEngine()
            }
        }
    }

    // MARK: - stopListening

    private func stopListening(result: @escaping FlutterResult) {
        let finalText = lastPartialText
        let audioPath = audioOutputPath ?? ""
        stopAudioEngine()
        result(["text": finalText, "audioPath": audioPath])
    }

    // MARK: - stopAudioEngine (shared teardown)

    private func stopAudioEngine() {
        guard audioEngine.isRunning else { return }
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        recognitionRequest?.endAudio()
        audioFile = nil
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    // MARK: - SFSpeechRecognizerDelegate

    func speechRecognizer(
        _ speechRecognizer: SFSpeechRecognizer,
        availabilityDidChange available: Bool
    ) {
        DispatchQueue.main.async {
            self.channel.invokeMethod(
                "onAvailabilityChanged",
                arguments: ["available": available]
            )
        }
    }
}
