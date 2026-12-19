import Observation

/// Owns the life of the audio session for voice. `TurnCoordinator` asks it to begin and to end a turn, and
/// does not call the audio session itself. See "Audio session" in docs/PLAN.md.
///
/// On demand: the session is active only while a turn runs, so music keeps its normal quality between turns.
@MainActor
@Observable
public final class VoiceSession {
    @ObservationIgnored private let session: any AudioSessionManaging
    @ObservationIgnored private let engine: any EngineKeeping
    @ObservationIgnored private let microphone: any MicrophonePermission
    @ObservationIgnored private let ownership: AudioOwnership
    @ObservationIgnored private let clock: any TurnClock

    /// - Parameters:
    ///   - engine: The app's one audio engine. It stops before the session is released (ADR 0014).
    ///   - ownership: Who uses the audio. Voice takes it for the length of a turn (ADR 0033).
    public init(
        session: any AudioSessionManaging,
        engine: any EngineKeeping,
        microphone: any MicrophonePermission,
        ownership: AudioOwnership,
        clock: any TurnClock
    ) {
        self.session = session
        self.engine = engine
        self.microphone = microphone
        self.ownership = ownership
        self.clock = clock
    }

    /// The route changes and interruptions of the audio session. Each read returns a new stream.
    var events: AsyncStream<AudioSessionEvent> {
        session.events
    }

    // MARK: A turn

    // The order of the calls for a turn: `claimForTurn()`, then `beginTurn()`, then `endTurn(interrupted:)`.
    // After a `beginTurn()` that throws there is nothing to end. A turn that stops before `beginTurn()`
    // calls `cancelTurn()`.

    /// Takes the audio for a turn. Returns false when the audio check uses it.
    func claimForTurn() -> Bool {
        ownership.claim(.voice)
    }

    /// Gives the audio back for a turn that stopped before `beginTurn()`.
    func cancelTurn() {
        ownership.release(.voice)
    }

    /// Makes the session ready for the turn. Throws when iOS refuses. The audio is free again then.
    func beginTurn() async throws {
        do {
            _ = try await session.activate(mode: .standard)
        } catch {
            ownership.release(.voice)
            throw error
        }
    }

    /// Releases what the turn used.
    ///
    /// - Parameter interrupted: True when an interruption stopped the turn. iOS has deactivated the session then.
    func endTurn(interrupted: Bool) async {
        // The engine stops before the session is released (ADR 0014).
        engine.stop()
        if !interrupted {
            // When iOS refuses, the session stays active. The next turn activates it again and
            // releases it at its end, so nothing else needs to happen here.
            try? await session.deactivate()
        }
        ownership.release(.voice)
    }
}
