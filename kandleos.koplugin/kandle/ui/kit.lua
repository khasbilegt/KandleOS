--- Everything in the widget kit, in one table.
local kit = {}
for _, name in ipairs({ "canvas", "box", "text", "icon", "tap", "key", "rule", "tabs", "screen_head", "leader_row",
    "choice_bar", "segmented", "pager", "cover", "book", "book_cell", "status_bar", "scrubber", "screen", "sheet",
    "contents_row", "text_field" }) do
    kit[name] = require("kandle/ui/" .. name)
end
return kit
