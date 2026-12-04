/// Runs `step`. If iOS stopped the audio engine during the step, runs it once more.
///
/// iOS stops the engine when the audio route or its format changes, for example when the
/// glasses microphone takes over just after the session starts. `step` must build a fresh
/// engine when the old one has stopped, so the second run uses the new route.
/// A cancelled task is not run again. See ADR 0017.
func retryingOnceIfEngineStopped<T>(
    isolation: isolated (any Actor)? = #isolation,
    _ step: () async throws -> T
) async throws -> T {
    do {
        return try await step()
    } catch AudioEngineError.engineStopped {
        try Task.checkCancellation()
        return try await step()
    }
}
