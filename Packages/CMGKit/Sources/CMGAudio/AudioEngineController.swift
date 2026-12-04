import AVFAudio
import CMGCore

/// Errors of `AudioEngineController`. The text appears on the Home screen.
enum AudioEngineError: Error, CustomStringConvertible {
    case noInput
    case nothingRecorded
    case cueUnavailable
    case formatChanged
    case engineStopped

    var description: String {
        switch self {
        case .noInput: "No microphone is available."
        case .nothingRecorded: "Nothing was recorded."
        case .cueUnavailable: "The cue sound could not be made."
        case .formatChanged: "The audio format changed after the recording. Run the test again."
        case .engineStopped: "iOS stopped the audio engine, probably because the route changed."
        }
    }
}

/// One `AVAudioEngine` for the cue sounds, the recording and the playback, so all three use
/// the same audio route. See "Audio session" in docs/PLAN.md.
///
/// The engine is built on first use, after the session is active, so it reads the input
/// format of the active route (8 or 16 kHz on Bluetooth HFP). No sample rate is fixed in code.
/// `stop()` throws the engine away. The next use builds a new one for the route of that time.
@MainActor
public final class AudioEngineController: AudioLoopback, CuePlaying {
    private struct Graph {
        let engine: AVAudioEngine
        let cuePlayer: AVAudioPlayerNode
        let recordingPlayer: AVAudioPlayerNode
        /// The format the recording player was connected with: the input format of the route.
        let inputFormat: AVAudioFormat
        let configurationObserver: any NSObjectProtocol
    }

    /// The cue sounds are made at this rate. The mixer converts them to the output rate.
    private static let cueSampleRate = 44_100.0

    private let cueBuffers: [Cue: AVAudioPCMBuffer]
    private var graph: Graph?
    private var recording: [AVAudioPCMBuffer] = []

    public init() {
        var buffers: [Cue: AVAudioPCMBuffer] = [:]
        for cue in Cue.allCases {
            buffers[cue] = CueTone.tone(for: cue).makeBuffer(sampleRate: Self.cueSampleRate)
        }
        cueBuffers = buffers
    }

    public func play(_ cue: Cue) async throws {
        guard let buffer = cueBuffers[cue] else {
            throw AudioEngineError.cueUnavailable
        }
        let graph = try runningGraph()
        try await play([buffer], on: graph.cuePlayer, of: graph.engine)
    }

    public func record(for duration: Duration) async throws {
        let graph = try runningGraph()
        let store = RecordingStore()
        let input = graph.engine.inputNode
        // Format nil: the tap uses the input's current format, which cannot mismatch the hardware.
        input.installTap(onBus: 0, bufferSize: 4_096, format: nil, block: Self.tapBlock(writingTo: store))
        defer {
            input.removeTap(onBus: 0)
        }
        try await Task.sleep(for: duration)
        recording = store.buffers()
    }

    public func playRecording() async throws {
        guard let first = recording.first else {
            throw AudioEngineError.nothingRecorded
        }
        let graph = try runningGraph()
        // A player node raises an Objective-C exception (a crash) for a buffer in another format.
        guard first.format == graph.inputFormat else {
            throw AudioEngineError.formatChanged
        }
        try await play(recording, on: graph.recordingPlayer, of: graph.engine)
    }

    public func stop() {
        recording = []
        guard let graph else {
            return
        }
        NotificationCenter.default.removeObserver(graph.configurationObserver)
        graph.cuePlayer.stop()
        graph.recordingPlayer.stop()
        graph.engine.stop()
        self.graph = nil
    }

    /// The running graph. Builds a new one when there is none, or when iOS stopped the engine.
    private func runningGraph() throws -> Graph {
        if let graph {
            if graph.engine.isRunning {
                return graph
            }
            throw AudioEngineError.engineStopped
        }
        let graph = try buildGraph()
        self.graph = graph
        return graph
    }

    private func buildGraph() throws -> Graph {
        let engine = AVAudioEngine()
        let inputFormat = engine.inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw AudioEngineError.noInput
        }
        guard let cueFormat = cueBuffers[.start]?.format else {
            throw AudioEngineError.cueUnavailable
        }
        let cuePlayer = AVAudioPlayerNode()
        let recordingPlayer = AVAudioPlayerNode()
        engine.attach(cuePlayer)
        engine.attach(recordingPlayer)
        engine.connect(cuePlayer, to: engine.mainMixerNode, format: cueFormat)
        engine.connect(recordingPlayer, to: engine.mainMixerNode, format: inputFormat)

        // On a route or format change iOS stops the engine. Stopping the players then ends
        // any wait in `play(_:on:of:)`, which reports the stop as an error.
        let observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { @Sendable _ in
            cuePlayer.stop()
            recordingPlayer.stop()
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            NotificationCenter.default.removeObserver(observer)
            throw error
        }
        return Graph(
            engine: engine,
            cuePlayer: cuePlayer,
            recordingPlayer: recordingPlayer,
            inputFormat: inputFormat,
            configurationObserver: observer
        )
    }

    /// Plays the buffers one after the other and returns when the last one has played.
    /// Cancelling the task stops the player at once.
    private func play(_ buffers: [AVAudioPCMBuffer], on player: AVAudioPlayerNode, of engine: AVAudioEngine) async throws {
        guard let last = buffers.last else {
            return
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                for buffer in buffers.dropLast() {
                    player.scheduleBuffer(buffer, completionHandler: nil)
                }
                // `@Sendable` keeps the handler off the main actor: iOS calls it on an audio thread.
                player.scheduleBuffer(last, completionCallbackType: .dataPlayedBack) { @Sendable _ in
                    continuation.resume()
                }
                player.play()
            }
        } onCancel: {
            player.stop()
        }
        try Task.checkCancellation()
        guard engine.isRunning else {
            throw AudioEngineError.engineStopped
        }
    }

    /// Made outside the main actor on purpose. iOS calls the tap block on an audio thread.
    /// A block made inside a main-actor method would be main-actor isolated, and Swift 6
    /// would stop the app when the audio thread calls it.
    private nonisolated static func tapBlock(writingTo store: RecordingStore) -> AVAudioNodeTapBlock {
        { buffer, _ in
            if let copy = buffer.deepCopy() {
                store.append(copy)
            }
        }
    }
}

/// The buffers that the input tap delivers on an audio thread.
///
/// `@unchecked Sendable`: the tap thread and the main actor both use the list,
/// and every access goes through the lock.
final class RecordingStore: @unchecked Sendable {
    private let lock = NSLock()
    private var collected: [AVAudioPCMBuffer] = []

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            collected.append(buffer)
        }
    }

    func buffers() -> [AVAudioPCMBuffer] {
        lock.withLock {
            collected
        }
    }
}
