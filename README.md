# KandleOS

An opinionated reading system for jailbroken Kindles. Turn the Kindle on and KandleOS starts: Home, Library, the book, the lockscreen, Wi-Fi, settings and updates are all its own. Amazon's system stays on the Kindle, untouched, as the way back.

<p>
<img src="docs/images/home.png" width="24%" alt="Home: the book being read, and the next ones">
<img src="docs/images/library.png" width="24%" alt="Library: covers in their own shapes">
<img src="docs/images/explain.png" width="24%" alt="Explain, for a word in the book">
<img src="docs/images/lockscreen.png" width="24%" alt="Lockscreen: a candle that burns down as you read">
</p>

Version 0.5.2. In daily use on one Paperwhite 11 (firmware 5.19.2); nothing else has been tried.

> **At your own risk.** KandleOS writes one start-up file to the Kindle's system partition. It falls back to Amazon's system by itself when a start fails, but no fallback covers everything: read [what can go wrong](docs/SYSTEM-LAYER.md#failures) first. Not affiliated with or endorsed by Amazon or KOReader.

## What it does

- **Home and Library**: covers in their own shapes, search, filter, order.
- **Reading**: EPUB, PDF, MOBI, FB2, CBZ and more, through KOReader's engine. Contents, search, bookmarks, type settings per book, highlights and notes.
- **Lockscreen**: a candle that burns down as you read, the cover, a quote from your highlights, a photo, or plain.
- **AI on selected text** (optional, off with one switch): Explain, Translate, Ask. It can look things up in the pages you have read and on the web. Needs your own Claude API key.
- **Your phone is the keyboard**: books, photos and the AI key come from a page your phone opens by QR code.
- **Updates over Wi-Fi**, signed, with a way back to the release before.
- English interface; English and Mongolian keyboards.

Books with Amazon's DRM do not open. Not built yet: file transfer over USB inside KandleOS, a passcode, setting the clock, a low-battery warning. The whole list is in [CONCEPT.md](docs/CONCEPT.md).

## How it is built

KandleOS is a plugin for [KOReader](https://github.com/koreader/koreader) (`kandleos.koplugin`, Lua) that replaces everything you see, and a set of start-up scripts (`system/`) that start it in place of Amazon's interface, watch over it and hand back. Amazon's kernel and drivers stay underneath. KOReader is not changed and not in this repository: a pinned build is downloaded and checked.

| Folder | What is in it |
|---|---|
| `kandleos.koplugin/` | the app: screens, reader, lockscreen, AI, receiver, updater |
| `system/` | boot hook, supervisor, install and uninstall |
| `dev/` | emulator, scenarios, tests, packaging |
| `design/` | the drawings, and the scripts that make them |
| `docs/` | [concept](docs/CONCEPT.md), [plan](docs/PLAN.md), [system layer](docs/SYSTEM-LAYER.md), [developing](docs/DEVELOPING.md) |

## Installing

You need a Paperwhite 11 or 12 that is already jailbroken, runs firmware 5.16.3 or later and has Amazon's updates blocked, and a computer with Python 3 and `openssl`. KandleOS does not jailbreak anything. There is no ready-made package yet: you build your own, so that only you can update your Kindle.

1. `python3 dev/release.py keygen` makes your own signing key and puts its public half into the app. Do this first: the public key in this repository belongs to someone else. Keep a copy of the private key.
2. `python3 dev/package.py` names the KOReader build it needs. Put that file in `.dev/kindle/` and run it again.
3. Unpack `.dev/dist/kandleos-<version>.zip` and follow its `README.txt`: try it without changing the system, test the USB connection during start-up, start it once, and only then at every start.

To update later: Settings > Software update on the Kindle, then `dev/release.py pack` and `push` ([how](docs/DEVELOPING.md#sending-an-update)).

### Getting back to Amazon's system

- Settings > Restart or turn off > Restart into Amazon's system.
- Tap the screen in the first seconds of a start, when it offers Amazon's system.
- Put an empty file named `SAFE` in the `kandleos` folder to stay there.
- Stuck: hold the power button for 40 seconds, then tap when it starts.
- `sh /mnt/us/kandleos/uninstall.sh` removes KandleOS. Your books stay.

## Privacy

Nothing leaves the Kindle unless you use the AI or the phone page. With the AI, the selected text, a few sentences around it, the book's title and author, your question, and passages found in pages you have already read go to Anthropic with your own key; with web search on, the service also searches the web. The key stays on the Kindle in its own file, which a computer on the USB cable can read. The phone page is plain HTTP on your own network, open only while its screen is: use a network you trust.

## Developing

Everything runs in an emulator in Docker, with screenshots:

    docker pull --platform linux/arm64 debian:bookworm-slim
    python3 dev/run.py fetch
    python3 dev/run.py fixtures
    python3 dev/run.py test
    python3 dev/run.py shoot dev/scenarios/home.lua

More in [DEVELOPING.md](docs/DEVELOPING.md).

## Licence

[AGPL-3.0](LICENSE), as KOReader. The fonts, Piazzolla and Commissioner, are under the SIL Open Font License (`kandleos.koplugin/fonts`).
