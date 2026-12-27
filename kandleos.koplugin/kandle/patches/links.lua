--- Links in a book. A footnote opens under the page in our type, a web address as our sheet with a code
--- for a phone, and a link to a loose file on the storage says it cannot be opened.
local log = require("kandle/log")

--- The fonts are named as files of the directory the text is opened with.
local function footnote_css(family)
    local face = family == "sans" and "Commissioner" or "Piazzolla"
    local italic = family == "sans" and "Regular" or "Italic"
    local function font(style, file)
        return ("@font-face { font-family: 'KandleNote'; src: url('%s-%s.ttf'); %s}\n"):format(face, file, style)
    end
    return font("", "Regular") .. font("font-style: italic; ", italic) .. font("font-weight: bold; ", "Bold")
        .. "body { font-family: 'KandleNote'; text-align: left; line-height: 1.4; }"
end

return function(tools)
    tools.wrap("apps/reader/modules/readerlink", "onGoToExternalLink", function(original)
        return function(self, url, ...)
            local ok, sheet = log.try("link sheet", function()
                return require("kandle/router").open("link", { url = url })
            end)
            if ok and sheet then return true end
            return original(self, url, ...)
        end
    end)

    -- Also where "mailto:" and other unknown kinds end up.
    tools.wrap("apps/reader/modules/readerlink", "openFileFromLink", function(original)
        return function(self, ...)
            local ok = log.try("link to a file", function()
                require("kandle/ui/notice").show(require("kandle/gettext")("This link cannot be opened"))
            end)
            if ok then return true end
            return original(self, ...)
        end
    end)

    -- A PDF's link: go, without KOReader's box around it first.
    tools.wrap("apps/reader/modules/readerlink", "showLinkBox", function(original)
        return function(self, link, allow_footnote_popup)
            if link and link.lbox then return self:onGotoLink(link.link, false, allow_footnote_popup) end
            return original(self, link, allow_footnote_popup)
        end
    end)

    -- The footnote window keeps its ways (tap outside or swipe down closes, swipe left follows).
    tools.wrap("ui/widget/footnotewidget", "init", function(original)
        return function(self, ...)
            local theme = require("kandle/theme")
            local units = require("kandle/units")
            local Screen = require("device").screen
            log.try("footnote", function()
                units.init(Screen:getWidth(), Screen:getHeight())
                local current = theme.current()
                self.css = footnote_css(current.family)
                self.doc_font_size = Screen:scaleBySize(current.size)
            end)
            -- KOReader gives the text no directory: it is the class's default while this note is laid out.
            local Scroll = require("ui/widget/scrollhtmlwidget")
            local before = Scroll.html_resource_directory
            Scroll.html_resource_directory = require("kandle/env").root .. "/fonts"
            local ok, result = pcall(original, self, ...)
            Scroll.html_resource_directory = before
            if not ok then error(result, 0) end
            log.try("footnote", function()
                local group = self.container[1]
                if group.ignore then group = group[1] end
                group[1].dimen.h = units.u(theme.size.edge) -- the rule, as on our sheets over a book
                -- Grown upwards to end between two lines of the page, so that none is cut in half.
                local reader = require("apps/reader/readerui").instance
                local height = self.container:getSize().h
                local _, top = require("kandle/ui/reader_overlay").edges(reader, nil, height / units.scale())
                local more = Screen:getHeight() - height - units.u(top)
                if more > 0 then
                    table.insert(group, 2, require("ui/widget/verticalspan"):new{ width = more })
                    group:resetLayout()
                    local centre = self.container[1]
                    if centre.ignore then centre.dimen.h = centre.dimen.h + more end
                    self.height = self.height + more
                end
                self.container.invert = theme.hex("paper") == "#000000"
                -- A long hold in the note would look the words up on Wikipedia, in KOReader's window.
                local release = self.ges_events and self.ges_events.HoldReleaseText
                if release then
                    release.args = function(text)
                        if not self.dialog then return end
                        self.dialog:handleEvent(require("ui/event"):new("LookupWord", text, nil, nil, nil, nil,
                            function() self.htmlwidget.htmlbox_widget:scheduleClearHighlightAndRedraw() end))
                    end
                end
                self.kandle_dressed = true
            end)
            return result
        end
    end)
end
