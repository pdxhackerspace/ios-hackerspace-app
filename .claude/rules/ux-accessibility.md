# UX and accessibility

Many members have ADHD, ASD or both. These are requirements, not preferences.

## Focus
- One purpose and at most one prominent action per screen.
- The most important thing is first, in plain words. Status before detail.
- At most five tabs. No hamburger menus, nested tab bars or carousels.
- Summary first, detail on tap.

## Predictability
- Same thing, same look, same place. Use the components in `SpaceUI`; add one only when none fits.
- Standard iOS navigation and controls. A gesture is never the only way to do something.
- Nothing moves on its own: no auto-advance, no autoplay, no layout shift when data arrives.
- Every action confirms its result in place. Destructive and remote actions ask first.

## Low sensory load
- No decorative animation. Respect Reduce Motion, Reduce Transparency, Increase Contrast, Dark Mode.
- Colour is never the only signal: pair it with an icon and a word.
- One accent colour, from the brand. Semantic colours for status only.
- No badges or counters except for things the member must act on.
- No sounds or haptics except for a notification the member chose.

## Readable
- System font and Dynamic Type to the largest accessibility size. Never truncate meaning.
- Left-aligned, generous spacing, 44pt minimum touch targets.
- Literal language. No idioms, jokes, or "Oops". Say what happened and what to do next.
- Exact dates and times, with a relative word only as an addition: "Tomorrow, Thursday 7 January, 6:30 PM".
- Buttons are verbs that say what they do: "Claim this print", not "OK".

## Attention and anxiety
- No streaks, nudges, urgency or guilt. State a deadline once, with its date.
- Billing problems: neutral wording and the next step. No alarm colour unless action is needed today.
- No time limits. Never lose what someone typed.
- Loading keeps existing content on screen. Errors keep it too, and always offer a retry.
- Empty states say what would be here and why it is not.

## Floor
- WCAG 2.2 AA contrast. VoiceOver labels and sensible order. Voice Control and Switch Control work.
- Both orientations, and iPad split view.

## Pull request checklist (UI changes)
- [ ] One purpose, at most one prominent action
- [ ] Checked at the largest Dynamic Type size, in Dark Mode, and with VoiceOver
- [ ] Nothing moves by itself; nothing jumps when data loads
- [ ] No meaning carried by colour alone
- [ ] Loading, empty, error and offline states all read clearly
- [ ] Wording is literal, neutral, and says what happens next

## Traps we have already hit
- `.secondary` text is below 4.5:1. Use `.quiet`, and `TitledSection` for section titles and footnotes.
- In an asset catalog, write colour components with decimals. `"1"` means 1 of 255.
- Look at the screenshots, not only at the test result: a test can tap a button nobody can see.
- Read every footnote and label on screen after a bulk edit. Ours once ended up on the wrong sections.
- A placeholder is not a label. Use `LabeledField`, so the question stays visible after typing.
- White text on the accent colour fails in Dark Mode, where the accent is light. Use `PrimaryButton`.
- The accent colour in the build settings is not enough: iOS 26 showed system blue. The app sets `.tint` itself.
