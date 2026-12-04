// The bookkeeping of `SystemSpeaker`, as pure Swift with no Apple speech type, so unit tests can check it.
// It keeps the contract of `Speaker` in CMGCore (VoiceInterfaces.swift). See ADR 0024.

/// The ID of one queued sentence.
struct SentenceID: Hashable, Sendable {
    /// The generation of the bookkeeping when the sentence was queued. `stop()` starts a new generation.
    let generation: Int
    /// Goes up with every queued sentence, so a sentence queued later has a larger number.
    let number: Int
}

/// Which sentences the speaker still waits for, and which waits run.
///
/// The speaker calls it on the main actor, for every sentence it queues and for every callback of the synthesiser.
/// It keeps these rules of the `Speaker` contract:
/// - A wait returns when every sentence queued before it has ended, or at `stop()`.
/// - A wait that starts after `stop()` waits for the sentences queued after `stop()`.
/// - A sentence that `stop()` stopped or dropped never ends a later wait and never reports its start,
///   also when its callback arrives late.
///
/// `Waiter` is what a wait resumes. The speaker uses a continuation. Tests use plain values.
struct SpeakerBookkeeping<Waiter> {
    /// Goes up by one at every `stop()`. A sentence of an older generation was stopped or dropped.
    private(set) var generation = 0
    private var lastNumber = 0
    /// The sentences of the current generation that have not ended.
    private var pending: Set<SentenceID> = []
    /// The waits that run, each with the number of the last sentence queued when it started.
    private var waits: [(waiter: Waiter, lastNumber: Int)] = []

    /// Queues a sentence. Returns its ID.
    mutating func enqueue() -> SentenceID {
        lastNumber += 1
        let id = SentenceID(generation: generation, number: lastNumber)
        pending.insert(id)
        return id
    }

    /// True when the speaker must report the start of the sentence: the sentence belongs to the current
    /// generation and has not ended. A late start of a stopped sentence returns false.
    func shouldReportStart(of id: SentenceID) -> Bool {
        id.generation == generation && pending.contains(id)
    }

    /// Records that the sentence has finished or was cancelled. Returns the waits that must return now.
    /// A sentence of an older generation, or one that has ended already, changes nothing.
    mutating func end(_ id: SentenceID) -> [Waiter] {
        guard id.generation == generation, pending.remove(id) != nil else {
            return []
        }
        return takeFinishedWaits()
    }

    /// Starts a wait for the sentences queued so far. Returns the waiter when it must return at once,
    /// because none of those sentences is pending. Otherwise keeps it, and returns nothing.
    mutating func wait(_ waiter: Waiter) -> [Waiter] {
        waits.append((waiter, lastNumber))
        return takeFinishedWaits()
    }

    /// Stops every sentence: starts a new generation and forgets the pending sentences.
    /// Returns every wait that runs, because each one must return now.
    mutating func stop() -> [Waiter] {
        generation += 1
        pending.removeAll()
        let stopped = waits.map(\.waiter)
        waits.removeAll()
        return stopped
    }

    /// Removes and returns, in their order, the waits whose sentences have all ended.
    private mutating func takeFinishedWaits() -> [Waiter] {
        let oldestPending = pending.map(\.number).min() ?? Int.max
        // A wait is done when every sentence it waits for has a number below the oldest pending one.
        let done = waits.filter { $0.lastNumber < oldestPending }
        waits.removeAll { $0.lastNumber < oldestPending }
        return done.map(\.waiter)
    }
}

/// True when the sentence has at least one letter or digit, in any script.
///
/// The speaker skips any other sentence (ADR 0024): it is not spoken and does not count.
/// A line of dashes such as `------------` passes the sentence chunker, but it has nothing to say.
func isSpeakable(_ sentence: String) -> Bool {
    sentence.contains { $0.isLetter || $0.isNumber }
}
