
@preconcurrency import AVFoundation
import MediaPlayer
import SwiftUI

@MainActor
final class SpeechPlaybackManager: NSObject, ObservableObject {
    static let shared = SpeechPlaybackManager()

    enum PlaybackState: Sendable {
        case stopped
        case playing
        case paused
    }

    private let synthesizer = AVSpeechSynthesizer()
    private let remoteCommandCenter = MPRemoteCommandCenter.shared()

    private var pendingSpeechRequestID: UUID?
    private var speechStartTask: Task<Void, Never>?
    private var activeUtterance: AVSpeechUtterance?
    private var chunkStartedAt: Date?
    private var interruptionObserver: NSObjectProtocol?
    private var mustRestartCurrentChunk = false

    private(set) var currentChapter: Chapter?
    private var chunks: [String] = []

    var onProgressChanged: ((Chapter, Int) -> Void)?
    var onListeningTimeChanged: ((Chapter, TimeInterval) -> Void)?

    @Published private(set) var playbackState: PlaybackState = .stopped
    @Published private(set) var completedChapterID: UUID?
    @Published private(set) var currentChunkIndex = 0
    @Published private(set) var chunkCount = 0
    @Published var selectedVoiceIdentifier: String?
    @Published var rate: Float = 0.5
    @Published private(set) var errorMessage: String?

    override init() {
        super.init()

        synthesizer.delegate = self
        synthesizer.usesApplicationAudioSession = true

        loadSettings()
        configureRemoteCommands()
        configureAudioInterruptionObserver()
    }

    deinit {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
    }

    var availableVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .sorted {
                let lhs = "\($0.language) \($0.name)"
                let rhs = "\($1.language) \($1.name)"
                return lhs < rhs
            }
    }

    var progressDescription: String {
        guard chunkCount > 0 else {
            return "No chapter loaded"
        }

        return "\(min(currentChunkIndex + 1, chunkCount)) / \(chunkCount)"
    }

    var progress: Double {
        guard chunkCount > 0 else {
            return 0
        }

        return Double(currentChunkIndex + 1) / Double(chunkCount)
    }

    var canPlay: Bool {
        !chunks.isEmpty
    }

    private func recordListeningTime() {
        guard let startedAt = chunkStartedAt,
              let currentChapter else {
            return
        }

        chunkStartedAt = nil

        let elapsed = Date().timeIntervalSince(startedAt)

        guard elapsed > 0 else {
            return
        }

        onListeningTimeChanged?(currentChapter, elapsed)
    }

    func load(chapter: Chapter, startingAt chunkIndex: Int = 0) {
        stop()

        completedChapterID = nil
        currentChapter = chapter
        chunks = makeSpeechChunks(from: chapter.text)
        chunkCount = chunks.count

        currentChunkIndex = chunks.isEmpty
            ? 0
            : min(max(0, chunkIndex), chunks.count - 1)

        updateNowPlayingInfo()
        notifyProgressChanged()
    }

    func loadManualText(_ text: String) {
        stop()

        completedChapterID = nil
        currentChapter = nil
        chunks = makeSpeechChunks(from: text)
        chunkCount = chunks.count
        currentChunkIndex = 0

        updateNowPlayingInfo(title: "Manual Text")
    }

    func playPause() {
        switch playbackState {
        case .stopped:
            start()
        case .playing:
            pause()
        case .paused:
            resume()
        }
    }

    func start() {
        switch playbackState {
        case .stopped:
            playCurrentChunk()
        case .paused:
            resume()
        case .playing:
            break
        }
    }

    func stop() {
        recordListeningTime()

        speechStartTask?.cancel()
        speechStartTask = nil

        pendingSpeechRequestID = nil
        mustRestartCurrentChunk = false

        activeUtterance = nil
        chunkStartedAt = nil

        playbackState = .stopped

        synthesizer.stopSpeaking(at: .immediate)

        notifyProgressChanged()
        updateNowPlayingInfo()
    }

    func next() {
        guard !chunks.isEmpty else {
            return
        }

        let nextIndex = min(currentChunkIndex + 1, chunks.count - 1)

        guard nextIndex != currentChunkIndex else {
            return
        }

        moveToChunk(at: nextIndex)
    }

    func previous() {
        guard !chunks.isEmpty else {
            return
        }

        let hasJustStarted = chunkStartedAt.map {
            Date().timeIntervalSince($0) < 3
        } ?? true

        let previousIndex = hasJustStarted
            ? max(currentChunkIndex - 1, 0)
            : currentChunkIndex

        moveToChunk(at: previousIndex)
    }

    func rewindApproximatelyFiveSeconds() {
        guard !chunks.isEmpty else {
            return
        }

        moveToChunk(at: max(currentChunkIndex - 1, 0))
    }

    func forwardApproximatelyFiveSeconds() {
        next()
    }

    func setVoice(_ voice: AVSpeechSynthesisVoice) {
        selectedVoiceIdentifier = voice.identifier

        UserDefaults.standard.set(
            voice.identifier,
            forKey: "selectedVoiceIdentifier"
        )

        restartCurrentChunkIfNeeded()
    }

    func useSpeakScreenVoice() {
        selectedVoiceIdentifier = nil

        UserDefaults.standard.removeObject(
            forKey: "selectedVoiceIdentifier"
        )

        restartCurrentChunkIfNeeded()
    }

    func setRate(_ rate: Float) {
        self.rate = rate

        UserDefaults.standard.set(
            rate,
            forKey: "speechRate"
        )

        restartCurrentChunkIfNeeded()
    }

    private func pause() {
        guard playbackState == .playing else {
            return
        }

        recordListeningTime()

        speechStartTask?.cancel()
        speechStartTask = nil
        pendingSpeechRequestID = nil

        playbackState = .paused

        if synthesizer.isSpeaking {
            synthesizer.pauseSpeaking(at: .word)
        }

        updateNowPlayingInfo()
    }

    private func resume() {
        guard !chunks.isEmpty else {
            playbackState = .stopped
            return
        }

        playbackState = .playing

        if mustRestartCurrentChunk {
            mustRestartCurrentChunk = false
            playCurrentChunk()
            updateNowPlayingInfo()
            return
        }

        if synthesizer.isPaused {
            if synthesizer.continueSpeaking() {
                chunkStartedAt = Date()
            } else {
                playCurrentChunk()
            }
        } else {
            playCurrentChunk()
        }

        updateNowPlayingInfo()
    }

    private func moveToChunk(at index: Int) {
        guard chunks.indices.contains(index) else {
            return
        }

        let shouldPlay = playbackState == .playing

        recordListeningTime()

        speechStartTask?.cancel()
        speechStartTask = nil
        pendingSpeechRequestID = nil

        activeUtterance = nil
        chunkStartedAt = nil

        synthesizer.stopSpeaking(at: .immediate)

        currentChunkIndex = index
        notifyProgressChanged()

        if shouldPlay {
            playCurrentChunk()
        } else {
            updateNowPlayingInfo()
        }
    }

    private func restartCurrentChunkIfNeeded() {
        switch playbackState {
        case .playing:
            moveToChunk(at: currentChunkIndex)

        case .paused:
            speechStartTask?.cancel()
            speechStartTask = nil
            pendingSpeechRequestID = nil

            mustRestartCurrentChunk = true

            activeUtterance = nil
            chunkStartedAt = nil

            synthesizer.stopSpeaking(at: .immediate)

            updateNowPlayingInfo()

        case .stopped:
            updateNowPlayingInfo()
        }
    }

    private func playCurrentChunk() {
        guard chunks.indices.contains(currentChunkIndex) else {
            chunkStartedAt = nil
            playbackState = .stopped
            updateNowPlayingInfo()
            return
        }

        errorMessage = nil
        chunkStartedAt = nil
        playbackState = .playing

        notifyProgressChanged()

        speechStartTask?.cancel()

        let requestID = UUID()
        pendingSpeechRequestID = requestID

        let chunk = chunks[currentChunkIndex]

        speechStartTask = Task { [weak self] in
            await self?.beginSpeaking(chunk, requestID: requestID)
        }

        updateNowPlayingInfo()
    }

    private func notifyProgressChanged() {
        guard let currentChapter else {
            return
        }

        onProgressChanged?(currentChapter, currentChunkIndex)
    }

    private func beginSpeaking(
        _ chunk: String,
        requestID: UUID
    ) async {
        do {
            try await configureAudioSession()
        } catch {
            guard !Task.isCancelled,
                  pendingSpeechRequestID == requestID,
                  playbackState == .playing else {
                return
            }

            errorMessage = "Unable to start audio playback: \(error.localizedDescription)"
            playbackState = .stopped
            chunkStartedAt = nil
            speechStartTask = nil
            pendingSpeechRequestID = nil
            updateNowPlayingInfo()
            return
        }

        guard !Task.isCancelled,
              pendingSpeechRequestID == requestID,
              playbackState == .playing else {
            return
        }

        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }

        activeUtterance = nil

        guard !Task.isCancelled,
              pendingSpeechRequestID == requestID,
              playbackState == .playing else {
            return
        }

        let utterance = AVSpeechUtterance(string: chunk)

        if let identifier = selectedVoiceIdentifier,
           let voice = AVSpeechSynthesisVoice(identifier: identifier) {
            utterance.voice = voice
        } else {
            utterance.prefersAssistiveTechnologySettings = true
        }

        utterance.rate = rate

        guard !Task.isCancelled,
              pendingSpeechRequestID == requestID,
              playbackState == .playing else {
            return
        }

        activeUtterance = utterance
        synthesizer.speak(utterance)
        speechStartTask = nil
    }

    private func makeSpeechChunks(from text: String) -> [String] {
        let paragraphs = text
            .components(separatedBy: .newlines)
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter {
                !$0.isEmpty
            }

        return paragraphs.flatMap(splitLongParagraph)
    }

    private func splitLongParagraph(_ paragraph: String) -> [String] {
        let maximumChunkLength = 900

        guard paragraph.count > maximumChunkLength else {
            return [paragraph]
        }

        let sentences = paragraph.split(
            whereSeparator: { ".!?".contains($0) }
        )

        var chunks: [String] = []
        var currentChunk = ""

        for sentence in sentences {
            let next = currentChunk.isEmpty
                ? String(sentence)
                : "\(currentChunk). \(sentence)"

            if next.count > maximumChunkLength,
               !currentChunk.isEmpty {
                chunks.append(currentChunk)
                currentChunk = String(sentence)
            } else {
                currentChunk = next
            }
        }

        if !currentChunk.isEmpty {
            chunks.append(currentChunk)
        }

        return chunks
    }

    private func configureAudioSession() async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let audioSession = AVAudioSession.sharedInstance()

                do {
                    try audioSession.setCategory(
                        .playback,
                        mode: .spokenAudio
                    )

                    if #available(iOS 27.0, *) {
                        audioSession.activate(options: []) {
                            success, error in

                            if success {
                                continuation.resume()
                            } else {
                                continuation.resume(
                                    throwing: error ?? SpeechPlaybackError.audioSessionActivationFailed
                                )
                            }
                        }
                    } else {
                        try audioSession.setActive(true)
                        continuation.resume()
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func loadSettings() {
        selectedVoiceIdentifier = UserDefaults.standard.string(
            forKey: "selectedVoiceIdentifier"
        )

        if UserDefaults.standard.object(forKey: "speechRate") != nil {
            rate = UserDefaults.standard.float(forKey: "speechRate")
        }
    }

    private func configureRemoteCommands() {
        remoteCommandCenter.playCommand.isEnabled = true
        remoteCommandCenter.pauseCommand.isEnabled = true
        remoteCommandCenter.nextTrackCommand.isEnabled = true
        remoteCommandCenter.previousTrackCommand.isEnabled = true
        remoteCommandCenter.skipBackwardCommand.isEnabled = true
        remoteCommandCenter.skipForwardCommand.isEnabled = true

        remoteCommandCenter.skipBackwardCommand.preferredIntervals = [5]
        remoteCommandCenter.skipForwardCommand.preferredIntervals = [5]

        _ = [
            remoteCommandCenter.playCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    self?.resume()
                }
                return .success
            },

            remoteCommandCenter.pauseCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    self?.pause()
                }
                return .success
            },

            remoteCommandCenter.nextTrackCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    self?.next()
                }
                return .success
            },

            remoteCommandCenter.previousTrackCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    self?.previous()
                }
                return .success
            },

            remoteCommandCenter.skipBackwardCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    self?.rewindApproximatelyFiveSeconds()
                }
                return .success
            },

            remoteCommandCenter.skipForwardCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    self?.forwardApproximatelyFiveSeconds()
                }
                return .success
            }
        ]
    }

    private func configureAudioInterruptionObserver() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor in
                self?.handleAudioInterruption(notification)
            }
        }
    }

    private func handleAudioInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        switch type {
        case .began:
            guard playbackState == .playing else {
                return
            }

            recordListeningTime()

            speechStartTask?.cancel()
            speechStartTask = nil
            pendingSpeechRequestID = nil

            playbackState = .paused
            updateNowPlayingInfo()

        case .ended:
            break

        @unknown default:
            break
        }
    }

    private func updateNowPlayingInfo(title: String? = nil) {
        let chapterTitle = title ?? currentChapter?.title ?? "NovelReader"

        let appName = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleDisplayName"
        ) as? String
            ?? Bundle.main.object(
                forInfoDictionaryKey: "CFBundleName"
            ) as? String
            ?? "NovelReader"

        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: chapterTitle,
            MPMediaItemPropertyArtist: appName,
            MPNowPlayingInfoPropertyPlaybackRate: playbackState == .playing
                ? Double(rate / 0.5)
                : 0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: currentChunkIndex,
            MPNowPlayingInfoPropertyPlaybackQueueCount: chunkCount
        ]
    }

    private func handleDidStart(_ utterance: AVSpeechUtterance) {
        guard playbackState == .playing,
              let activeUtterance,
              activeUtterance === utterance else {
            return
        }

        if chunkStartedAt == nil {
            chunkStartedAt = Date()
        }
        updateNowPlayingInfo()
    }

    private func handleDidFinish(_ utterance: AVSpeechUtterance) {
        guard playbackState == .playing,
              let activeUtterance,
              activeUtterance === utterance else {
            return
        }

        recordListeningTime()
        self.activeUtterance = nil

        if currentChunkIndex + 1 < chunks.count {
            currentChunkIndex += 1
            playCurrentChunk()
        } else {
            chunkStartedAt = nil
            playbackState = .stopped
            completedChapterID = currentChapter?.id

            notifyProgressChanged()
            updateNowPlayingInfo()
        }
    }

    private func handleDidCancel(_ utterance: AVSpeechUtterance) {
        guard let activeUtterance,
              activeUtterance === utterance else {
            return
        }

        self.activeUtterance = nil

        guard playbackState == .playing else {
            chunkStartedAt = nil
            return
        }

        recordListeningTime()

        speechStartTask?.cancel()
        speechStartTask = nil
        pendingSpeechRequestID = nil

        playbackState = .stopped
        chunkStartedAt = nil

        updateNowPlayingInfo()
    }
}

extension SpeechPlaybackManager: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didStart utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in
            self?.handleDidStart(utterance)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in
            self?.handleDidFinish(utterance)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in
            self?.handleDidCancel(utterance)
        }
    }
}

private enum SpeechPlaybackError: LocalizedError {
    case audioSessionActivationFailed

    var errorDescription: String? {
        "The audio session could not be activated."
    }
}
