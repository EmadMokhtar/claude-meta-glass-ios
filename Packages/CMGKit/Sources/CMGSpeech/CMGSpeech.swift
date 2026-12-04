// CMGSpeech: the transcriber (speech to text), the speaker (text to speech), the speech
// recognition permission and the list of recognition languages.
// The sentence chunker is in CMGCore (ADR 0018). The transcriber reads the input tap of the
// shared audio engine in CMGAudio (ADR 0024).
//
// See "Speech to text" and "Text to speech" in docs/PLAN.md.
//
// Import rule: only CMGAudio and CMGSpeech may import Apple's audio and speech
// frameworks (AVFoundation, AVFAudio, Speech).
