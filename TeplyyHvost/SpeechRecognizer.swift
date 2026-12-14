import Foundation
import Speech
import AVFoundation
import Observation

/// Голосовой ввод для полей дневника. Распознавание идёт на устройстве, если iOS это поддерживает:
/// записи дневника — личные, их не нужно отправлять на сервер.
@MainActor
@Observable
final class SpeechRecognizer {
    /// Поле, в которое сейчас диктуют
    private(set) var activeFieldID: String?
    /// Подсказка или сообщение об ошибке для интерфейса
    var message: String?

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var onUpdate: ((String) -> Void)?
    @ObservationIgnored private var baseText = ""
    @ObservationIgnored private var tapInstalled = false
    @ObservationIgnored private var starting = false

    func toggle(fieldID: String, currentText: String, onUpdate: @escaping (String) -> Void) {
        if starting { return }
        if activeFieldID == fieldID {
            stop()
            return
        }
        stop()
        starting = true
        Task { [self] in
            await start(fieldID: fieldID, currentText: currentText, onUpdate: onUpdate)
            starting = false
        }
    }

    func stop() {
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if engine.isRunning { engine.stop() }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        onUpdate = nil
        activeFieldID = nil
        message = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Запуск

    private func start(fieldID: String, currentText: String, onUpdate: @escaping (String) -> Void) async {
        guard let recognizer, recognizer.isAvailable else {
            message = "Распознавание речи сейчас недоступно."
            return
        }
        guard await Self.requestSpeechAuthorization() else {
            message = "Нет доступа к распознаванию речи. Его можно разрешить в настройках iOS."
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            message = "Нет доступа к микрофону. Его можно разрешить в настройках iOS."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition {
                req.requiresOnDeviceRecognition = true
            }
            request = req
            baseText = currentText
            self.onUpdate = onUpdate
            activeFieldID = fieldID

            Self.installTap(on: engine.inputNode, into: req)
            tapInstalled = true
            engine.prepare()
            try engine.start()

            task = Self.startTask(recognizer: recognizer, request: req) { [weak self] text, isFinal, failed in
                Task { @MainActor in
                    self?.handle(text: text, isFinal: isFinal, failed: failed)
                }
            }
            message = "Слушаю… нажми на микрофон ещё раз, чтобы закончить"
        } catch {
            stop()
            message = "Не удалось включить микрофон."
        }
    }

    private func handle(text: String?, isFinal: Bool, failed: Bool) {
        guard activeFieldID != nil else { return }
        if let text, !text.isEmpty {
            onUpdate?(baseText.isEmpty ? text : baseText + " " + text)
        }
        if isFinal || failed { stop() }
    }

    // MARK: Вспомогательное (вне главного потока — колбэки приходят с аудио-потока)

    nonisolated private static func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    nonisolated private static func installTap(on node: AVAudioInputNode,
                                               into request: SFSpeechAudioBufferRecognitionRequest) {
        let format = node.outputFormat(forBus: 0)
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    nonisolated private static func startTask(recognizer: SFSpeechRecognizer,
                                              request: SFSpeechAudioBufferRecognitionRequest,
                                              handler: @escaping @Sendable (String?, Bool, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            handler(result?.bestTranscription.formattedString, result?.isFinal ?? false, error != nil)
        }
    }
}
