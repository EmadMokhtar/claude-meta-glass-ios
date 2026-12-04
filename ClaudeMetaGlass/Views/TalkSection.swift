import CMGCore
import SwiftUI

/// The Milestone 3 part of the Home screen: the talk button, the live transcript, the answer,
/// the failure sentence and the time values of the last answer.
/// See "Screens" and "Milestone 3: Voice loop" in docs/PLAN.md.
struct TalkSection: View {
    let coordinator: TurnCoordinator
    /// True while the audio check runs. The talk button is off then, because the two cannot share the microphone (ruling R28).
    let isAudioCheckBusy: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            talkButton
            textBlock("You said", coordinator.transcript, placeholder: "Your words appear here.")
            textBlock("Answer", coordinator.answer, placeholder: "The answer appears here.")
            if let failure = coordinator.failure {
                Label(failure.spokenSentence, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            Divider()
            timeValues
        }
        .padding()
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var talkButton: some View {
        Button {
            coordinator.trigger()
        } label: {
            Label(coordinator.state.talkLabel, systemImage: coordinator.state.talkIcon)
                .font(.title2.bold())
                .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        // While the app thinks, the press does nothing (ADR 0022), so the button says so.
        .disabled(coordinator.state.ignoresTalkButton || isAudioCheckBusy)
    }

    private func textBlock(_ title: String, _ text: String, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Text(text.isEmpty ? placeholder : text)
                .foregroundStyle(text.isEmpty ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The times of the last answer that was spoken. They stay while a follow-up question runs.
    private var timeValues: some View {
        let timings = coordinator.lastAnswerTimings
        return VStack(alignment: .leading, spacing: 8) {
            Text("Time of the last answer")
                .font(.headline)
            timeRow("Speech", timings?.endOfSpeech)
            timeRow("End of speech → first text", timings?.speechToFirstText)
            timeRow("First text → first sound", timings?.firstTextToFirstSound)
            timeRow("End of speech → first sound", timings?.speechToFirstSound, note: "target under 3 s")
        }
    }

    private func timeRow(_ title: String, _ value: Duration?, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            LabeledContent(title) {
                Text(Self.seconds(value))
                    .monospacedDigit()
            }
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The time in seconds with two decimals, or a dash when it is not known yet.
    /// `String(format:)` always writes a decimal point, so the screen reads the same in every language.
    private static func seconds(_ duration: Duration?) -> String {
        guard let duration else {
            return "–"
        }
        return String(format: "%.2f s", duration / .seconds(1))
    }
}

private extension TurnState {
    /// The text of the talk button. It tells what a press does now.
    var talkLabel: String {
        switch self {
        case .idle: "Talk"
        case .listening: "Stop"
        // The capturing state comes in Milestone 6. A press does nothing there either.
        case .thinking, .capturing: "Thinking…"
        case .speaking: "Interrupt"
        }
    }

    var talkIcon: String {
        switch self {
        case .idle: "mic.fill"
        case .listening: "stop.fill"
        case .thinking, .capturing: "ellipsis"
        case .speaking: "hand.raised.fill"
        }
    }

    /// True in the states where the coordinator ignores the trigger.
    var ignoresTalkButton: Bool {
        self == .thinking || self == .capturing
    }
}
