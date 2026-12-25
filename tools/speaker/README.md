# From an ear and Notepad to rfOS

For someone with a computer, its microphone, and no internet. Each step makes the next.

| step | how it arrives | what it is |
|---|---|---|
| `ark.html` | read aloud from `TRANSCRIPT.txt`: 100 things to type | hears one tone a letter, and types it into itself |
| `ear.js` | by sound, about a minute | hears 11 tones at once; every sound says where it belongs and carries a check |
| `ark.js` | by sound, about 2 min | the ark page: type to each other by sound |
| `burn.cmd` | by sound, about 5 min | the small rfOS (`ember/`) and its stick writer, in one file |
| rfOS | by sound over a cable, about 5 min | the small one hears it, writes it over itself and starts it |

At the end with the sound, open `mother.html` in Chrome or Edge:

1. **The audio QR code** plays the three middle steps, round and round, first for
   48000 Hz sound cards and then for 44100 Hz ones. What a round misses, the next one brings.
2. **Talk to them** once their page says *ark*.
3. **The whole rfOS**, for the computer started from the stick, with a cable from
   these headphones to its microphone or line-in.

`burn`, on their side: put in a USB stick, then

- Windows: open `burn.cmd` and say yes to the administrator question. The browser may
  ask whether to keep the file first.
- Mac, Linux: `sudo sh burn.cmd`

It lists USB sticks only, and everything on the chosen one goes. The computer must
then start the old (BIOS) way.

Plainly:

- It is not sealed. Whoever makes the sound decides what the page runs, and anyone in
  earshot can listen or answer. After the ark page is up, sound can still hand it code
  and files.
- The chat is between the two computers. The online end does not pass it on to the ark
  by itself yet.
- rfOS as it arrives by sound is without the 80 MB Linux pack that `wifi` needs. That
  has to come on a stick.
- Tested: real Chrome with added echo and noise (heavy echo takes several rounds), one
  browser into another through a simulated cable, and an emulated computer hearing a
  simulated cable. `burn` against pretend sticks. Not yet: a real room, a real cable, a
  real stick, or a person typing the line.

To make it again: `make`, `sh ember/build.sh`, `python3 tools/speaker/make.py`.
`ark.html` is one line on purpose; if you change it, the transcript follows.

ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
