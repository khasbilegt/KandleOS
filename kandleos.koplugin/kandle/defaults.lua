--- KOReader settings the KandleOS look depends on. Set at every start, so that a Kindle which already has
--- settings gets them too. Each closes a way to a stock window or keeps one from being needed.
return function()
    local util = require("util")
    local s = G_reader_settings
    -- A failing lockscreen leaves the page on screen, not KOReader's "Sleeping" box (ui/screensaver.lua
    -- turns the message on again while no type is set, so set both).
    if s:hasNot("screensaver_type") then s:saveSetting("screensaver_type", "disable") end
    s:makeFalse("screensaver_show_message")
    -- No "Font size set to", "Frontlight enabled" and the like (Notification:notify).
    s:saveSetting("notification_sources_to_show_mask", 0)
    -- No flashing of stock buttons.
    s:makeFalse("flash_ui")
    -- No black block in the margin after a jump (Contents, a bookmark, a link).
    s:makeFalse("followed_link_marker")
    -- A footnote opens under the page (patches/links.lua) instead of turning to it.
    if s:hasNot("footnote_link_in_popup") then s:makeTrue("footnote_link_in_popup") end
    -- PDF and comics turn pages rather than scroll.
    s:saveSetting("kopt_page_scroll", 0)
    -- The globe key goes between English and Mongolian (patches/keyboard.lua). A choice saved as Russian by
    -- an earlier version becomes Mongolian.
    local chosen = s:readSetting("kandle_keyboard_layout") or s:readSetting("keyboard_layout")
    if chosen == "ru" then s:saveSetting("kandle_keyboard_layout", "mn") end
    -- KOReader's keyboard, should ours fail, has no Mongolian layout: English alone.
    local layouts = s:readSetting("keyboard_layouts")
    if not layouts or #layouts == 0 or util.arrayContains(layouts, "ru") then
        s:saveSetting("keyboard_layouts", { "en" })
    end
    if s:hasNot("keyboard_layout") or s:readSetting("keyboard_layout") == "ru" then
        s:saveSetting("keyboard_layout", "en")
    end
    -- The time zone, chosen or the Kindle's, before anything shows a time.
    require("kandle/clock").start()
end
