# 0041. Only a media command that is always a press starts a question

- Date: 2026-12-19
- Status: Accepted
- Supersedes [0038](0038-media-button-trigger-only-while-armed.md)

## Context

[ADR 0038](0038-media-button-trigger-only-while-armed.md) counts each of three media commands as one press: the play/pause button, "play" and
"pause". The review of pull request 3 found a risk in this. Many headsets notice when the user takes them off or puts them on, and then send
"pause" or "play" by themselves. A [retailer](https://www.framesdirect.com/knowledge-center/ai-glasses-faqs) writes that the glasses do this too. We found no page of Meta that confirms it.

With armed mode on, such a command would start a question with no tap. The app would record what people nearby say and send it to the
gateway. During an answer, the same command would count as an interruption of the user.

The command alone does not tell a tap from taking the glasses off. Only a test with the glasses shows what they send.

## Decision

These rules of ADR 0038 stay:

1. The trigger works only while the switch for armed mode is on. It also shows the app as "Now Playing".
2. It follows the switch and not the state of armed mode, so that the app can take the audio back after a phone call.
3. The Home screen shows the last trigger and where it came from.

This rule is new:

4. Only the play/pause button (`togglePlayPauseCommand`) counts as a press. "Play" and "pause" do nothing in every state. The app still
   watches them, and the Home screen names them and says that they were ignored.

## Consequences

- Nothing that the glasses send by themselves with "play" or "pause" starts to record.
- The cost: a tap that arrives as "play" or "pause" does nothing until the hardware check shows that it is safe. Then the App Intent
  ([ADR 0037](0037-app-intent-background-or-foreground.md)) is the trigger for a locked phone.
- The play button of "Claude Meta Glass" on the lock screen can send "play" or "pause" too. Then it does nothing.
- **VERIFY** on the glasses (steps 10 and 11 of the Milestone 4 check): what arrives for a tap, for taking them off, and for putting them on?
  - A tap sends the play/pause button: nothing needs to change.
  - A tap sends "pause", and taking them off sends nothing: a new ADR can accept "pause".
  - Both send the same command: the app cannot tell them apart. The trigger then goes away, or the user turns off the wear detection of the
    glasses and a switch in our Settings allows it.
- We did not choose these alternatives:
  - Ignore a command that comes close to a route change. Taking the glasses off without folding them may not change the route.
  - Accept "play" and "pause" until the check shows a problem. The problem would be a recording that nobody asked for.
  - Do not watch "play" and "pause" at all. The hardware check could then not tell a tap that arrived from a tap that did not.
