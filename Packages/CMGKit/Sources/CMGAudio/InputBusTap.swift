/// Who holds the tap on input bus 0 of the audio engine, or nil when the bus is free.
///
/// The recording of the audio check and the speech recogniser both tap the microphone input,
/// and `AudioEngineController` has one engine. A second tap on the same bus raises an
/// Objective-C exception, which Swift cannot catch, so the app would crash.
/// This one shared flag lets the controller refuse the second tap with an error instead (ruling R29).
///
/// It knows the owner, not only "tapped yes or no", so `stopInputTap()` removes only the tap of
/// the speech recogniser and never the tap of a running recording.
struct InputBusTap: Equatable {
    enum Owner: Equatable {
        /// The record step of the audio check, `AudioEngineController.record(for:)`.
        case recording
        /// The input of the speech recogniser, `AudioEngineController.startInputTap(_:)`.
        case recognition
    }

    private(set) var owner: Owner?

    /// Throws `AudioEngineError.inputInUse` when `newOwner` may not install a tap now.
    ///
    /// The bus must be free. The one exception: the speech recogniser may start again while it holds
    /// the bus, because `startInputTap(_:)` removes its old tap first. A recording never shares the bus.
    func checkAvailable(to newOwner: Owner) throws {
        switch (owner, newOwner) {
        case (nil, _), (.recognition, .recognition):
            return
        default:
            throw AudioEngineError.inputInUse
        }
    }

    /// Marks the bus as tapped by `newOwner`. Throws `AudioEngineError.inputInUse` when it is not free.
    /// Call it before the tap is installed, and `release(_:)` after the tap is removed.
    mutating func claim(_ newOwner: Owner) throws {
        guard owner == nil else {
            throw AudioEngineError.inputInUse
        }
        owner = newOwner
    }

    /// Marks the bus as free again, but only when `oldOwner` holds it. Call it after the tap is removed.
    mutating func release(_ oldOwner: Owner) {
        if owner == oldOwner {
            owner = nil
        }
    }
}
