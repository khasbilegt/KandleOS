--- The keyboard's keys, read by patches/keyboard.lua. A row is the string of its keys.
--- Widths in design units: `span` is the widest row, `gap` lies between keys, `cap` is a key's width
--- (by default as many as `cols` in the span). The third row stands between Shift and Delete.
return {
    order = { "en", "mn" }, -- what the globe goes through
    en = {
        span = 525, gap = 5, cap = 48, abc = "ABC",
        rows = { "qwertyuiop", "asdfghjkl", "zxcvbnm" },
        upper = { "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM" },
    },
    -- All 35 letters have a key of their own.
    mn = {
        span = 588, gap = 3, cols = 13, abc = "АБВ",
        rows = { "фцужэнгшүзкъ", "йыбөахролдпе", "ячёсмитьвющ" },
        upper = { "ФЦУЖЭНГШҮЗКЪ", "ЙЫБӨАХРОЛДПЕ", "ЯЧЁСМИТЬВЮЩ" },
    },
    -- The second page. With "?" in the bottom row, every printable ASCII mark is on one of its two halves.
    symbols = {
        span = 525, gap = 5, cap = 48,
        rows = { "1234567890", "-/:;()$&@\"", ".,!'«»…" },
        upper = { "[]{}#%^*+=", "_\\|~<>`€£₮", ".,!'—№°" },
    },
}
