// The triggers of a turn. See "Triggers" in docs/PLAN.md. Every trigger ends in `TurnCoordinator.trigger(from:)`.

/// What started a trigger.
public enum TriggerKind: String, Sendable {
    /// The talk button on the Home screen (T1 in the plan).
    case button
    /// The App Intent, started by the Action Button, a Shortcut or Siri (T2).
    case appIntent
    /// A media button, such as a tap on the glasses (T3).
    case mediaButton
}

/// What the coordinator did with a trigger.
public enum TriggerResult: Sendable, Equatable {
    /// The trigger started a turn, stopped the listening, or interrupted the voice.
    case accepted
    /// The app waits for the answer, so the trigger does nothing (ADR 0032).
    case ignoredWhileThinking
    /// The audio check uses the audio, so no turn can start (ADR 0033).
    case audioInUse
}

/// The last trigger and its result, for the Home screen. It shows in the hardware check if a trigger arrived.
public struct TriggerRecord: Sendable, Equatable {
    public let kind: TriggerKind
    public let result: TriggerResult

    public init(kind: TriggerKind, result: TriggerResult) {
        self.kind = kind
        self.result = result
    }
}

/// A trigger outside the app's own screen, such as a media button. `CMGTriggers` has one type per source.
@MainActor
public protocol TriggerSource: AnyObject {
    /// One value per press. Read it in one place only.
    var events: AsyncStream<TriggerKind> { get }

    /// Starts to watch for presses. Does nothing when it watches already.
    func start()

    /// Stops watching. A later `start()` watches again.
    func stop()
}
