/// One message of a server-sent events (SSE) stream.
public struct SSEMessage: Sendable, Equatable {
    /// The event name from the `event:` line. It is `message` when the stream gave no name.
    public let event: String
    /// The text of the `data:` lines, joined with a line feed. The parser does not decode it.
    /// The gateway sends a JSON object here, and the client decodes it.
    public let data: String

    public init(event: String, data: String) {
        self.event = event
        self.data = data
    }
}

/// Turns the bytes of an SSE stream into messages. The gateway sends its answer in this format.
/// The rules follow the WHATWG "Server-sent events" standard, in the parts that the gateway uses.
///
/// Call `feed(_:)` with each chunk of bytes, as they arrive. It returns the messages that the chunk completed.
/// A chunk can end anywhere: in the middle of a line, in the middle of a character, or between a CR and its LF.
/// Call `finish()` when the stream ends.
///
/// The rules:
/// - A line ends at LF (`\n`), CR LF (`\r\n`) or CR (`\r`).
/// - Each complete line is decoded as UTF-8. A byte that is not valid UTF-8 becomes U+FFFD.
/// - A line that starts with `:` is a comment and is ignored. The gateway uses comments as keep-alive lines.
/// - `field: value` sets a field. One space after the colon is dropped. A line without a colon is a field with an empty value.
/// - `event` sets the event name. `data` adds a line of data. Every other field, `id` and `retry` too, is ignored.
/// - An empty line ends the message. It is sent when at least one `data` line came, even an empty one.
///   Several `data` lines are joined with `\n`. An empty line without `data` sends nothing.
/// - The event name is `message` when none was set. After an empty line, the next message starts with no name and no data.
///
/// This parser does not remove a byte order mark (BOM) at the start of the stream. The gateway does not send one.
public struct SSEParser: Sendable {
    private static let lineFeed: UInt8 = 0x0A
    private static let carriageReturn: UInt8 = 0x0D
    private static let colon: UInt8 = 0x3A
    private static let space: UInt8 = 0x20
    private static let defaultEvent = "message"

    /// The bytes of the line that is not complete yet.
    private var line: [UInt8] = []
    /// True right after a CR. An LF that follows it belongs to the same line end, so it is skipped.
    private var skipLineFeed = false
    /// The event name of the message that is being built. Empty when no `event` line came.
    private var eventName = ""
    /// The `data` lines of the message that is being built.
    private var dataLines: [String] = []

    /// Creates a parser that waits for the first byte of a stream.
    public init() {}

    /// Adds the next bytes of the stream. Returns the messages that these bytes completed, in order.
    /// The result is empty while the bytes complete no message.
    public mutating func feed<S: Sequence>(_ bytes: S) -> [SSEMessage] where S.Element == UInt8 {
        var messages: [SSEMessage] = []
        for byte in bytes {
            if skipLineFeed {
                skipLineFeed = false
                if byte == Self.lineFeed {
                    continue
                }
            }
            switch byte {
            case Self.lineFeed:
                if let message = endLine() {
                    messages.append(message)
                }
            case Self.carriageReturn:
                skipLineFeed = true
                if let message = endLine() {
                    messages.append(message)
                }
            default:
                line.append(byte)
            }
        }
        return messages
    }

    /// Ends the stream. The result is always empty.
    ///
    /// The standard says that when a stream ends in the middle of a message, before its empty line,
    /// that message is not sent. So a half line, and a message that has no empty line after it, are dropped.
    /// The gateway ends every message with an empty line, so a message that is cut off means
    /// that the connection broke. The caller must decide what that means for the turn.
    ///
    /// The parser is empty after this call, so it can read the next stream.
    public mutating func finish() -> [SSEMessage] {
        self = SSEParser()
        return []
    }

    /// Handles the line in `line`, which is complete. Returns a message when the line was the empty line that ends one.
    private mutating func endLine() -> SSEMessage? {
        defer { line.removeAll(keepingCapacity: true) }
        guard !line.isEmpty else {
            return dispatch()
        }
        // `:` is plain ASCII, so it never is a part of a longer UTF-8 character. We can split at the byte.
        // A comment line has an empty field name. It falls into the `default` case below and is ignored.
        let colonIndex = line.firstIndex(of: Self.colon)
        let nameBytes = line[..<(colonIndex ?? line.endIndex)]
        var valueBytes = colonIndex.map { line[line.index(after: $0)...] } ?? []
        if valueBytes.first == Self.space {
            valueBytes = valueBytes.dropFirst()
        }
        let value = String(decoding: valueBytes, as: UTF8.self)
        switch String(decoding: nameBytes, as: UTF8.self) {
        case "event":
            eventName = value
        case "data":
            dataLines.append(value)
        default:
            break
        }
        return nil
    }

    /// Ends the message that is being built, and starts the next one.
    /// Returns nil when no `data` line came: then there is nothing to send.
    private mutating func dispatch() -> SSEMessage? {
        defer {
            eventName = ""
            dataLines.removeAll()
        }
        guard !dataLines.isEmpty else {
            return nil
        }
        return SSEMessage(
            event: eventName.isEmpty ? Self.defaultEvent : eventName,
            data: dataLines.joined(separator: "\n")
        )
    }
}
