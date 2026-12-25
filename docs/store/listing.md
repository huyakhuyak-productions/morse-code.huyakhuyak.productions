# App Store listing

Paste into App Store Connect. Limits: subtitle 30, promotional text 170, keywords 100 characters.

## Name

Morse Lamp: Learn Morse Code

"Morse Lamp" alone is taken on the App Store. The name on the phone stays "Morse Lamp". App Store Connect id 6824568488.

## Subtitle

Key it, hear it, unlock it

## Promotional text

Key a letter, hear it back, and watch the alphabet unlock one character at a time. A daily goal, a streak, and one optional reminder keep you coming back.

## Description

Morse Lamp teaches you Morse code in the minutes you would otherwise spend scrolling. No course, no schedule: open it, key a few letters, close it. Progress lives on your phone and shows itself only when you look.

Two drills. In keying, the app shows a character and you tap it out on one big paddle: a short press is a dit, a long one a dah. It learns your rhythm from your first presses and shows exactly what it heard. In listening, a 600 Hz tone and a blinking lamp play a pattern and you name the character, from a short row of candidates at first and from a full keyboard once you know ten.

The alphabet arrives Koch-style. You start with K and M, drill only what you have unlocked, and when your set is solid the next character is revealed as a sound before you see its shape. All 26 letters and 10 digits, digits mixed in along the way. Weak characters come up more often, quietly. An optional strict timing mode also checks your dah length and gaps.

A daily goal keeps it going: 15, 30 or 60 correct answers a day, and a streak that counts the days you made it. If you want one, a single reminder and a Lock Screen count appear at the hour you choose, and only on days the goal is still open.

No accounts, no tracking, no ads. The reminder is off until you turn it on and is scheduled by the phone itself. The app never connects to the internet and works entirely offline. Sound is optional: the lamp and haptics carry the signal when the volume is down.

## Keywords

morse,morse code,learn morse,koch,cw,telegraph,ham radio,dits,dahs,trainer

## URLs

- Support URL: https://morse-code.huyakhuyak.productions/support
- Privacy policy URL: https://morse-code.huyakhuyak.productions/privacy
- Marketing URL: https://morse-code.huyakhuyak.productions

## Settings

- Category: Education. Secondary: none.
- Age rating: every questionnaire answer "None" (4+).
- App Privacy: Data Not Collected.
- Price: free, all territories.
- Copyright: 2026 Mykola Solodukha.
- Screenshots: `docs/store/screenshots/1-keying.png` to `5-settings.png` (6.3", 1206 x 2622: the size App Store Connect requires; it scales them to the other iPhones), in that order.

## Review notes

App Review asked for these six answers on 2026-10-31 (Guideline 2.1, Information Needed) and wants
them kept in App Review Information > Notes. The attachment there is the screen recording made with
`MorseLampUITests/DemoRecordingUITests.swift`.

```text
1. Screen recording attached. It starts at launch and shows keying, listening and Settings. The app has no accounts, no user content and no paid features.

2. Morse Lamp teaches Morse code in short sessions. It's for ham radio operators and anyone else who wants to learn Morse. You start with two letters and unlock more as you get them right, up to all letters and digits. You key letters on a big paddle, or hear a tone, watch a lamp and name the letter.

3. No setup or login. Open the app and tap Key or Listen.

4. No external services. The app never goes online and keeps all progress on the device.

5. No regional differences. It works the same everywhere.

6. Not a regulated industry and no third-party material. Morse code is a public standard, and all art, sound and code are mine.
```


### Added for 1.1

Append this to the notes when 1.1 is submitted:

```text
New in 1.1: a daily goal with a streak, an optional daily reminder and a Live Activity. The reminder is off by default; the app asks for notification permission only after the user turns it on or accepts the in-app offer. Reminders are local notifications scheduled on the device. The Live Activity is started and updated on the device with ActivityKit; the app has no push entitlement and no server. To see it: Settings > Daily reminder on, allow notifications, set "Remind at" to a few minutes ahead, lock the phone.
```

### What's New in 1.1.1

```text
Fixes for fast fingers.

Keying a long run of dots and dashes no longer pushes the back button and the key off the screen.

A drill opened in a hurry, or tapped twice, keeps its sound.

Home fits the iPhone SE.
```

### What's New in 1.2

```text
Two new choices in Settings, under Keying.

Key position: keep the key at the bottom of the screen, or raise it to where your thumb rests.

Previous letter: above the letter to key, see the letter that is one dot or dash shorter. W above P, E above A.

New letters now unlock at the Relaxed pace. If you were on Standard, you have been moved to Relaxed; change it under Unlock pace.

Fixes for fast fingers: a long run of dots and dashes no longer pushes the key off the screen, a drill opened in a hurry keeps its sound, and Home fits the iPhone SE.
```

1.1.1 (build 6) was taken out of review on 2026-12-25 before Apple looked at it and never shipped
on its own: its version record became 1.2 with build 9, submitted the same night, which is why
the 1.2 text carries the 1.1.1 fixes.

## Submission

Version 1.0 with build 4 was submitted for App Review on 2026-10-21 with automatic release on
approval; everything above was entered that day. App Review held it on 2026-10-31 for more
information; the reply with the recording went in on 2026-11-13 and put it back in review. Apple approved it the same night (Ready for Distribution), and `GET_APP`
in `web/src/lib/site.ts` now points at the App Store page. The Digital Services Act declaration (Business > Agreements)
is "not a trader", made the same day; it covers the whole developer account and has to change to
trader, with a verified address, phone and email, before any paid app or in-app purchase.
