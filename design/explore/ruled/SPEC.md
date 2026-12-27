# Ruled grid, lines removed

The grid is still there, it is just not printed. Built by `gen.py` (`python3 -B gen.py SHOT_TOOL [Name ...]`).
`measure.py` reports what each step between screens has to change on the panel.

## The one rule about lines
A line is drawn only as the edge of a panel that covers part of something (3 units: quick panel at 504, Explain at 432). No dividers, no boxes, no outlined buttons, no keylines round covers, no outlined empty states. White space and shared columns do the separating.
Black marks that are not dividers: the 5 bar (current, on, or just touched), the rule under selected words, level bars.

## Hidden skeleton
- 600x800. Every cell starts and ends on a multiple of 72 down; the bottom row is 720-800 (asserted). Across, cells sit on multiples of 50 (asserted). Cells are the touch areas; they are never drawn.
- Contents start on shared columns. Thirds 24, 236, 448, each 128 wide (tabs, Library, setting values). Halves 24, 300 (Home, toggles, follow-ups). Quarters 24, 174, 324, 474, each 102 wide (themes, reader keys). The right edge is 576.
- Words are set from the left of their column. Centred only: keypad, passcode marks, level rows, candle, the pager count, the Night sample's Aa.
- Header words share one baseline. Related things sit closer together than unrelated ones: 4-8 inside a group, 20 or more between groups.

## Written for e-ink
- Fewer lines means less to erase and fewer straight ghosts. Things that repeat between screens (tabs, header row) stay in the same place.
- On every screen except Lock and Passcode the bottom row holds what you can do next: tabs, reader keys, selection keys, or Save and Close. It never moves to the finger and never covers a word, because page text ends at 704.
- Touch answer: the bar appears in the cell at once with a black and white update; then the new screen comes. On a tab it is already where the new screen needs it. On a toggle the touch flips the bar; the word On or Off follows. Lock has no bar: the wake flash is its answer.
- The bar: 5 high, 10 to 12 above its word (18 below the top of the cell; themes 24, toggles 30), from the left edge of the word, 128 wide (102 in quarters). It sits nearer to its own word than to anything above.
- A cell refreshes its own rectangle, 2 in from each side, so neighbours stay separate updates.
- A panel covers and never pushes. It closes on a skeleton line, and hides whole lines of text, never part of one. The quick panel is 72-504 and shares the clock row with Home.
- Controls are black and white. #999 is only for a key with nothing to do.
- Black areas on daily screens: covers, the one primary arrow, levels, the Night sample. Lockscreen: flash on sleep and wake.
- No fades, scrolling or spinners. Waiting is still text in the cell that asked. Lists turn in pages.
- Clean flash only at a natural pause: chapter start, sleep, leaving a screen of covers.
- Unproven until seen on the device: ghosting, speed, Night (it uses other updates), the built-in page sweep.

## What can be touched
- Bold sans, an icon, or an arrow. An arrow follows its own words by 8; in Settings, one per full-width row, it stands at 576. Nothing else is bold sans (exception: the lock percentage, a figure).
- Obvious by form: book covers, theme samples, scrubber and levels.
- Reading is regular: serif for words of the book and for values, 500 sans for small facts.
- One primary action: 26 bold word and a black block 102x56 with an arrow at the right edge.
- Targets 72x56 at least (asserted). Gap: Lock is one touch area with no label (wakes).

## Ink and type
- #000, #fff; #999 for a dead key only. Rank comes from size and weight, not from grey.
- Piazzolla: Home title 54/62 only if the whole title fits one line of 276, else 34/40, 3 lines; Lock 44/52 up to 14, else 32/38; headings 32; empty screens 46; chapter 24/30; setting value 24/32; clock 32; page 21/32; answer 20/30.
- Sofia Sans Semi Condensed: digits 46; lock percentage 56; action 26; tabs and setting names 21; small facts 17-20.
- A cover made of words: title 26/32, or 19/25 if its longest word would not fit 128; 4 lines, author 2.
- Long text: Library and Lock titles 2 lines, passcode title 1 line, chapter over the scrubber 1 line, author 1 line with ellipsis, chapter on Home 2 lines, next books 1 line.

## Screens (y)
- Home: clock row 0-72 (opens the quick panel) | cover 232x348 and title, set to the foot of the cover | Continue 432-504 | quote 504-648 | two next books 648-720 | tabs.
- Library: filters 0-72 | six books, cover 128x192, what is left at one height under it, then the title | pager 648-720 | tabs. No cover: title and author stand at the foot of the picture's place. Empty: name, message, Add books 648-720.
- Settings: head | themes 72-216 (bar, name, sample) | seven rows of 72, name at 24, value at 236, arrow at 576 | tabs. The AI key and what is sent to the AI service are on the AI service screen; Remove KandleOS is in Software update.
- Quick: clock row | Light, Warmth 72 each | Wi-Fi, Airplane 216-360 | Sleep, Restart 360-504 | edge. Close is the cross in the clock row, where the panel was opened. Levels: a block for each step, a taller one where the level is, a dot for each step above.
- Reader: Home, title, bookmark | page | chapter, scrubber, times 576-720 | four keys. Scrubber: black for what is read, a block where you are, a dot for each chapter to come.
- Select: five words in the bottom row, first at 24, last to 576, equal gaps. Explain: head, answer 72-360, two follow-ups 360-432, edge, page with the selection, Save and Close in the bottom row.
- Lock: candle 0-576 | title and percentage | "if found". Passcode: candle | marks 144-216 (square given, dot to come) | keypad 144 high, last row 648-800.
- Skeleton: the hidden lines and the touch answer. A reference board, not a screen.

## Not drawn
AI service with the key and the privacy sentence, restart confirm, Software update (with Remove and its confirm).
