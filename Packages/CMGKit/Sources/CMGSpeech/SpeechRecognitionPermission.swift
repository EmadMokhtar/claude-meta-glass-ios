import CMGCore
import Speech

/// The speech recognition permission of iOS. The question text is `NSSpeechRecognitionUsageDescription` in Info.plist.
/// Without that key, iOS stops the app when it asks.
public struct SpeechRecognitionPermission: SpeechPermission {
    public init() {}

    public func request() async -> Bool {
        // iOS asks the user only the first time. Later calls return the stored answer at once.
        // iOS calls the handler on a queue of its choice, so the handler only passes the status on.
        let status = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { @Sendable status in
                continuation.resume(returning: status)
            }
        }
        return status == .authorized
    }
}
