--- On a Kindle with lockscreen ads KOReader leaves sleep to Amazon's screensaver, which KandleOS has stopped:
--- it says the Kindle supports none of its own, and ours would never show.
return function(tools)
    if not require("kandle/system").supervised() then return end
    tools.wrap("device", "supportsScreensaver", function() return function() return true end end)
end
