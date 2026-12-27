# KandleOS "Bento": a box of compartments

`python3 -B gen.py [SHOT_TOOL [Name ...]]` writes, checks and renders.
`python3 -B gen.py --stress SHOT_TOOL OUT_DIR` renders long title, author and chapter.

## What can be tapped
1. A 2 black frame: a control.
2. A cover: its book. Never framed, never nested.
3. Solid black: the next step (Continue, Resume, Explain, Close).
4. Grey (#ddd) or bare: read only. Never tappable.
Current tab: framed, bold, 8 black bar along the top. Disabled: #999 frame and icon.

## Grid
600x800, margin 16, gap 8. 12 columns of 40: x = 16 + 48c, width = 48n - 8. Radius 0.
Overlay edges: reader 2, AI sheet 3, quick panel 8. Selection #ccc. The page never moves.

## Type
Onest for the interface, Piazzolla for books. 56 percent and clock; 40 digits and short titles;
30 headings; 24 values; 19 labels, passage, answer (19/28); 17 metadata; 14 "if found" only.
Long title (over 14 characters, or a word over 10): 30/34, 2 lines (Library: 24/30, 3 lines).

## Screens
- Home: cover 280x384 fills its cell; title 280x184 (author 1 line, chapter 2); progress 280x96;
  Continue 280x88; passage 568x144; "Next"; two books 280x120 (cover 80).
- Library, 6 a page in strict reading order: current book 424x276 (cover 184x276), then five cells
  136x276 (cover 136x204 fills the cell, title 2 lines, status). Add books 280x64, pager 3 x 88x64.
  No cover: a typographic card. No books: one Add books tile 568x632 (LibraryEmpty).
- Reader: Home 136, title 328, bookmark 88. Contents 328x72 (chapter 2 lines), page info 232x72,
  scrubber 568x48, Search, Bookmarks, Type 184x52.
- Select: Explain 184 and four 88 tiles, 58 high.
- Explain: heading, Ask 184, answer 568x252, two follow-ups 280x88, Save and Close 280x72.
- Settings: heading, Resume (framed), four themes 136x108, lockscreen 184x216, four 184x104,
  two 280x100, Update 376, Remove 184, privacy line at the bottom.
- Quick: ground to 592; level bars of 24, empty ones outlined.
- Lock: candle bleeds off top and sides, trimmed at y 624; title, author, "60% left" on white.
- Passcode: candle 184, title 376x184, four PIN tiles, keys 184x112.

## Open
- #ddd needs checking on the Paperwhite itself.
- A long author is cut with an ellipsis on Home.
- Quick panel hides part of Home, so the engine must not take taps there.
