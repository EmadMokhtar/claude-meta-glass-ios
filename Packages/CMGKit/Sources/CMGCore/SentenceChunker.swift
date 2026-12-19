/// Cuts the streamed text of an answer into whole sentences.
/// The coordinator speaks each sentence as soon as it is complete, so the user hears the answer
/// before the gateway has sent all of it. See "Sentence chunker" in docs/PLAN.md and ADR 0018.
///
/// Call `append(_:)` with each piece of text. It returns the sentences that this piece completed.
/// Call `finish()` when the stream ends. It returns the text that is left, and the chunker is ready for the next turn.
///
/// The rules:
/// - `.`, `?` and `!` end a sentence only when the next character is white space, or when the stream ends.
///   So `3.5` is never split.
/// - A `.` after `e.g.`, `i.e.`, `etc.`, `mr.`, `mrs.`, `ms.`, `dr.` or `vs.` (in any case) does not end a sentence.
/// - The Arabic question mark `؟` and a line break always end a sentence.
/// - A sentence shorter than `minimumLength` characters joins the next sentence.
/// - `*`, `#` and backticks are removed, and every sentence is trimmed and never empty.
public struct SentenceChunker: Sendable {
    /// A sentence with fewer characters than this joins the next one. `finish()` ignores it.
    public let minimumLength: Int

    /// The cleaned text that has not been returned yet.
    private var buffer = ""

    /// Words that end with a `.` that does not end the sentence. Lower case.
    private static let abbreviations: Set<String> = ["e.g.", "i.e.", "etc.", "mr.", "mrs.", "ms.", "dr.", "vs."]
    /// Characters that end a sentence when white space follows them.
    private static let endMarks: Set<Character> = [".", "?", "!"]
    /// The Arabic question mark `؟` (U+061F). It ends a sentence wherever it is.
    private static let arabicQuestionMark: Character = "\u{061F}"
    /// Markdown characters that the speaker must not read aloud.
    private static let markdownMarks: Set<Character> = ["*", "#", "`"]

    /// Creates a chunker. `minimumLength` is the number of characters a sentence needs to stand alone.
    public init(minimumLength: Int = 12) {
        self.minimumLength = minimumLength
    }

    /// Adds a piece of text. Returns the sentences that are complete now, in order.
    /// The result is empty while the text so far holds no complete sentence.
    public mutating func append(_ text: String) -> [String] {
        buffer.append(contentsOf: text.filter { !Self.markdownMarks.contains($0) })
        var sentences: [String] = []
        while let sentence = removeFirstCompleteSentence() {
            sentences.append(sentence)
        }
        return sentences
    }

    /// Ends the stream. Returns the text that is left, trimmed, as one sentence, or nothing when no text is left.
    /// It does not check `minimumLength`. The chunker starts empty again.
    public mutating func finish() -> [String] {
        let rest = Self.trimmed(buffer[...])
        buffer = ""
        return rest.isEmpty ? [] : [rest]
    }

    /// Removes the first sentence that is complete and long enough from the buffer, and returns it.
    /// A sentence that is too short stays in the buffer, so it joins the next one.
    private mutating func removeFirstCompleteSentence() -> String? {
        var index = buffer.startIndex
        while index < buffer.endIndex {
            let next = buffer.index(after: index)
            if endsSentence(at: index) {
                let sentence = Self.trimmed(buffer[..<next])
                if !sentence.isEmpty, sentence.count >= minimumLength {
                    buffer.removeSubrange(..<next)
                    return sentence
                }
            }
            index = next
        }
        return nil
    }

    /// Tells if the character at `index` is the last character of a sentence.
    /// An end mark that is the last character of the buffer is not decided yet: the next piece may follow it.
    private func endsSentence(at index: String.Index) -> Bool {
        let character = buffer[index]
        if character.isNewline || character == Self.arabicQuestionMark {
            return true
        }
        guard Self.endMarks.contains(character) else {
            return false
        }
        let next = buffer.index(after: index)
        guard next < buffer.endIndex, buffer[next].isWhitespace else {
            return false
        }
        return character != "." || !endsWithAbbreviation(at: index)
    }

    /// Tells if the word that ends with the `.` at `index` is one of the abbreviations.
    /// The word is the run of letters and dots before the `.`, so `(e.g.` counts as `e.g.`.
    private func endsWithAbbreviation(at index: String.Index) -> Bool {
        var start = index
        while start > buffer.startIndex {
            let previous = buffer.index(before: start)
            guard buffer[previous].isLetter || buffer[previous] == "." else {
                break
            }
            start = previous
        }
        return Self.abbreviations.contains(buffer[start...index].lowercased())
    }

    /// The text without white space and line breaks at both ends.
    private static func trimmed(_ text: Substring) -> String {
        guard let first = text.firstIndex(where: { !$0.isWhitespace }),
              let last = text.lastIndex(where: { !$0.isWhitespace }) else {
            return ""
        }
        return String(text[first...last])
    }
}
