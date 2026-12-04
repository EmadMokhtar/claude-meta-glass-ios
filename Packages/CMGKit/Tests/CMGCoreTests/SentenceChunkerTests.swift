import CMGCore
import Testing

struct SentenceChunkerTests {
    // MARK: Examples from the plan

    @Test func twoSentencesInOnePieceComeOutInOrder() {
        var chunker = SentenceChunker()
        let fromAppend = chunker.append("Hello there. How are you today?")
        let fromFinish = chunker.finish()
        #expect(fromAppend + fromFinish == ["Hello there.", "How are you today?"])
    }

    @Test func aSentenceIsReadyWhenItIsFollowedByWhiteSpace() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Hello there. How are you today?") == ["Hello there."])
        #expect(chunker.finish() == ["How are you today?"])
    }

    @Test func aDotInsideANumberDoesNotEndTheSentence() {
        var chunker = SentenceChunker()
        let sentences = chunker.append("It costs 3.5 euros. Pay now please.")
        #expect(sentences.first == "It costs 3.5 euros.")
        #expect(chunker.finish() == ["Pay now please."])
    }

    @Test func anAbbreviationDoesNotEndTheSentence() {
        var chunker = SentenceChunker()
        let sentences = chunker.append("Use a tool, e.g. a hammer, for this job. Then rest.")
        #expect(sentences.first == "Use a tool, e.g. a hammer, for this job.")
        #expect(chunker.finish() == ["Then rest."])
    }

    @Test func aShortSentenceJoinsTheNextOne() {
        var chunker = SentenceChunker()
        let fromAppend = chunker.append("Hi. Hello there, friend.")
        let fromFinish = chunker.finish()
        #expect(fromAppend + fromFinish == ["Hi. Hello there, friend."])
    }

    @Test func aSentenceSplitOverTwoPiecesIsReadyWhenTheSecondPieceCompletesIt() {
        var chunker = SentenceChunker()
        #expect(chunker.append("The answer is") == [])
        #expect(chunker.append(" 42. Next") == ["The answer is 42."])
    }

    @Test func theArabicQuestionMarkEndsTheSentence() {
        var chunker = SentenceChunker()
        #expect(chunker.append("هل أنت بخير؟ نعم") == ["هل أنت بخير؟"])
        #expect(chunker.finish() == ["نعم"])
    }

    @Test func aLongTextWithNoEndMarkComesOutOnlyWhenTheStreamEnds() {
        let text = String(repeating: "abcd ", count: 79) + "abcde"
        #expect(text.count == 400)
        var chunker = SentenceChunker()
        #expect(chunker.append(text) == [])
        #expect(chunker.finish() == [text])
    }

    @Test func markdownMarksAreRemoved() {
        var chunker = SentenceChunker()
        #expect(chunker.append("**Bold** and `code` here, okay.") == [])
        #expect(chunker.finish() == ["Bold and code here, okay."])
    }

    @Test func aLineBreakEndsTheSentence() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Line one is here\nLine two") == ["Line one is here"])
        #expect(chunker.finish() == ["Line two"])
    }

    // MARK: End marks

    @Test func aQuestionMarkEndsTheSentence() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Can you hear me now? Yes") == ["Can you hear me now?"])
    }

    @Test func anExclamationMarkEndsTheSentence() {
        var chunker = SentenceChunker()
        #expect(chunker.append("That is great news! Thanks") == ["That is great news!"])
    }

    @Test func twoEndMarksInARowEndTheSentenceAfterTheLastOne() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Are you really sure?! Yes") == ["Are you really sure?!"])
    }

    @Test func anEndMarkAtTheEndOfThePieceWaitsForTheNextPiece() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Hello there.") == [])
        #expect(chunker.append(" How") == ["Hello there."])
    }

    @Test func aNumberSplitOverTwoPiecesStaysWhole() {
        var chunker = SentenceChunker()
        #expect(chunker.append("It costs 3.") == [])
        #expect(chunker.append("5 euros. Pay") == ["It costs 3.5 euros."])
    }

    @Test func aLineBreakEndsTheSentenceWithoutAnEndMark() {
        var chunker = SentenceChunker()
        #expect(chunker.append("First line of the list\nSecond line of the list\n") == ["First line of the list", "Second line of the list"])
    }

    @Test func aWindowsLineBreakEndsTheSentenceOnce() {
        var chunker = SentenceChunker()
        #expect(chunker.append("First line of the list\r\nSecond") == ["First line of the list"])
        #expect(chunker.finish() == ["Second"])
    }

    @Test func blankLinesProduceNoSentence() {
        var chunker = SentenceChunker()
        #expect(chunker.append("\n\n   \n") == [])
        #expect(chunker.finish() == [])
    }

    // MARK: Abbreviations

    @Test(arguments: ["e.g.", "i.e.", "etc.", "Mr.", "Mrs.", "Ms.", "Dr.", "vs."])
    func eachListedAbbreviationKeepsTheSentenceOpen(abbreviation: String) {
        var chunker = SentenceChunker()
        let text = "Ask about \(abbreviation) Smith before you go. Then rest."
        #expect(chunker.append(text) == ["Ask about \(abbreviation) Smith before you go."])
    }

    @Test func abbreviationsMatchInAnyCase() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Ask DR. Jones about the trip. Then") == ["Ask DR. Jones about the trip."])
    }

    @Test func aWordThatOnlyEndsLikeAnAbbreviationStillEndsTheSentence() {
        var chunker = SentenceChunker()
        #expect(chunker.append("We agreed to the terms. Then we left") == ["We agreed to the terms."])
    }

    @Test func anAbbreviationInBracketsKeepsTheSentenceOpen() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Pick a tool (e.g. a hammer) to start. Then") == ["Pick a tool (e.g. a hammer) to start."])
    }

    // MARK: Minimum length

    @Test func aSentenceOfElevenCharactersWaitsForTheNextOne() {
        var chunker = SentenceChunker()
        #expect("Hello ther.".count == 11)
        #expect(chunker.append("Hello ther. Now") == [])
        #expect(chunker.append(" go on.") == [])
        #expect(chunker.finish() == ["Hello ther. Now go on."])
    }

    @Test func aShortSentenceJoinsTheNextOneOnceThatIsComplete() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Yes. It works well. More") == ["Yes. It works well."])
    }

    @Test func theMinimumLengthCanBeChanged() {
        var chunker = SentenceChunker(minimumLength: 3)
        #expect(chunker.append("Hi. Hello there. More") == ["Hi.", "Hello there."])
    }

    @Test func aMinimumLengthOfZeroStillNeverGivesAnEmptySentence() {
        var chunker = SentenceChunker(minimumLength: 0)
        #expect(chunker.append("\n\nOk.\n \nGo on. ") == ["Ok.", "Go on."])
        #expect(chunker.finish() == [])
    }

    // MARK: Cleaning

    @Test func markdownMarksAreRemovedBeforeTheEndMarkIsChecked() {
        var chunker = SentenceChunker()
        #expect(chunker.append("**This is done.** Next one") == ["This is done."])
    }

    @Test func markdownMarksSplitOverPiecesAreRemoved() {
        var chunker = SentenceChunker()
        #expect(chunker.append("A *") == [])
        #expect(chunker.append("*bold** word, `ok`. Then") == ["A bold word, ok."])
    }

    @Test func aHeadingKeepsOnlyItsWords() {
        var chunker = SentenceChunker()
        #expect(chunker.append("## A heading for the answer\nThe body follows") == ["A heading for the answer"])
        #expect(chunker.finish() == ["The body follows"])
    }

    @Test func sentencesHaveNoWhiteSpaceAtEitherEnd() {
        var chunker = SentenceChunker()
        #expect(chunker.append("   Hello there.   Second sentence here.  ") == ["Hello there.", "Second sentence here."])
        #expect(chunker.finish() == [])
    }

    // MARK: finish

    @Test func finishWithNothingLeftGivesNoSentence() {
        var chunker = SentenceChunker()
        #expect(chunker.finish() == [])
    }

    @Test func finishDropsTextThatIsOnlyWhiteSpaceAndMarkdownMarks() {
        var chunker = SentenceChunker()
        #expect(chunker.append("  **  \n ``` ") == [])
        #expect(chunker.finish() == [])
    }

    @Test func finishGivesTheShortRestEvenWhenItIsShorterThanTheMinimum() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Yes") == [])
        #expect(chunker.finish() == ["Yes"])
    }

    @Test func finishGivesShortSentencesJoinedAsOne() {
        var chunker = SentenceChunker()
        #expect(chunker.append("Yes. No.") == [])
        #expect(chunker.finish() == ["Yes. No."])
    }

    @Test func theChunkerCanBeUsedAgainAfterFinish() {
        var chunker = SentenceChunker()
        #expect(chunker.append("The first turn ends here") == [])
        #expect(chunker.finish() == ["The first turn ends here"])
        #expect(chunker.append("Second turn. Starts clean") == ["Second turn."])
        #expect(chunker.finish() == ["Starts clean"])
    }

    // MARK: Streaming

    @Test func theSentencesDoNotDependOnHowTheTextIsCutIntoPieces() {
        let text = "Hello there. It costs 3.5 euros, e.g. a coffee! Ok? **Done** now.\nLine two is here\r\nهل أنت بخير؟ نعم، شكرا. The end"

        var whole = SentenceChunker()
        let expected = whole.append(text) + whole.finish()

        var singleCharacters = SentenceChunker()
        var actual: [String] = []
        for character in text {
            actual += singleCharacters.append(String(character))
        }
        actual += singleCharacters.finish()

        #expect(!expected.isEmpty)
        #expect(actual == expected)
    }
}
