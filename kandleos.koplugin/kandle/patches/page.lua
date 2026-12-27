--- The reading page: our fonts and type for each theme, the design's foot and bookmark mark in place of
--- KOReader's status bars and dog ear, and one quiet line at the end of a book.
local page = require("kandle/page_foot")
local log = require("kandle/log")
local theme = require("kandle/theme")
local root = require("kandle/env").root

local fonts_registered = false

local function register_fonts(cre)
    if fonts_registered then return end
    fonts_registered = true
    for _, name in ipairs(page.FONT_FILES) do
        log.try("font " .. name, cre.registerFont, root .. "/fonts/" .. name .. ".ttf")
    end
end

local function copy(value)
    if type(value) == "table" then return { value[1], value[2] } end
    return value
end

local KEYS = { "font_size", "font_base_weight", "h_page_margins", "t_page_margin", "b_page_margin", "embedded_fonts" }

local function pick(from)
    local out = {}
    for _, key in ipairs(KEYS) do out[key] = copy(from[key]) end
    return out
end

--- The theme's values without the font, or the font alone: they are read by different KOReader parts.
local function ours(font)
    local set = page.settings(theme.current())
    if font then return { font_face = set.font_face } end
    set.font_face = nil
    return set
end

local function decide(ui, current, stock, font)
    local set, record = page.decide(current, stock, ui.doc_settings:readSetting(page.RECORD), ours(font))
    ui.doc_settings:saveSetting(page.RECORD, record)
    return set
end

--- A theme picked while a book is open: give it the new page, in one rendering.
local function apply(reader)
    local UIManager = require("ui/uimanager")
    if not reader.rolling then return UIManager:setDirty(reader.dialog, "ui") end
    local Screen = require("device").screen
    local Event = require("ui/event")
    local document = reader.document
    local config = document.configurable
    local set = decide(reader, pick(config), reader.kandle_stock or {})
    for key, value in pairs(set) do config[key] = copy(value) end
    local face = decide(reader, { font_face = reader.font.font_face }, reader.kandle_stock or {}, true).font_face
    if face then
        reader.font.font_face = face
        document:setFontFace(face)
    end
    document:setFontSize(Screen:scaleBySize(config.font_size))
    document:setFontBaseWeight(config.font_base_weight)
    document:setEmbeddedFonts(config.embedded_fonts)
    reader.typeset.unscaled_margins = { config.h_page_margins[1], config.t_page_margin,
        config.h_page_margins[2], config.b_page_margin }
    local m = reader.typeset.unscaled_margins
    document:setPageMargins(Screen:scaleBySize(m[1]), Screen:scaleBySize(m[2]), Screen:scaleBySize(m[3]),
        Screen:scaleBySize(m[4]))
    document:setStyleSheet(reader.typeset.css, reader.styletweak:getCssText())
    reader:handleEvent(Event:new("UpdatePos"))
    UIManager:setDirty(reader.dialog, "partial")
end

return function(tools)
    -- Each wrapper keeps KOReader's behaviour when ours fails.
    local function after(module, method, fn)
        tools.wrap(module, method, function(original)
            return function(self, ...)
                local result = original(self, ...)
                log.try("page " .. method, fn, self, ...)
                return result
            end
        end)
    end

    tools.wrap("document/credocument", "engineInit", function(original)
        return function(self, ...)
            local cre = original(self, ...)
            log.try("page fonts", register_fonts, cre)
            return cre
        end
    end)

    -- Night turns the whole page over: have crengine turn the pictures first, as it does for night mode.
    tools.wrap("document/credocument", "drawCurrentView", function(original)
        return function(self, ...)
            local ok, turn = pcall(page.inverted)
            if not (ok and turn) then return original(self, ...) end
            local Screen = require("device").screen
            local before = Screen.night_mode
            Screen.night_mode = true
            local drawn, err = pcall(original, self, ...)
            Screen.night_mode = before
            if not drawn then error(err, 0) end
        end
    end)

    -- The book's type settings are loaded here, before anything sets them on the document.
    tools.wrap("apps/reader/modules/readerconfig", "onReadSettings", function(original)
        return function(self, config, ...)
            local rolling = self.ui.rolling
            local stock = rolling and pick(self.configurable)
            local result = original(self, config, ...)
            if rolling then
                log.try("page settings", function()
                    stock.font_face = G_reader_settings:readSetting("cre_font") or self.document.default_font
                    self.ui.kandle_stock = stock
                    for key, value in pairs(decide(self.ui, pick(self.configurable), stock)) do
                        self.configurable[key] = copy(value)
                    end
                    self.configurable.status_line = 1 -- crengine's top status line off
                end)
            end
            return result
        end
    end)

    tools.wrap("apps/reader/modules/readerfont", "onReadSettings", function(original)
        return function(self, config, ...)
            log.try("page font", function()
                local stock = self.ui.kandle_stock or {}
                local set = decide(self.ui, { font_face = config:readSetting("font_face") }, stock, true)
                if set.font_face then config:saveSetting("font_face", set.font_face) end
            end)
            return original(self, config, ...)
        end
    end)

    -- Three letters on each side of a hyphen, as the design breaks them.
    after("apps/reader/modules/readertypography", "onReadSettings", function(self)
        if not G_reader_settings:has("hyph_left_hyphen_min") then self.ui.document:setHyphLeftHyphenMin(3) end
        if not G_reader_settings:has("hyph_right_hyphen_min") then self.ui.document:setHyphRightHyphenMin(3) end
    end)

    tools.wrap("apps/reader/modules/readerstyletweak", "getCssText", function(original)
        return function(self, ...)
            local css = original(self, ...)
            local ok, rules = log.try("page css", function()
                if not self.ui.rolling then return end
                local current = theme.current()
                local font_px = require("device").screen:scaleBySize(current.size)
                return page.css(current, require("kandle/units").u(current.lh) / font_px)
            end)
            if ok and rules then return (css or "") .. "\n" .. rules end
            return css
        end
    end)

    require("kandle/hooks").set("theme_changed", function()
        require("ui/uimanager"):nextTick(function()
            local reader = require("apps/reader/readerui").instance
            if reader and reader.document then log.try("page theme", apply, reader) end
        end)
    end)

    -- The status bar stays loaded (others read its page count and percentage) but is never shown.
    local function hide_footer(self)
        self.view.footer_visible = false
    end
    after("apps/reader/modules/readerfooter", "init", hide_footer)
    after("apps/reader/modules/readerfooter", "applyFooterMode", hide_footer)
    tools.wrap("apps/reader/modules/readerfooter", "getHeight", function()
        return function() return 0 end -- or it would be added to the bottom margin
    end)
    -- A tap where the bar was turns the page.
    tools.wrap("apps/reader/modules/readerfooter", "TapFooter", function()
        return function() end
    end)
    tools.wrap("apps/reader/modules/readerfooter", "onToggleFooterMode", function()
        return function() return true end
    end)

    after("apps/reader/modules/readerview", "init", function(self)
        self:registerViewModule("kandle_page", page.new())
    end)

    tools.wrap("apps/reader/modules/readerdogear", "paintTo", function(original)
        return function(self, bb, x, y)
            if not log.try("bookmark mark", page.paintMark, bb, x, y) then return original(self, bb, x, y) end
        end
    end)
    tools.wrap("apps/reader/modules/readerdogear", "getRefreshRegion", function(original)
        return function(self)
            local ok, rect = log.try("bookmark mark", page.markRect)
            if ok then return rect end
            return original(self)
        end
    end)

    -- No dialog at the end: the foot says so, until the page changes.
    tools.wrap("apps/reader/modules/readerstatus", "onEndOfBook", function(original)
        return function(self, ...)
            local ok = log.try("end of book", function()
                local foot = assert(self.ui.view.view_modules.kandle_page)
                if G_reader_settings:isTrue("end_document_auto_mark") then self:markBook(true) end
                foot.end_page = self.ui:getCurrentPage()
                require("ui/uimanager"):setDirty(self.ui.dialog, "ui")
            end)
            if not ok then return original(self, ...) end
        end
    end)
end
