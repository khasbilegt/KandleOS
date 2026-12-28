--- On a Kindle with lockscreen ads KOReader leaves sleep to Amazon's screensaver, which KandleOS has stopped:
--- it says the Kindle supports none of its own, and ours would never show. In app mode Amazon's is there, and with ads
--- it keeps the sleeping screen: two would draw over each other.
return function(tools)
    if not require("kandle/system").supervised() or require("kandle/startup").app() then return end
    tools.wrap("device", "supportsScreensaver", function() return function() return true end end)
end
