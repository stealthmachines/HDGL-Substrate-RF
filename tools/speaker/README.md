# An ark terminal built by ear

For someone with a computer and no internet, near a speaker.

1. Open `mother.html` on any computer that has a browser (or play
   `broadcast.wav` from anything). Press **Read it to them**.
2. The voice has them open a plain text editor and type one line of 603 letters,
   saved as `ark.html`.
3. They open it, click the word *click* and allow the microphone.
4. The tones start. In about two minutes the page has built the rest of itself.
   The title counts the parts; missed ones come round again.
5. Press **Talk to them**: both pages are now the same chat, by sound.

| file | what |
|---|---|
| `ark.html` | the dictated line: hears tones, checks each part, runs the result |
| `ark.js` | what the tones carry: the chat, sending and receiving |
| `make-broadcast.py` | makes `mother.html` and `broadcast.wav`; the tone code is described at its top |
| `mother.in.html` | the broadcaster page before the data goes in |

Plainly:

- It is not sealed. Anyone in earshot can listen, answer, or send their own
  code to a page that is still waiting for its first broadcast. After that, what
  it hears is only shown, never run.
- It is a chat between the two computers. It doesn't reach `hdgl://` by itself
  yet: the person at the online end passes words to the ark.
- It lights one rung of rfOS's tone ladder at a time (S2 to S6). rfOS's `say` and
  `hear` light several at once, so the two don't understand each other yet.
- Tested in Chrome with simulated echo and noise, not yet across a real room.

ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
