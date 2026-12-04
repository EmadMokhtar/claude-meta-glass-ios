/// The times of one turn, measured from the moment of the trigger.
/// Milestone 3 shows them on the Home screen, to check the latency goal of the plan.
/// A value is nil until the turn has reached that point.
public struct TurnTimings: Sendable, Equatable {
    /// When the user stopped speaking.
    public var endOfSpeech: Duration?
    /// When the first text of the answer arrived.
    public var firstText: Duration?
    /// When the first sentence of the answer started to play.
    public var firstSound: Duration?

    /// The wait the user feels: from the end of the question to the first sound of the answer.
    /// It is nil until both times are known.
    public var speechToFirstSound: Duration? {
        guard let endOfSpeech, let firstSound else {
            return nil
        }
        return firstSound - endOfSpeech
    }

    public init(endOfSpeech: Duration? = nil, firstText: Duration? = nil, firstSound: Duration? = nil) {
        self.endOfSpeech = endOfSpeech
        self.firstText = firstText
        self.firstSound = firstSound
    }
}
