# Notifications

- Everything is off until the member turns it on, per category. Ask for system permission only at
  that moment, never at launch.
- Each category says plainly what it sends and how often. One switch turns everything off.
- Send only what the member asked for or must act on. No marketing, nudges or "we miss you".
- One notification per thing. A change replaces the earlier one (stable identifiers).
- Title says what; body says when, where, and what to do. Literal, no exclamation marks.
- No personal or billing detail in the text: it can show on a locked screen.
- Default interruption level is `active`. Never `timeSensitive` or `critical`.
- Tapping opens the thing it is about.
- Local first. Push comes only from the hub service (`push` capability), which applies the member's
  existing opt-outs. No other backend sends push.
