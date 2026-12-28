# KandleOS design system: "Printed page"

Every board here is a screen of KandleOS as it is, or a sheet that explains one (CoverShapes, LockBurning, Pictures, Icons, AmazonLibrary).

    python3 -B design/build.py [SHOT [Name ...]]

writes the boards to `project/` with the canvas they lie on, and checks them as a set: links, tags, greys, sizes. With SHOT, a program that renders a page, it draws `png/` too.

| file | what it draws |
|---|---|
| `kandle.py` | tokens, components, covers, the sample book; everything shared is here |
| `art.py`, `pictures.py` | the icons and the candle; the pictures. `dev/tools/export_art.py` writes them into the plugin |
| `books.py`, `everyday.py` | a book in its own shape; Home, Library, search, filter, the quick panel |
| `reading.py`, `ai.py` | the reader, selection, highlights and notes; Explain, Translate, Ask |
| `phone.py`, `settings.py`, `lockscreen.py` | the screens with a code for the phone; Settings and updates; lockscreen, start-up, sheets of pictures and icons |
| `build.py` | the list of boards, their names and places |
| `banner.py` | the banner of the README |

## Canvas and space
- 600x800 units (1 unit = a 600th of the width; Paperwhite 11 renders 1236x1648).
- Side margin 48, content 504. Three columns: 138 wide at x 48, 231, 414; the Library cover grid is 144 wide at x 48, 228, 408.
- Gaps: 8 (inside a group), 16 (between controls), 22-24 (between sections).
- Touch targets 48 minimum. No scrolling: lists and long answers turn pages.
- No animation, shadow, gradient, blur, opacity or colour. Clock, Wi-Fi and battery stand in the status bar and nowhere else. The pages at the edge of a cover are its one depth.

## Greys (all on the 16-step ramp)
| token | hex | use |
|---|---|---|
| INK | #000 | text, rules, fills, primary key |
| SOFT | #333 | secondary text, inactive tabs |
| MID | #555 | dot leaders |
| FAINT | #999 | disabled key only |
| SEL | #ccc | selected text |
| TINT | #eee | reserved |
| PAPER | #fff | ground |

## Type: Piazzolla (book voice), Commissioner (interface voice)
| size/line | face | use |
|---|---|---|
| 40/44 italic 500 | Piazzolla | Home and lock title (32 when over 24 characters), 2 lines max |
| 30/48 italic 500 | Piazzolla | sheet heading |
| 21/32 | Piazzolla | reading page (theme Paper), Settings rows |
| 20/30 italic | Piazzolla | quoted passage, 3 lines then ellipsis |
| 19/28 | Piazzolla | AI answer, author |
| 19 / 17 600 | Commissioner | primary key / other keys, section labels |
| 17 | Commissioner | metadata, values, status bar, tabs (700 when on) |
| 17/22 | Piazzolla | names under covers and in Next |
| 15 | either | footnote, page foot |
| 14 | Commissioner | "if found" line only; the floor |

Cyrillic and Mongolian (Ө ө Ү ү) are covered by both faces.

## Rules and corners
- Hairline 1: between rows and sections, under the status bar and over the tabs, those two the full width.
- 1.5: key and cover borders. 2: reader overlay edges. 3: sheet edge.
- Keys have radius 6. Nothing else is rounded. No cards.

## What can be tapped
1. Bordered key: an action. Solid black = the one primary action on a screen.
2. Chevron: something opens. Rows are title, dot leader, value, chevron.
3. Down chevron inside a key: a choice list.
4. Tabs. Plain text is never tappable otherwise.
- Disabled: #999 border and icon, key stays in place.
- `<a>` when the target screen is drawn, else `<button>`. Icon-only keys carry aria-label.

## Components (function: numbers)
- `row`, `column`, `grid`: all groups. `box()` only places section anchors and overlays.
- `control`: the one tappable element.
- Tabs: the bottom 60, Home and Library, icon 26 beside the word at 17. The one you are on: filled icon and bold; the other: outline and SOFT. Settings is no tab, it opens from the quick panel.
- Status bar: y 0..35, line at y 35. Date left, time in the middle in bold, Wi-Fi and battery right. A tap opens the quick panel. On Home and Library.
- A book: the cover, the edge of its pages at the right and foot, and under it the reading line: thin, thick as far as read. Only a new book (circle at the left) and a finished one (the same circle at the right) carry a circle. No "60% left" under covers.
- The shape of a book: every book of a size has the same room, 1.6 times as high as its cover is wide. The cover fills the width in its own proportions and stands at the room's foot, on the line; only one taller than the room is narrower. Never cropped or stretched. The line is as wide as the room, whatever the cover. A book without a picture gets ours, 2:3.
- `screen_head(title, back, href)`: the head of every screen that is no tab, Settings too; `HEAD` 72 with its hairline. Back key 132 wide at 48,11, named for where it goes.
- No Resume key on any screen: Home's "Continue reading" is the way back to the book.
- Library row, y 48: Add books (48, plus), the search bar (384), Filter (48, icon only). A tap on the bar types into it in place; the Filter key is then an X that ends the search. Six books from y 106, 12 between the rows, page keys under them at y 680.
- Search: "2 books", results as Library cells, keyboard with Done. Done puts the keyboard away and leaves the results.
- Home: the book 196 wide from y 48, "Where you stopped" from y 370; Next is two books side by side, 108 wide, at its right name, author and what the book is about. Without a passage Next moves up.
- Filter sheet: bottom, rule at y 233; heading, then Show, Sort and Type (label 15 SOFT, 48 high keys, gap 12, four to a row when there are more than four; current one border 4 and bold); Reset and Done (244x56) at y 720. Type lists only the types on the device and is left out when there is one. More than three rows of types raise the sheet. A choice is saved at once; the Library redraws when the sheet closes (Done or a tap outside).
- A filter that leaves books out (Show or Type, not Sort) gives the Filter key a 4 border. An empty result is one line and a "Show all books" key.
- `key(label, w, h, href, primary, lead, trail, size, disabled)`: h 48 or 56; icon 22, gap 8.
- `segmented(cells, w, h)`: one bordered bar of actions, equal cells, 1 unit dividers, icon 24 over label.
- `choice_bar(cells, on, w, h)`: one bar of 2 to 5 choices (Type panel, On | Off). The one selection cue inside a bar: a 3 box inset 4, bold. No underline.
- Choice screens: full-width 60 high bordered keys, the current one with a 4 border and a check.
- `leader_row(title, value, href, h, opens)`: h 50 to 52; leader 2 dotted #555, 24 minimum. Title ellipsizes. `opens=False` is a fact, without a chevron.
- Contents rows: 56 high; a long chapter title wraps to two or three lines (+24 each), leader and page on the last.
- `cell` in `books.py` (book 144 wide, name in two lines of 22), `pager(page, pages)` (56x48 keys, end disabled).
- `cover(kind, w, titled)`: 2:3 for our own drawings (other shapes: `cover_shapes` in `books.py`), keyline 1.5 or thinner on large renders. Black and white, one gouge cut (`gouge`), or type alone. Titles 20 bold, first baseline 34 (17 for long words), author 16. `titled=False` wherever the title is printed beside it, and then the picture is composed to fill the cover.
- `scrubber`: fills left to right (read), knob r 11, chapter ticks, 48 strip. Never captioned with a percent. A tick within knob radius + 6 is not drawn. Books with 30 chapters or fewer tick every chapter; longer books tick every 20th and the last.
- `page_text`, `page_foot`, `selection`, `line_y(n)`: the reading page. Origin 48,44; 22 lines of 32; foot at y 764. Justified; soft hyphens (`hyphenate`) on loose lines, 3+ letters each side, never a one-word last line. `PAGE`, `PICKED`, `SEL_LINE` are the shared sample: after any type or hyphenation change, check in a render that `PICKED` still starts on line 16.
- Selection is a grey ground. The first drag takes whole words with the marks that touch them: quotes, full stop, comma, question and exclamation marks, brackets. One held word stays without marks. Over it stand two handles to correct the ends (SelectFirst, SelectEnd, SelectDone): a bar 3 wide, as high as the line, and a dot of 12 with 2 of white round it, on top at the start and below at the end. A finger within 24 of the dot takes the handle. An end moves by letters in an EPUB and by words in a PDF, and never passes the other one.
- While an end is dragged the pill is away and the words round that end stand large in its place, 504 wide, in a 1.5 frame, the end in the middle. They move away when the end comes near, never under the finger. The pill is back when the finger is lifted. A saved highlight has no handles.
- A selection can go over the page's end (EPUB): a finger, dragging for the first time or with a handle, that stays 0.6 s in the bottom right corner moves the text on by a third of the screen, in the top left corner back. With the pill shown, a swipe does so by two thirds, to see the other end. Highlighting or tapping outside puts the page back.
- `reader_top`, `reader_panel`, `top_sheet`, `lock_words`, `sample_page`, `text_field`, `hit` (result row), `keyboard`, `keyboard_sheet`, `quoted`. The pill over a selection is `pill` in `reading.py`.

## Overlays: the page never moves
- Every overlay's white ground ends on `line_y(n)`, so no line is cut; its rule stands 4 inside that ground, away from the text.
- Reader controls: top bar 0..66, its rule right under the keys whatever line the ground ends on (back arrow, title, bookmark this page; 48 unit square keys as on every screen, that take taps 8 around; filled icon when marked; a title too long for one line at 21 goes on two at 17). Panel from line 17: chapter and page, scrubber, time left in chapter and book, Contents / Search / Bookmarks / Type.
- Selection bar and the bar on a highlight are one pill (SelectDone, Highlighted): 48 high, icon beside the word at 17, as wide as its words, or the whole 504 with 20 unit icons once they need it. Over a selection and over a held word: Explain, Translate, Ask, Highlight, Note; with the AI off, only Highlight and Note. Centred in the two lines above the selection; below the last line if the selection is in the first two lines. Tap outside dismisses it.
- AI sheet, dock rule: the sheet docks at the end of the screen farther from the middle of the selection (selection in the lower half: top; in the upper half: bottom), its edge between two page lines. The page never moves, so a long answer can cover the selection.
- AI sheet, opening: first a small sheet (heading, "Asking Claude", Cancel). It then opens once, at the size of the answer. It takes at most 80% of the screen's height; an answer longer than that opens when page 1 is full, and later pages only add to the pager. The sheet is never resized after that.
- AI sheet order: heading (Explain, Translate or Ask; the one word asked about; or the question, 23 italic, one line), on a translation the language key (140, down chevron) at its right; answer 19/28, later paragraphs indented; "Claude. Uses nothing past this page." 15 SOFT 12 under it, or on the pager's line; one row of 56 keys: Ask (Ask more after a question), Save note, Close (black).
- AI looking things up: the small sheet says "Searching the pages you have read" or "Searching the web", headed by the action. Under an answer that used something, the foot line has a 48 high key with a right chevron: "3 pages" (book places it cites) or "3 sources" (web pages, book places counted with them; the line then reads "Claude. Searched the web.").
- "In this book" and "Sources" sheets: passage rows of 132 (chapter, page, two lines ending at a word), source rows of 76 (title over host); keys Answer and Close; a pager under the rows if they do not fit. One source: its title, a sentence, a QR code of 203 and the address; keys Sources and Close.
- AI messages: heading, one or two sentences, and Close with at most one other key: Turn on Wi-Fi or Wi-Fi, Add a key, Change key, Try again.
- Keyboard sheets (Ask, Note): docked at the bottom, as KOReader's VirtualKeyboard is. The sheet repeats the selection, clamped to two lines, over a field of three. On a low screen, where that and the keyboard would pass 80% of the height, Ask has one line of each. The layout key is a globe.
- Highlight: underline 2. Tapping one without a note offers "Add note" and "Remove highlight" in the selection bar's place.
- Note sheet: a tap on a highlight with a note. Docked like the AI sheet: "Note", the highlighted words in italic on one line, the note at 19/28, a pager past 80% of the screen; keys Edit, Remove (asks first), Close (black).
- Holding a word or dragging over a phrase opens the selection bar.

## Themes
Page type, size/line: Paper Piazzolla 400 21/32. Large Piazzolla 500 26/40. Modern Commissioner 400 20/32. Night Piazzolla 500 21/32, white on black.
One theme restyles Home, reader, sheets and lockscreen. Overlay edges follow that theme's line height.

## Settings, Theme, leaving
- Settings: rows of 50 from y 84: Theme, Wi-Fi, Add books, Lockscreen, AI, Sleep after, Time zone, Start-up, Software update; a hairline; "Restart or turn off".
- Start-up: two bordered choices with a sentence each, KandleOS or Amazon's system with KandleOS as an app; the current one has a 4 border and a check.
- Software update: the version in 28 italic, a sentence, one 56 high key (Look now, or Download and install in black under the notes); a hairline; rows Look for updates, What's new, Send from a computer.
- What's new: each version with its date, its changes as a list, a hairline between versions, page keys.
- Theme page: four 244x256 samples in two columns, each the same passage as that theme sets it, the name under it; the current one has a 4 border, a bold name and a check. A tap changes the theme and the page stays.
- "Restart or turn off" sheet: heading, a 56 high full-width key for each way that works (Restart, Turn off, Restart into Amazon's system), then Cancel in black. A choice asks on the confirm sheet.
- AI page: On | Off as on the Wi-Fi page; rows Service (a fact, no chevron), Key, Translate into, Answer in, Web search (On or Off; its page has On | Off and two sentences on what it does and costs); a hairline; "What is sent". Off: only the Key row, if a key is saved, and a sentence. In Settings the AI row says Claude, No key or Off. Languages are 60 high keys on their own page.

## Words
- Progress in words is what is left: "60% left", "about 7 hours", "New" (unread, lockscreen too), "Finished".
- Chapter format: "Chapter 58, Brit". Sentence case, short words, no emoji, no em dashes.
- Home "Next" follows the Library's "Recent first" order.
- Library search matches title or author. In-book search matches whole words, any case (9 for "brit" in ebook 2701). This is a setting we choose, not KOReader's default.

## The candle and the pictures
- One drawing: `candle_disc(left)` in `art.py`, 552x576. A black disc of light behind a white flame and the lit end of the candle; below the disc the candle is black. A line under it is the table. No rays, shading or fine lines.
- The candle is as tall as what is left of the book, and the disc goes down with it. Near the end the table cuts the disc; a stub stays to the last page.
- The same candle without its disc is the first seconds of a start (unlit) and the hand-over to Amazon's system (a thread of smoke); on a book it is the empty Library. The quote's marks are two flames.
- Lockscreen: the field at 24,24; below it title (2 lines at most), author, "N% left", "if found" at y 768. Styles: Candle, Cover, Quote, Photo, Plain.
- Icons: 28x28, one line weight of 2, round ends; filled only when something is on.

## Quick panel
The status bar without its line, light, warmth, and one bar of buttons: Wi-Fi (named for its network; a long press opens the networks), Night, Sleep, Settings. No Close key: a tap below or on the bar, or a swipe up, closes it. While no time zone is set, "Set the time zone" takes the date's place.

## Refresh
- Page turn: `partial`. Controls, sheets, tabs, lists: `ui`, repainting only their rectangle.
- `flashui`: closing a sheet or panel that had large black (Night, Close key ghosting), and on sleep.
- Streamed answers: repaint the answer box in batches, never per token.

## Phone page
Plain HTTP on the LAN. An AI key sent from the QR code's page is sealed with a secret the code carries; from the typed address it crosses the Wi-Fi unencrypted, so the key screen asks for a trusted network.

## Limits of the drawings
- Samples: the books' covers and pages, the answers, the translation, the notes of version 1.1.0.
- Not drawn: Wi-Fi's own screens, Time zone, the confirm sheets, the page on the phone, a book without text on Home (chapter and page stand where the passage would).
