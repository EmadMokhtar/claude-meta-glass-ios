import CMGGateway
import Testing

struct SSEParserTests {
    /// The bytes of a text, as the network delivers them.
    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    // MARK: The contract

    /// The `text/event-stream` example of `POST /v1/turns` in the gateway's `api/openapi.yaml`, copied as is.
    /// The YAML block keeps only one line feed at its end. The gateway ends every event, also the last one,
    /// with an empty line (`internal/sse/sse.go`). So the text here ends with that empty line.
    private let contractExample = """
    event: turn
    data: {"turn_id":"turn_W5S6WRCOTFDTVO3EOZSS7PWOIS"}

    event: delta
    data: {"text":"Hello"}

    event: delta
    data: {"text":" there."}

    event: done
    data: {"stop_reason":"end_turn","usage":{"input_tokens":42,"output_tokens":7},"timing_ms":{"first_token":304,"total":1521}}


    """

    @Test func theContractExampleGivesFourMessages() {
        var parser = SSEParser()
        let messages = parser.feed(bytes(contractExample))
        #expect(messages == [
            SSEMessage(event: "turn", data: #"{"turn_id":"turn_W5S6WRCOTFDTVO3EOZSS7PWOIS"}"#),
            SSEMessage(event: "delta", data: #"{"text":"Hello"}"#),
            SSEMessage(event: "delta", data: #"{"text":" there."}"#),
            SSEMessage(
                event: "done",
                data: #"{"stop_reason":"end_turn","usage":{"input_tokens":42,"output_tokens":7},"timing_ms":{"first_token":304,"total":1521}}"#
            ),
        ])
        #expect(parser.finish().isEmpty)
    }

    @Test func theContractExampleGivesTheSameMessagesWhenFedOneByteAtATime() {
        var parser = SSEParser()
        var messages: [SSEMessage] = []
        for byte in bytes(contractExample) {
            messages += parser.feed(CollectionOfOne(byte))
        }
        var whole = SSEParser()
        #expect(messages == whole.feed(bytes(contractExample)))
        #expect(messages.count == 4)
    }

    // MARK: Chunks

    @Test func anEventSplitInTheMiddleOfDataComesOutWhenItIsComplete() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("event: delta\ndata: {\"te")).isEmpty)
        #expect(parser.feed(bytes("xt\":\"Hi\"}\n\n")) == [SSEMessage(event: "delta", data: #"{"text":"Hi"}"#)])
    }

    @Test func aCharacterSplitBetweenItsTwoBytesIsDecodedWhole() {
        // "é" is the two bytes 0xC3 0xA9 in UTF-8.
        var parser = SSEParser()
        #expect(parser.feed(bytes("data: caf") + [0xC3]).isEmpty)
        let messages = parser.feed([0xA9] + bytes("\n\n"))
        #expect(messages == [SSEMessage(event: "message", data: "café")])
        #expect(messages.first?.data.unicodeScalars.count == 4)
    }

    @Test func aCrLfSplitBetweenTwoChunksIsOneLineEnd() {
        // If the LF were a second line end, it would be an empty line and would dispatch "a" too early.
        var parser = SSEParser()
        #expect(parser.feed(bytes("data: a\r")).isEmpty)
        #expect(parser.feed(bytes("\ndata: b\r\n\r\n")) == [SSEMessage(event: "message", data: "a\nb")])
    }

    // MARK: Fields

    @Test func twoDataLinesAreJoinedWithALineFeed() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("data: a\ndata: b\n\n")) == [SSEMessage(event: "message", data: "a\nb")])
    }

    @Test func aDataLineWithNoTextCountsAsAnEmptyLine() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("data: a\ndata:\ndata: b\n\n")) == [SSEMessage(event: "message", data: "a\n\nb")])
    }

    @Test func aSingleEmptyDataLineStillDispatchesAnEmptyMessage() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("data\n\n")) == [SSEMessage(event: "message", data: "")])
        #expect(parser.feed(bytes("data:\n\n")) == [SSEMessage(event: "message", data: "")])
    }

    @Test func theEventNameDefaultsToMessage() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("data: x\n\n")) == [SSEMessage(event: "message", data: "x")])
        #expect(parser.feed(bytes("event:\ndata: y\n\n")) == [SSEMessage(event: "message", data: "y")])
    }

    @Test func theEventNameDoesNotLeakIntoTheNextMessage() {
        var parser = SSEParser()
        let messages = parser.feed(bytes("event: delta\ndata: a\n\ndata: b\n\n"))
        #expect(messages == [
            SSEMessage(event: "delta", data: "a"),
            SSEMessage(event: "message", data: "b"),
        ])
    }

    @Test func anUnknownEventNameIsPassedThroughAsIs() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("event: Surprise-2\ndata: {}\n\n")) == [SSEMessage(event: "Surprise-2", data: "{}")])
    }

    @Test func onlyOneLeadingSpaceIsDropped() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("data:  two spaces\n\n")) == [SSEMessage(event: "message", data: " two spaces")])
        #expect(parser.feed(bytes("data:no space\n\n")) == [SSEMessage(event: "message", data: "no space")])
    }

    @Test func aColonInsideTheValueIsKept() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("data: a: b\n\n")) == [SSEMessage(event: "message", data: "a: b")])
    }

    @Test func unknownFieldsAreIgnored() {
        var parser = SSEParser()
        let messages = parser.feed(bytes("id: 7\nretry: 100\nflavor: spicy\nevent: delta\ndata: a\n\n"))
        #expect(messages == [SSEMessage(event: "delta", data: "a")])
    }

    // MARK: Comments and empty lines

    @Test func aCommentLineGivesNothing() {
        var parser = SSEParser()
        #expect(parser.feed(bytes(": keep-alive\n\n")).isEmpty)
    }

    @Test func aCommentLineInTheMiddleOfAnEventChangesNothing() {
        var parser = SSEParser()
        let messages = parser.feed(bytes("event: delta\n: keep-alive\ndata: a\n\n"))
        #expect(messages == [SSEMessage(event: "delta", data: "a")])
    }

    @Test func anEmptyLineWithoutDataGivesNothing() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("\n\n\n")).isEmpty)
    }

    @Test func anEventNameWithoutDataDoesNotCarryToTheNextMessage() {
        // The spec clears the event name at every empty line, even when there is no data to send.
        var parser = SSEParser()
        let messages = parser.feed(bytes("event: delta\n\ndata: a\n\n"))
        #expect(messages == [SSEMessage(event: "message", data: "a")])
    }

    // MARK: Line ends

    @Test func crLfLineEndsWork() {
        var parser = SSEParser()
        let messages = parser.feed(bytes("event: delta\r\ndata: a\r\n\r\nevent: done\r\ndata: b\r\n\r\n"))
        #expect(messages == [
            SSEMessage(event: "delta", data: "a"),
            SSEMessage(event: "done", data: "b"),
        ])
    }

    @Test func crAloneIsALineEnd() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("event: delta\rdata: a\r\r")) == [SSEMessage(event: "delta", data: "a")])
    }

    @Test func mixedLineEndsWork() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("event: delta\ndata: a\r\ndata: b\r\r")) == [SSEMessage(event: "delta", data: "a\nb")])
    }

    // MARK: End of stream

    @Test func finishDropsAnEventThatHasNoEmptyLineAfterIt() {
        // WHATWG rule: when the stream ends in the middle of an event, the event is not dispatched.
        var parser = SSEParser()
        #expect(parser.feed(bytes("event: delta\ndata: a\n")).isEmpty)
        #expect(parser.finish().isEmpty)
    }

    @Test func finishDropsALastLineWithoutALineEnd() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("data: a\n\ndata: b")) == [SSEMessage(event: "message", data: "a")])
        #expect(parser.finish().isEmpty)
    }

    @Test func finishLeavesNoStateForTheNextStream() {
        var parser = SSEParser()
        _ = parser.feed(bytes("event: delta\ndata: stale"))
        _ = parser.finish()
        // The old event name, data and half line must not come back in the next stream.
        #expect(parser.feed(bytes("\n")).isEmpty)
        #expect(parser.feed(bytes("data: fresh\n\n")) == [SSEMessage(event: "message", data: "fresh")])
    }

    @Test func finishAfterACompleteStreamGivesNothing() {
        var parser = SSEParser()
        #expect(parser.feed(bytes("data: a\n\n")).count == 1)
        #expect(parser.finish().isEmpty)
    }

    // MARK: Bad bytes

    @Test func aBrokenByteSequenceBecomesTheReplacementCharacterAndParsingGoesOn() {
        var parser = SSEParser()
        let messages = parser.feed(bytes("data: a") + [0xFF] + bytes("b\n\ndata: next\n\n"))
        #expect(messages == [
            SSEMessage(event: "message", data: "a\u{FFFD}b"),
            SSEMessage(event: "message", data: "next"),
        ])
    }
}
