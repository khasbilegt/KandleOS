# Developing KandleOS

## Setting up

Needs Python 3.12 or newer, Docker with an arm64 Debian image, and an `openssl` that knows Ed25519 (for updates and
`system_test.py`). `ai_flow_test.py` also needs node, or osascript on a Mac.

    docker pull --platform linux/arm64 debian:bookworm-slim   # the tests themselves never pull
    dev/run.py fetch && dev/run.py fixtures && dev/run.py test

`package.py`, `release.py pack`, `update_test.py` and two cases of `system_test.py` need KOReader for the Kindle in
`.dev/kindle/`; `package.py` prints its address when it is missing, and checks its sha256.

## Commands

    dev/run.py fetch                       # pinned KOReader (linux-arm64) into .dev/koreader
    dev/run.py fixtures                    # test books into .dev/fixtures
    dev/run.py shoot dev/scenarios/home.lua [--out DIR] [--size 1264x1680] [--theme night]
                                           [--books "dune kubernetes" | all | empty] [--portable] [--keep]
                                           [--env K=V]
    dev/run.py test                        # dev/tests/*_spec.lua on the bundled luajit
    dev/system_test.py                     # boot scripts against stub commands
    dev/session_test.py                    # the real app under the real supervisor
    dev/receive_test.py                    # HTTP requests against kandle/receive alone, stub iptables
    dev/add_books_test.py                  # send books to the real app: Library, open, server stopped
    dev/ai_test.py                         # kandle/ai against a TLS stand-in for the service
    dev/ai_flow_test.py                    # a key from the phone, then Explain, Translate, Ask, searches over a book
    dev/releases_test.py                   # Updates from a stand-in for GitHub: look, notes, download, install
    dev/update_test.py                     # Software update: package, screen, install, switch, fall back
    dev/package.py                         # .dev/dist/kandleos-<version>.zip for the Kindle
    dev/release.py keygen | pack | push    # signed updates over Wi-Fi, see "Sending an update"
    .dev/venv/bin/python -B dev/tools/compare.py SHOT design/png/Home.png OUT.png

Screenshots, `koreader.log` and `result.txt` land in `.dev/shots/<scenario>/`. Each run has its own
home and its own container, so runs can be parallel; give parallel runs of one scenario their own `--out`.
`--portable` mimics the Kindle layout (data directory ".", Emulator device) and copies KOReader per run.
The container has no network, except in `receive_test.py`, `add_books_test.py`, `update_test.py`, `ai_test.py` and
`ai_flow_test.py`, which run on Docker's default network (so they can reach out). The first three and `ai_flow_test.py`
publish one port on this computer's loopback; the two AI tests also reach a server listening there, and in their
containers the service's real name leads to the container itself. Docker never pulls (`--pull=never`): it uses the first arm64 Debian image already present, or `KANDLE_IMAGE`.

The venv is only for `compare.py` (Pillow) and `dev/tools/make_fonts.py` (fontTools):
`python3 -m venv .dev/venv && .dev/venv/bin/pip install fonttools pillow`.
`dev/tools/export_art.py` rewrites `icons/` and `art/` from `design/art.py` and `design/pictures.py`. `python3 -B design/build.py`
draws the boards ([design/SYSTEM.md](../design/SYSTEM.md)).

Scenarios in `dev/scenarios` (run them all before handing over):

| scenario | checks |
|---|---|
| mvp | the whole MVP under the supervisor: Home, Library, read, sleep, wake, progress, Settings, back to Amazon's system |
| library | Library grid and pager (`--books empty`, `dune`, `all`; also `--size 1264x1680`) |
| faults | a font that does not load, a sidecar with wrong types, sleep while a cover is made, a cover cache that cannot be written, a confirm sheet that cannot be built, input held after a screen changes |
| pp_library, pp_library_broken | the Library's choices, search, protected books, Cyrillic; files that fail to open |
| settings | portable layout: Settings rows, Restart or turn off, confirm sheets, themes, Sleep after |
| pp_ai_settings | the Theme page, Restart or turn off, Settings > AI, on and off, the two languages, Web search, the key screen and Remove key, in every theme and over a landscape book |
| pp_ai | Explain, Translate and Ask over a book against a stand-in for `kandle/ai`: every state, the sheet's place, what would be sent, cancel, notes, refreshes, the waiting lines, the pages and sources an answer used; `--env KANDLE_CASE=` place, talk, fail, wide, lookup, sources (or none, with `--timeout 900`); also `--theme night`, `large`, `modern` |
| pp_settings | Settings, Sleep after and the confirm sheets to compare with the drawings; the book page under each theme |
| pp_tabs | the four screens of the bottom tabs, to lay over `design/png` (Home, Library, LibrarySearch, Panel), and what a book is about on Home, also for details an earlier version read |
| pp_quick | the quick panel with a Kindle's ranges, time zone, Night, Settings, the swipe from the top, also over a book; the status bar each minute and when Wi-Fi or the charger comes or goes |
| pp_clock | time zone: nothing known, the list, every rule against tzdata, Amazon's two files and a file the C library refuses, Settings, the quick panel's prompt, also over a book |
| pp_wifi | Wi-Fi against stand-ins for lipc: on and off, the list, joining every kind of network, each failure, forgetting, slow and failing calls, the ways in; `--timeout 480` |
| pp_wifi_keep | what stays saved after a join that failed or was left, a radio wifid says is off, held input, the two password fields, off at sleep; `--timeout 300` |
| pp_ways | the ways through as one reader takes them: the Settings rows in order, a new network with its password, Add books with the real server at a new address, Send a photo, Software update at a new address, the quick panel to Wi-Fi and Time zone, a lipc that does not load; `--env KANDLEOS_SUPERVISED=1` |
| pp_lock | the lockscreen: the picker, every style, Night, no book, fallbacks, Send a photo and its way to Wi-Fi |
| pp_top | the bar over a book: its rule under the keys at every type size, titles of every length, taps on the edges of its keys; also `--theme night` |
| pp_page | the reading page: type per theme, foot, bookmark mark, preparing line, end of book, Night pictures, old and new book defaults; `--portable`, and `--env KANDLE_CASE=time` for open and page-turn times |
| pp_find | search and bookmarks over a book (EPUB, PDF, Mongolian) |
| pp_notes | highlight and note on words highlighted already, a tap where two highlights overlap, scrolling a long note while editing, closing with a finger in the corner, the same in a PDF |
| pp_select | the pill over a selection and a held word, highlight, note, the sheet of a note; `--env KANDLE_CASE=` flow or note |
| book_search | the search of the book for the AI: nothing past the screen in any view, EPUB, Mongolian, PDF; `--timeout 480` |
| pp_pages | selecting at the first try: marks at both ends, quotes, a finger beyond the line, then over the page's end by the first drag, a handle and a swipe, and back, after sleep, and at the end of the book; also `--theme night` and `--size 1264x1680` |
| pp_columns | selecting in a table of two columns and beside a large first letter: every line, by the first drag and by a handle; also `--size 1264x1680` |
| pp_pages_ai | Explain over a selection that goes over the page's end, after swipes on and back: nothing below the screen is sent or found, the sheet cuts no line, back on the page after Close, Save note and a page of the answer; also `--size 1264x1680` |
| pp_ends | correcting a selection: the handles by letters (EPUB) and words (PDF), the large words, swipes, holds, ends that cross, what a step refreshes, highlight and note of the corrected words; also `--theme night` and `--size 1264x1680` |
| pp_notices | every stock pop-up as strip or sheet, timeouts, taps, fallback to stock |
| pp_stock | nothing of KOReader's can be reached: injected gestures and events, the UIManager stack, links and footnotes, pictures, the password sheet, a damaged book, the keyboard, Night; `--env KANDLE_CASE=` book, links, windows, typing, night |
| pp_keyboard | our keyboard: every character, two layouts (English, Mongolian), a saved Russian choice, Shift, the black key's words, what a key press refreshes, stock keyboard should ours fail; `--env KANDLE_CASE=later`, paint or press |
| pp_day | a long reader's day by taps: Home, book, panel, controls, search, highlight, note, bookmark, sleep, Library, broken files, Settings, themes, other books, leaving; no stock window at any step |
| switch | Settings > Start-up and a restart at once, both ways; run by `dev/session_test.py` |
| lock_mvp | the lockscreen: no book, last read, open landscape book, long title, finished, stock fallback |
| system | the supervisor's side: beat, first tap, requests, Exit/Restart, failed starts; run each `--env KANDLE_CASE=` stock, exit, restart, page, tap, build, load |
| design | Home with the design's words, to compare |
| add_books | every state of Add books with stand-ins for Wi-Fi and the server, the server ending by itself, Back to Home, Library or Settings; also `--books empty`, `--theme night` and `--env KANDLEOS_SUPERVISED=1`; takes over two minutes, so `--timeout 300` |
| software_update | every state of Send from a computer with the real server and installer, two made-up slots and a test key |
| start_up | Start-up and app mode: the hook there or not, what is written, the tile in Amazon's library, the words for leaving |
| receive | the server inside the real KOReader, over loopback: books, photos, a sealed key |
| boot_pictures | draws the start-up pictures; copy them from its shots to `art/boot` |
| home, states, gallery, flow | Home, its states, widgets and reader hooks, Home-book-Home and suspend |
| errors, fallback, fallback_paint, safemode | a broken book, falling back to stock, safe mode |
| reader_controls | our controls over an EPUB and a PDF, supervised: the gestures that open them, scrub, bookmark, keys, a broken build, the way out; no ground cuts a line of the page |
| reader_landscape | a book turned to landscape: the controls turn it upright; the "back" multiswipe does nothing |
| reader_sheets | Contents and Type from the controls: go to a chapter, long, nested and empty contents, each text setting kept for the book (also across a theme change), Cyrillic and Mongolian books; no ground cuts a line |
| sheets | taps fire only what they land on, two regions, open a screen from a sheet, sheet refreshes |
| cover_order | the books on the screen get their covers and details before the others |
| covers | no cover buffer freed while a widget holds it |
| pp_covers | covers of seven shapes: whole, as large as their room, on their line; Home, Library, search, lockscreen, Night |
| exit, exit_reader | "Exit" ends the process with sheets open |
| kindle_files | `My Clippings.txt` and tool folders are not books |
| lockscreen | landscape book, gesture lock |
| translated | long (Mongolian) tab and key labels |
| kit | contents rows, marked text, text field and keyboard, scrubber gestures |

`dev/add_books_test.py` is the joined check of Add books: `dev/add_books_host.lua` drives the screen in the
emulator (only Wi-Fi is stood in for) while the test sends an EPUB and a PDF from outside the container, then
checks that leaving the screen and sleep close the port and remove the half-sent file. Shots and the log land
in `.dev/shots/add_books_test/`. It needs the fixtures; the firewall is `receive_test.py`'s part.

`dev/ai_test.py` runs `kandle/ai` on the bundled LuaJIT (`dev/ai_host.lua`) with a throwaway certificate
authority: streaming, every error and retry, stalls, cancel in each phase, certificate failures, and the key
nowhere but in its file. `dev/ai_flow_test.py` is the joined check: the real app over a real book
(`dev/ai_flow_host.lua`, only Wi-Fi stood in), keys sealed by `web/key.html`'s own script (node or
osascript) and sent to the real receiver, then Explain, Translate, Ask, Ask more, Save note, Cancel, a
refused key and Remove key, and questions answered from the book (EPUB and PDF, with the real search in the
child, and the way to a page) and from the web; it checks that no request holds text past the screen.
Shots and the log land in `.dev/shots/ai_flow_test/`. Neither test calls the real service; `ai_test.py` also
runs the rounds of the tool loop (searches, limits, pauses, fallback, web search switched off).

`dev/releases_test.py` is the joined check of updates from GitHub: a TLS stand-in lists releases and sends downloads
on to another address, as GitHub does; the real screens look, show the notes, download and install. Every way it
can go wrong, leaving, sleep, the full package when the engine differs, and the daily look.

`dev/update_test.py` is the joined check of Send from a computer: a temporary key and a whole release in a temporary
slot, the real screen, packages sent with `release.py`, every refusal, leaving in each phase, too little space,
then `system/`'s hook and `session.sh` over the slots that came out. It prints the time and memory of checking
and copying (emulator figures, not a Kindle's). It needs the engine in `.dev/kindle/`. `dev/tests/update_spec.lua`
holds the format and installer cases, power cuts among them.

## Publishing a release

1. Set `VERSION` in `dev/package.py` and write what changed at the top of `kandleos.koplugin/CHANGELOG.md`: `## 1.1.0 (2027-01-31)`, then plain one-line bullets. The Kindle shows that text, and GitHub gets it as the notes.
2. Commit and push `main`.
3. `dev/release.py publish` packs three files, shows the notes and asks. After "yes" it makes a draft with the tag `v<version>`, uploads, and only then makes it public: the update (`kandleos-<version>-<build>.kandle`), the same with the engine (`…-full.kandle`, which the Kindle fetches by itself when its engine differs) and the USB package (`kandleos-<version>.zip`).

Kindles find the release by the files' names. A draft or a pre-release is not offered to anyone. To withdraw a release, make it a draft again: a Kindle asks once more right before it downloads.

## Sending an update

Without GitHub, over Wi-Fi, to a Kindle that already runs a release with updates ([SYSTEM-LAYER.md](SYSTEM-LAYER.md#updates-and-rollback)): Settings > Software update > Send from a computer.

    dev/release.py keygen                       # once
    dev/release.py pack [--version 0.2.0]       # .dev/dist/kandleos-<version>-<build>.kandle
    dev/release.py push 192.168.1.5:8780 1234   # address and code from the Kindle's Software update screen

- The private key is the document "KandleOS release signing key" in 1Password (vault Private). `release.py` reads it with `op`, which asks for approval, and hands it to `openssl` through a pipe: it is in no file, argument or log. With `KANDLEOS_KEY` set, it is the file named there instead.
- `keygen` makes a key if there is none (never replaced) and writes the public half to `kandle/update_key.lua`. Without the private key only USB can update the Kindle. Signing uses `/opt/homebrew/bin/openssl`, or `openssl` on the PATH; it must know Ed25519.
- `pack` carries our own files (about 3 MB); the engine is copied on the Kindle from the running release. After changing the engine pin in `dev/package.py`, or when the Kindle says "Needs the full update", use `pack --full` (about 91 MB). `package.py` and `release.py` build a release from one list, so a USB package and an update are the same release.
- The build number is the time of packing; the Kindle takes only a newer one than it runs.
- `pack` warns when the start-up hook or the files in `taps/` differ from the newest USB package in `.dev/dist`: an update does not carry those two. It cannot know which package the Kindle actually has.
- `push` sends the newest package in `.dev/dist`, or the file named after the code. Restart from the Kindle's screen afterwards.
- The Kindle answers a file of another key, a changed or cut file, or an older build with a short reason, and changes nothing.
- A USB package unpacks into slot `a`. If the Kindle runs `b` after an update, `install.sh` and `try.sh` switch to `a` by themselves when the package there is newer (a higher build). Delete `kandleos/b` only to go back to a package older than `b`.

No test runs `system/check.sh` (the read-only device report) or the scripts of `web/send.html` and `web/photo.html`.

`python3 dev/system_test.py release push` checks the package against `openssl` alone and `push` against a stand-in server.

## Scenarios

    -- books: dune kubernetes        (header lines: books, theme, size, portable: yes)
    return {
        setup = function(h) h.seed("dune", { percent = 0.4, ago = 60 }) end,  -- before KOReader's UI
        run = function(h) h.tap("book_1"); h.idle(); h.shot("book") end,     -- a coroutine
    }

Helpers: `h.tap(id | x,y)`, `h.hold(id | x,y)`, `h.swipe("west"[,x,y])`, `h.idle()`, `h.wait(s)`,
`h.find(id or label)`, `h.shot(name)`, `h.assert(cond, msg)`, `h.stack()`, `h.book(name)`,
`h.seed(name, {percent, pages, ago, data, status})`, `h.suspend()`, `h.resume()`, `h.reader()`, `h.log(...)`,
`h.type(text)`, `h.key(char)` (on-screen keyboard), `h.watchRefreshes()` (list of `{mode, whole, region}`),
`h.quits(fn)` (passes if `fn` ends KOReader).
`h.suspend` needs `--portable` (the default device has no suspend). Fixtures: dune, kubernetes (code,
lists), hamming, nocover, longtitle, mongol, crime (Russian), fieldnotes (PDF). `--books` also takes, by name only, the files in
`.dev/fixtures/stock/` (not part of `all`): rich (links, footnote, picture), damaged, comic (CBZ), locked (PDF,
password `secret`), blank (EPUB with nothing in it). `h.gesture(kind, x, y, fields)` sends a gesture as KOReader would see it. Actions that
KOReader's gestures plugin disables in the emulator (the light) have to be sent as events.

Home is the start screen and what shows after a book closes (`router.START`).

KOReader's other ways in are closed or dressed: `patches/closed.lua` (its Contents menu, page flipping, the
light and font-size gestures, continuous scroll), `patches/links.lua` (web addresses open `screens/link.lua`,
route `link`; footnotes), `patches/windows.lua` (picture viewer, PDF password, damaged books),
`patches/wifi.lua` (KOReader's network list and Wi-Fi messages give way to our screen),
`patches/screensaver.lua` (supervised, our lockscreen also on a Kindle with ads), and
`patches/notices.lua` (pop-ups, keyboard). `kandle/defaults.lua` sets the settings these rely on.
A stock window that we have restyled is marked `kandle_dressed`; `pp_stock` fails on any other. The page CSS
prints links black, underlined. After following a link the controls offer "Back to page N".

The page is drawn by KOReader, in our type: `kandle/page_foot.lua` holds the page's settings and foot, and
`kandle/patches/page.lua` and `loading.lua` replace KOReader's status bars, dog ear, end-of-book dialog,
loading bar and Opening window. What opens over the page is ours. `features/reader_controls.lua` takes both
`reader_menu` and `reader_config`, so taps and swipes open one sheet (`screens/reader_controls.lua`):
Home, title, bookmark, chapter and page, a scrubber, time left, and Contents, Search, Bookmarks, Type.
All four are ours (`screens/reader_contents.lua`, `reader_search.lua`, `reader_bookmarks.lua`,
`reader_type.lua`). A swipe down from the very top of the page (the top sixteenth) opens the quick panel
instead (`kandle/patches/reader_quick.lua`). Over these controls and over Type the top eighth does so, as on
Home and in the Library: a second pull goes on to the panel. These controls are the only way out of a book, so their failures are handled in place (a plain
"Close the book?" box if they cannot be built or a key throws), not by `router.fail`, which exits when
supervised. Errors while painting still go to `router.fail`. The corner taps of KOReader's gestures plugin are
passed through (`patches/closed.lua`), so the whole top and bottom edge opens the controls, corners included. In a scenario, tap the middle of the top or bottom edge to open the controls (id `reader_leave` is
the way out, `reader_contents`, `reader_search`, `reader_bookmarks`, `reader_type` the keys).

## Architecture

- One plugin holds all of KandleOS. KOReader is not forked: every override checks that the method it replaces exists, and
  leaves the stock screen if it does not.
- Each release has its own copy of KOReader, in `/mnt/us/kandleos/a/` or `b/`. An existing `/mnt/us/koreader` is not touched.
- KOReader is pinned to a nightly build (`dev/package.py`), or the first stable release that contains it: stable v2026.07.1 does
  not check HTTPS host names, and lets Amazon's status bar draw over it on newer firmware.
- Only one of FileManager and ReaderUI is alive at a time, so Home is built anew on each return and state lives in modules.

## Layout

    kandleos.koplugin/
      main.lua          safe mode, then app.start
      screens/*.lua     one screen or sheet per file; each calls router.register (auto-loaded)
      features/*.lua    reader controls, lockscreen, ...; each calls hooks.set (auto-loaded, create freely)
      kandle/           shared modules;  kandle/ui/  widget kit
      fonts/ icons/ art/ l10n/
      web/              the pages a phone gets: Add books, Send a photo, the AI key

Add files in `screens/` and `features/`; shared files should not need edits.

Licence: AGPL-3.0-or-later (LICENSE). Fonts: OFL, texts in `fonts/`.

A fresh KOReader opens its quickstart guide instead of the Library: the installer must set
`quickstart_shown_version` in `settings.reader.lua`.

## Rules

- All overrides of KOReader classes are in `kandle/compat.lua` and `kandle/patches/<part>.lua` (each returns
  `function(tools)` with `tools.wrap(module, method, wrapper)`, `tools.hooked(name, result)`, `tools.preceded(fn)`).
- Never keep a FileManager or ReaderUI instance; look it up when needed.
- Sizes are design units (600 wide, `units.u(n)` for pixels). Never `Screen:scaleBySize` or `Size.*`
  for design geometry: scaleBySize rounds up (1 unit would be 3 px).
- Text only through `ui/text.lua`, never `bold = true`. Colours through `theme.color(token)`.
- UI strings through `local _ = require("kandle/gettext")`; translations in `l10n/<lang>.lua`.
- `require("kandle/...")` works at any time. Stock modules with `require("ui/...")` as usual.

## API

Screen:

    local Screen = require("kandle/ui/screen")
    local Shelf = Screen:extend{}
    function Shelf:build(canvas)            -- canvas:add(x, y, widget), units
        require("kandle/ui/tabs")(canvas, "library")
    end
    function Shelf:onPage(step) end         -- optional: swipe left/right
    function Shelf:onLeave() end            -- optional
    require("kandle/router").register("shelf", function(params) return Shelf:new{ params = params } end)

`self:rebuild()` redraws, `self:height()` is the screen height in units (800, or 797.5 on 1264x1680).
If Screen:init is overridden, call `Screen.init(self)`. Swipe down runs the `quick_panel` hook, which opens
the panel only for a swipe that starts in the top eighth, on Home, Library and Settings. A tap on the status
bar opens it too. Settings opens from the panel (in a scenario: `h.settings()`).

A sheet with `pull_down = true` gives way to the quick panel when pulled from the top; the others ignore it.
Sheet: `Sheet:extend{ dock = "top"|"bottom", edge = y_units, flash = bool }`, or
`Sheet:extend{ regions = { { dock, edge, refresh, flash }, ... } }` for several live parts (reader controls:
top bar plus bottom panel). Implement `build(canvas)` (full-screen coordinates). `self:close()`,
`self:rebuild(mode, region_index)`. A tap outside every region closes the sheet; inside, only what it lands
on fires. A sheet that ends in a row of keys leaves `Sheet.KEY_GAP` (28 units) under it, to where its
ground ends. The selection bar is a compact centred pill built in `features/selection.lua`. Regions are fixed after init: to resize one, close and reopen. Only the regions are refreshed.
Register and open it like a screen.

Over a book: a sheet uses `kandle/ui/reader_overlay` so that no ground cuts a line: `overlay.edges(reader,
top, panel)`, `overlay.paint` as `paintTo`, and `self.remeasure = fn` after the page changes. The lines
themselves come from `kandle/ui/page_lines` (`get(reader)`, `clear_of(lines, y, step)`, pixels). A choice
made in Type sets `chosen[<name>] = true` in the `page_foot.RECORD` DocSettings table.

`screens/power.lua` has the two sheets of leaving. `router.open("leave")` offers each way that works (keys
`reboot`, `off`, `stock`, `cancel`; the row `leave` in Settings); a choice, like the quick panel's, goes to the
confirm sheet, `router.open("power", { action = "stock"|"reboot"|"off" })`, with keys `yes` and `cancel`.
Settings also opens `theme`, `ai`, `ai_language` (`{ which = "translate"|"answer", back, done(changed) }`) and
`ai_key` (`{ back, done(saved), stay_online }`; it asks `ai_key_remove` before removing a key) and `ai_web`. Search,
bookmarks and selection register `reader_search`, `reader_bookmarks`, `reader_bookmark_remove`, `reader_note`,
`reader_define` and `selection_bar`; their rows are `kandle/ui/passage_row`. Over a selection or a held word the
pill is Explain, Translate, Ask, Highlight, Note. `screens/reader_ai.lua` (`reader_ai`) is the answer sheet
and every message that there is none; the question is typed on `reader_ask` (`screens/reader_note.lua`).
What an answer used opens on `reader_ai_places { session, places, back }`, `reader_ai_sources { session,
places, sources, back }` and `reader_ai_source { session, source, back }` (`screens/reader_ai_sources.lua`; a
source is a QR code for the phone). A tap on a highlight with a note opens `reader_note_view { reader, boxes,
quote, text, edit(), remove(), closed() }`.
The handles at a selection's ends are `kandle/ui/select_handles.lua` (touch, drag, the large words); what an end can
move to is `kandle/selection_ends.lua`. While a handle is held, KOReader's threshold for a move is lowered, and put
back when the finger is lifted or the bar closes. The first drag is `kandle/selection_drag.lua`, over KOReader's
own: it takes the marks along (`kandle/word_marks.lua`) and moves the page under a finger that stays in a corner.
Any `getTextFromXPointers` or `getTextFromPositions` takes away what crengine shows as selected: draw it again after.
What they need of a selection is built in `features/selection.lua`; `kandle/passage` cuts the sentences around
it. `overlay.upright()` turns a landscape book back before one of the AI's screens opens over it.

Router: `register(name, factory(params, name))`, `open(name, params)` (push; a screen closes open sheets
first, a sheet stacks), `replace`, `tab(name)`, `back(widget)`, `current()`, `refresh()`, `clear()`,
`closeSheets()`, `registered(name)`. After `back` closes a screen, the one under it gets `onUncover()`.
Books: `read(screen, path, from)` opens one (the screen draws "Opening" from `screen.opening` or
`screen.opening_from`, and lists the rectangles it changes in `screen.status_rects[from]`), `readable(book)`,
`status(book)`, `lastRead()`. Opening anything puts our keyboards away. Closing the reader (also a document reload) or
the file manager closes all KandleOS screens and sheets, so that "Exit" can empty the window stack. Unknown names show a placeholder. After `open` and `back`, input is held for 0.4 s (KOReader passes a double tap on as two taps). `leave(action)` opens the confirm sheet, or makes the request at once if the sheet cannot be built.

`kandle/system` (`supervised()`, `can(action)`, `request("stock"|"reboot"|"off")`) is the plugin's side of
`docs/SYSTEM-LAYER.md`.

Widgets (`require("kandle/ui/<name>")`, or all via `kandle/ui/kit`):

| name | use |
|---|---|
| text | `Text:new{ text, family="sans"\|"serif", size=17, weight, italic, lh, width, lines=1, align, color, indent, marks }`; `:units()`, `:lineCount()`, `.natural` (px). `marks = { {from, to} }`: byte ranges (as `string.find` gives) drawn bold on the grey ground; `indent` is ignored with marks |
| box | `Box:new{ w, h, fill, border, border_color, radius, dots }` |
| icon | `Icon:new{ name, size=24, color }` |
| tap | `Tap:new{ id, label, w, h, on_tap, on_hold, disabled }`, `tap:add(x, y, widget)`; every target has an id |
| key | `key{ id, label, w, h=48, size=17, primary, disabled, lead, trail, icon_only, on_tap }` |
| rule | `rule(w, t, color)` |
| tabs | `tabs(canvas, active, on_active)`: the bar at the foot, active "home" or "library"; `on_active` is what a tap on the tab one is on does. It takes `theme.size.tabs` units |
| status_bar | `status_bar(canvas, window, { line, on_tap, now, tz, no_date })`: date, time, Wi-Fi, battery, 36 units high. It repaints itself each minute and on news of Wi-Fi or the charger; `status_bar.forget()` after a change it cannot hear of. A sheet with one passes its events to `status_bar.event` |
| screen_head | `screen_head(canvas, title, { back, on_back })` |
| leader_row | `leader_row{ id, title, value, sub, w=504, h=52, size=21, on_tap, on_hold }` |
| choice_bar | `choice_bar{ id, cells={{label, family, size, italic}}, on, w, h=56, on_pick(i) }` |
| segmented | `segmented{ cells={{id, icon, label, on_tap, on_hold, on}}, w=504, h=64, size=15 }`; `on` draws the inset box of the one that is on |
| pager | `pager{ page, pages, w=504, on_page(n) }` (ids page_prev, page_next) |
| cover | `Cover:new{ book, w, titled=true }`, height 1.5 w; `Cover.emptyShelf(canvas, title)` |
| book | `Book:new{ book, w=144, titled=true, read }`: a cover with the edge of its pages and the reading line under it; `read` is 0 to 1 (`library.read(book)`), nil for no line; `Book.height(w)` |
| book_cell | `book_cell{ id, book, read, note, w=144, on_tap }`: a book over its name in two lines; `note` ("Opening") takes the second; `book_cell.height(w)` |
| scrubber | `scrubber{ id, w, h=48, fraction, ticks, on_change(f), window }`: tap, swipe or drag (applies on release), repaints its own knob |
| contents_row | `contents_row{ id, number, title, page, current, here, w=504, indent=0, number_w=40, measure, on_tap, on_hold }`: 1 to 3 lines, height in `.h` (56, 80, 104); `measure = true` returns only `{ h }` |
| passage_row | `passage_row{ id, chapter, page, text, marks, italic, on_tap, on_hold }`: 504 x 132, or 66 without text (`.h`) |
| text_field | `TextField:new{ window, id, w=504, h=56, text, hint, quiet_hint, lead, on_change(text), on_enter(text), on_keyboard() }`; `:getText()`, `:setText()`, `:showKeyboard()`, `:hideKeyboard()`, `:keyboardVisible()`, `:keyboardHeight()` px |
| qr | `qr(url, side)`: a QR code of `side` units (default as for 261 with its light border) on white; `free()` it |

Never give a widget's `ges_events` a generic name (`Tap`, `Swipe`): a container re-sends its events to its
children first. Use a private one (`KandleSheetTap`).

A text field is a widget that keeps its text: create it once (`self.field = self.field or ...`) and add the
same one in every `build`. The keyboard is KOReader's, docked at the bottom and taller than the design's
drawn one (about 320 units against 234 at default settings): lay sheets out above it. While it is up, a
tap outside a sheet only puts it away. Holding the field does nothing (no clipboard dialog).

`dev/scenarios/gallery.lua` and `kit.lua` show the widgets Home does not use, plus a sheet and the reader hooks.
`readme.lua` makes the README's pictures (`dev/tools/readme_images.py` puts them into `docs/images`), `boot_pictures.lua`
the start-up pictures, the cover in Amazon's library and the sample books' covers (`dev/tools/export_art.py`).

Theme: `theme.current()`, `theme.list`, `theme.set(id)` (saves, rebuilds screens), `theme.toggleNight()`,
`theme.color("ink"|"soft"|"mid"|"faint"|"sel"|"tint"|"paper" [, t])`, `theme.hex`, `theme.size`.
Reading page values: `current().family, weight, size, lh`. Night also sets regular text as medium.
If KOReader's `night_mode` is on together with the Night theme, `theme.color` returns inverted greys so
the screen still shows Night (`theme.compensate()`; invert any picture you blit yourself).

Fonts and icons: `fonts.face(family, size_units, weight, italic)`; `icons.mask(name, size)`, `icons.art(name, w, h)`.

Library (`kandle/library`): `books()` (recent first), `booksDir()`, `progress(book)` in words, `read(book)` 0 to 1,
`open(book|path)`, `ensureMetadata(books)`, `ensureSynopsis(books)` (for details read before 0.5; new ones have it), `subscribe(fn) -> unsubscribe`, `busy()`, `refresh()`.
`books()` is cached: call `refresh()` when a screen opens or after changing files.
`subscribe(fn)`: `fn(books)` receives the books whose metadata arrived, when the queue drains or every
3 s; rebuild only if one of them is on screen. `booksDir()` is KOReader's home folder, or `documents` on a
Kindle without one; `My Clippings.txt` and tool folders are skipped (`shelf.lua`).
Book: `path, file, title, author, cover, pages, percent, status (new|reading|finished), opened, mtime,
size, snapshot, synopsis, meta_ready, described, key`. `synopsis` is the book's own description as plain text, 400
characters at most, or nil; `described` says that it was looked for.

`library.CHOICES`, `library.chosen("show"|"sort")`, `library.chosenType() -> kind, kinds`,
`library.TYPE_SETTING`, `shelf.kind(name)`, `shelf.kinds(books)`. The Filter sheet is the route
`library_filter` with `{ on_close = fn }`; a sheet closing does not call `onUncover`.

Snapshot (`kandle/snapshot`): DocSettings key `kandleos`
`{ v, saved, chapter, passage, page, pages, percent, seconds_left }`; `save(reader)`, `read(path)`,
`latest() -> data, path`. Use these on the lockscreen: the sidecar file is flushed only later.
`chapter` is the raw TOC title (`format.chapter` tidies it). `seconds_left` needs the statistics plugin
and at least 5 pages read. Pages without text have no passage.

Receive (`kandle/receive`, books over Wi-Fi; the screen is `screens/add_books.lua`):
`start{ dir, on_change = function(state) }` returns `{ url, address, code }`, or `nil, reason, no_address` (the third is true when there is no IPv4 address yet); `stop()`;
`state()` is `{ items = { { name, status = "receiving"|"done"|"failed", percent, reason } }, connected, locked }`.
The server runs in a forked child (`receive_server.lua`, no KOReader modules at the top). Call `stop()` on
leaving and before sleep, and `library.refresh()` after books arrive. A child that ends
by itself marks unfinished items failed, and `state().ended` is true. `locked` means twenty wrong codes from all senders; one address is locked out after five, without telling the screen. `start{ accept = "photo", on_change }` takes one JPEG or PNG for the lockscreen and the "if found" words
(page `web/photo.html`). `start{ accept = "key", on_change }` takes one API key (page `web/key.html`) and saves it with
`kandle/ai/store`; `state().saved` is true then. The QR code's address ends in a secret that the phone never
sends: the page seals the key with it. From a typed address the key is sent as it is.
`start{ accept = "update", dir, max, on_change }`
takes one `.kandle` file (at most 400 MB, saved as `update.kandle`) and no books. The formats named in `web/send.html` are written by hand: keep
them in step with `kandle/shelf.lua`.

Update (`kandle/update`, the Kindle's side of [updates](SYSTEM-LAYER.md#updates-and-rollback); the screen is
`screens/software_update.lua`):
`installed()` is `{ version, build }` ("development" and 0 without a `release` file); `last()` is nil,
"installed" or "returned" and tells it once; `can()` is true, or `nil, reason, code` ("here", "key", "trial") when no update can be taken now; `start{ on_change }` returns `{ url, address, code }` or `nil, reason,
no_address`; `state()` is `{ phase = "waiting"|"receiving"|"checking"|"copying"|"ready"|"failed"|"ended", percent,
reason, version }`; `pending()` is the version waiting for a restart, or nil; `restart()` returns true or false;
`stop()` kills the child and cleans up. `configure{ slot, state }` and a preloaded `package.loaded["kandle/update_key"]`
are for the tests: only Lua in the running process can set them. `kandle/update_wifi` is the Wi-Fi and stay-awake
handling of the receiving screens (Software update, Add books, Send a photo): `take()` (`connected()`,
`release()`) and `awake()` (`hold(on)`, `beat()`).

AI (`kandle/ai`; another service is another file beside `ai/claude.lua`, which holds the model):

    ai.ready()  ai.name()
    job = ai.ask{ kind = "explain"|"translate"|"ask", text, before, after, title, author, question,
                  history = { { question, answer }, ... }, search(query), on_text(text_so_far),
                  on_status("book"|"web", fresh), on_done(result) }
    job:cancel()    ai.stop()

`on_done` is called once, unless cancelled, with `{ ok = true, text, cut, used = { book, web }, places,
sources = { { title, url, host } } }` or `{ ok = false, reason }`
(`no_wifi`, `no_key`, `bad_key`, `no_credit`, `busy`, `refused`, `no_answer`, `insecure`). Callbacks come on
the UI loop, never before `ask` returns. The request runs in a forked child (`ai/child.lua`, `ai/http.lua`);
the certificate and host name are always checked.

The tool loop (`ai/child.lua`): Explain and Ask offer the service a search of the book (when `search` is
given) and web search (when `store.webSearch()`, on by default); Translate offers neither. At most 6
requests and 5 book searches for one question; `pause_turn` is continued; an account with web search off is
asked again without it, and when the service refuses a request with searches (HTTP 400) the question is asked
once more without any, with a line in the log. `on_status` says which search started; `fresh` means the text told so far is taken
back. `places` and `sources` are only those the text cites, each once, in the order first cited.
`search(query)` runs in the child only and returns `{ total, places = { { start, ["end"], boxes, page, label,
chapter, before, match, after } } }` in plain values, since a place crosses the pipe.

`kandle/book_search` is that search: `read(reader, query)` (any case, inside words) finds only what ends at
or before the last text on the screen (`screen_end`, which `kandle/passage` uses too). Of the last page of a PDF
only the words on the screen or scrolled past count (`word_read`, asked word by word because of columns), and
none of a reflowed one. Hits inside links, such as the book's own list of contents, count only when there are
no others. When where the screen ends cannot be told it finds nothing. `go(place)`,
`row_text(place)` and `snippet(item)` show what was found. `ai.configure` is for the tests only. `ai/prompts.lua`
builds what is sent and tidies what comes back. `ai/store` holds the languages (`answerIn()`,
`translateInto()`, in the reader's settings) and the key: `key()`, `saveKey(str)`, `removeKey()`, in
`settings/kandleos-claude-key` of the data directory, sealed by `kandle/seal`. The secret that opens it is 32 random
bytes in `/var/local/kandleos/key-secret` (mode 0600), a partition that USB never shows: a copy of the
USB drive has only the sealed file. Root on the Kindle can read both, and so can a changed KandleOS. A plain key from before 1.0.0 is
sealed when it is first read. The key,
the question, the selected text and the answers go into no log, argument, environment or other file, except
what Save note writes into the book's own data.

Wi-Fi (`kandle/wifi`; the screen is `screens/wifi.lua`, route `wifi`, registered on a Kindle or with
`KANDLE_LIPC`): every call to the Kindle's wifid goes through this file, which runs it in a LuaJIT process of
its own with a time limit. `run(op, request, callback)`, `refresh(fn)`, `power(on, fn)`, `label()`,
`name()`, `connected()`, and `off_now()` for the moment of going to sleep (not waited for). One exception:
should our process answer that it could not turn the radio on or off (not after a time out), KOReader's own
call is made in its process, with only D-Bus's time limit; so it is where no process can be started. A password goes to that process through a pipe and nowhere else. A failed call logs
one line starting "KandleOS: wifi". `dev/tests/lipc_fake` and `lipc_broken` stand in for the Kindle's lipc
libraries (`KANDLE_LIPC` names the folder).

Lockscreen (`kandle/lock_style`; screens `lock_style` and `send_photo`, drawn by `features/lockscreen.lua`):
`current()`, `set(id)`, `shows(part)`, `found()`, `photoDir()`, `photoSizes()`, `decode(source, dir, sizes)`.
`decode` limits the calling process's memory for good: call it only in a child process.

Time zone (`kandle/clock`, screen `time_zone`): `start()` (from defaults), `choose(id)`, `known()`,
`label()`, `local_time(now, path)`.

## Hooks

`require("kandle/hooks").set(name, handler)`. Return `true` to take over (optionally a second value
to return to KOReader); anything else, or an error, leaves the stock behaviour.

| name | handler arguments (first is the stock object) |
|---|---|
| reader_menu | `readermenu, tab_index, do_not_show` (tap and swipe-down in a book end here) |
| reader_config | `readerconfig` (a tap may fire this and reader_menu together) |
| highlight_menu / highlight_tap | `readerhighlight, index` |
| define | `dictionary, word, results, boxes, link, close_callback` |
| screensaver | `Screensaver`. Return `true, widget` with a full-screen widget (e.g. a `ui/canvas`); compat shows it and KOReader closes it on resume. The screen is already upright (a landscape book is restored on close), and a gesture lock is added when set. Do not call UIManager:show |
| screensaver_setup | `Screensaver, event, message` (result ignored) |
| quick_panel | `screen, ges` (KandleOS screens only; in a book `patches/reader_quick.lua` opens the panel itself) |
| theme_changed | `id` (result ignored) |
| tap | none; a tap some widget answered (the supervised heartbeat uses it) |

Hook dispatch is tested for all but screensaver_setup. `gallery.lua` replaces the reader hooks with its
own to test dispatch.

## Safety

Two starts that never reach a screen or a book for 5 s, or a file `SAFE` in the plugin or data
directory, leave KOReader stock (counter: `settings/kandleos_strikes`). A screen that throws while
being built, painted or tapped closes all KandleOS screens and shows the stock one.

With `KANDLEOS_SUPERVISED=1` the supervisor owns all of this: the plugin keeps no strikes and ignores SAFE
files, and a throwing screen, or a file that fails to load, exits with code 1.
