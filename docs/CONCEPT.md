# KandleOS

An operating system for jailbroken Kindles, made for the AI era. In full mode the Kindle starts with it: sleep, wake, Wi-Fi, updates and the lockscreen are all KandleOS, and Amazon's interface never appears unless you ask for it. In app mode it is opened from Amazon's library when you want it, and closing it leads back there.

It is built the way Omarchy is built on Arch: Amazon's kernel and hardware drivers stay underneath, KOReader's engine renders the books, and everything you see and touch is ours.

## Principles

1. **The book comes first.** Every screen leads back to the page in one tap. No store, no ads, no dashboards.
2. **One obvious way.** Each task has one place. If a setting needs a paragraph to explain, we choose the value ourselves.
3. **Still by default.** E-ink rewards stillness: no animation, spinners, inertia or badges. Lists turn pages; they do not scroll.
4. **One theme restyles everything.** Home, reader, sheets and lockscreen change together from a single theme file.
5. **Your phone is the keyboard.** Anything long (books, API keys, lockscreen photos) comes from a page your phone opens by QR code.
6. **It is the system, and there is always a way back.** KandleOS starts at boot like any OS. If it fails to start, the Kindle falls back to Amazon's system by itself. Removing KandleOS restores the Kindle as it was.

## Places

| Place | What it does |
|---|---|
| **Home** | Continue reading, where you stopped, then the next two books and what they are about |
| **Library** | Cover grid, a search bar you type into in place, filter and order, Add books |
| **Settings** | One list; a row opens its page. Restarting and turning off are one row |
| **Reader** | The page. A tap at its top or bottom edge shows the controls |
| **Quick panel** | Tap the status bar or swipe down from the top: light, warmth, Wi-Fi, Night, Sleep, Settings |
| **Add books** | QR code for the phone page |
| **Lockscreen** | What the Kindle shows while asleep |

Home and Library are tabs at the bottom. Nothing else is: Settings opens from the quick panel. A status bar at the top of both shows the date, the time, Wi-Fi and the battery.

## Signature: the candle

The default lockscreen is a candle whose height is what is left of the book. It burns down as you read. It is drawn once when the Kindle goes to sleep, so it costs no battery.

## Features

### Version 1
- Home, Library, Settings, Quick panel
- Reader controls: contents, search, bookmarks, type panel, page scrubber
- Lockscreen styles: **Candle**, **Cover**, **Quote** (from your own highlights), **Photo**, **Plain**; optional title, progress and "if found" line
- Four themes covering type, density and tone, including a dark one
- AI on selected text or a held word: **Explain**, **Translate**, **Ask**; follow-up questions; save the answer as a note. One switch in Settings turns all of it off
- AI provider: Claude. Any OpenAI-compatible service and a local model are not built yet
- Explain and Ask look things up when needed: in the pages already read, and on the web (a switch in Settings, on by default). The answer lists the pages or web pages it used; a web page opens on the phone by QR code
- A tap on a highlight with a note opens the note to read, with Edit, Remove and Close
- Phone page: send books, paste an AI key, choose a lockscreen photo
- Highlights and notes
- Starts at boot, restarts itself after a crash, falls back to Amazon's system if it cannot start
- System duties without Amazon's interface: sleep and wake, power button, Wi-Fi setup, time zone
- Install, update with rollback, uninstall, "Restart into Amazon's system"

### Not built yet
- First-run setup, USB file transfer, low-battery warning, passcode, setting the clock
- OPDS and calibre: KOReader has them, KandleOS has no way to them

### Coming soon
- **Books from anywhere**: books and other documents over a private connection (VPN), not only on the same Wi-Fi
- **Notes and highlights** of every book in one place, saved answers among them: read, organize, sync, export
- **Matter, Readwise and other services**: saved articles in, highlights out
- **Reading statistics**: KOReader keeps them already, KandleOS has no screen for them yet
- **More like this**: what to read next, from the reading history: the books you finished and the passages you marked
- **A newspaper on demand**: an issue on the topics you name, made when you ask for it
- The AI in these keeps to the rules below: only when asked, only with your key, and the Kindle says what is sent

### Later
- Recap ("where was I?")
- Shareable theme files, progress sync, Mac installer app

### Not doing
- Our own rendering engine; kernel or bootloader changes
- Jailbreaking, ad removal, DRM removal, a store
- Widget dashboards, layout editors, an app launcher

## AI rules

- Sent with each request: the selected text, a few sentences around it, the book's title and author, and with Ask the question and the earlier turns of the same sheet. To answer from the book, also short passages that a search of the pages already read found. Settings says so. Translate never searches.
- With web search on, the service may search the web with words it writes from the selection and the question.
- Keys stay on the device, in their own file, never in logs. The file is encrypted with a secret that is not on the USB drive, so a copy of that drive cannot be opened; someone with root access to the Kindle, or who changes KandleOS's own files, can still get it.
- HTTPS certificates and host names are always checked, and a failure stops the request. Plain HTTP is allowed only for a local model the reader set up, and for the phone page, which closes when you leave it. A key sent from the QR code's page is sealed with a secret that only the code carries; typed at the plain address it crosses the Wi-Fi as it is, and the screen asks for a trusted network. Sealing protects against listening, not against someone who can change the page.
- Nothing past the page on screen is sent: the search of the book stops where the screen ends. The service is told not to tell what happens later in the book, also not from what it finds on the web; that part is an instruction, not a guarantee.

## Honest limits

- Starting at boot adds one small file to the system partition. No Amazon file is changed. Amazon's boot logo still shows first. Details: docs/SYSTEM-LAYER.md.
- KOReader turns off Amazon's passcode and USB transfer while it runs. KandleOS has to provide its own; until it does, neither works.
- Kindles with lockscreen ads may not allow a custom lockscreen.
- Books bought from Amazon (DRM, KFX) do not open. Your own EPUB, PDF, MOBI, FB2, CBZ and similar files do.
