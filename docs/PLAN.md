# Architecture and plan

## Architecture

- **One plugin**, `kandleos.koplugin`, holds all of KandleOS. No userpatches, no fork of KOReader.
- **All overrides sit in one compatibility module** that checks each KOReader method exists and falls back to the stock screen if it does not.
- **Private KOReader copy** in each release, `/mnt/us/kandleos/a/koreader` and `b/koreader`. An existing `/mnt/us/koreader` is never touched. Its own updater is disabled.
- **Pinned build**: nightly `2026.07.2-439-g7bf98a8` or the first stable release containing it. Stable v2026.07.1 does not check HTTPS host names and lets Amazon's status bar draw over KOReader on newer firmware.
- **AI** runs in a forked subprocess that streams through a pipe. The answer sheet opens once, at the size of the answer; a longer answer adds pages as it arrives. `verify = "peer"` and the bundled CA file are always set explicitly.
- **Licence**: AGPL-3.0, because it extends KOReader.

## Screen rules

- Paperwhite 11: 1236x1648. Paperwhite 12: 1264x1680. Both 300 ppi. Read the size at run time.
- Design grid: 600 x 800 units. One unit is a 600th of the screen's width (`kandle/units.lua`; `Screen:scaleBySize` rounds up).
- 16 greys, no hardware dithering. Touch targets at least 48 units. No hardware buttons, so every screen shows a way back.
- Refresh: `ui` for controls, `partial` for book pages, `flashui` to clear ghosting.
- Only one of FileManager and ReaderUI is alive at a time, so Home is rebuilt on each return and state lives in modules.

## Safety

- KandleOS starts at boot. The hook is minimal, never respawns blindly, and hands over to Amazon's system after repeated failed starts or when a `SAFE` file exists. Design: `docs/SYSTEM-LAYER.md`.
- Boot start is switched on only after KandleOS has run well on that device when started by hand.
- **Amazon's system stays as a hidden recovery option** (decided 2026-12-23). Its files are never deleted. Later work makes it unnecessary day to day: file transfer inside KandleOS, unneeded Amazon services switched off in a way that can be undone, and its startup logo replaced if that proves safe.
- No kernel or bootloader changes. No `.bin` files at the storage root.
- Refuse to start while another KOReader is running. Restore Amazon's processes and the passcode flag on exit, and again at the next start if a crash skipped it.
- After three crashes in a row, two starts that never become healthy, or when a `SAFE` file exists, the supervisor starts Amazon's system. Only when KandleOS is started by hand inside plain KOReader does the plugin's own safe mode apply.
- Recovery from a freeze: hold the power button for 40 seconds, then tap at the start-up prompt to get Amazon's system.

## Milestones

1. **Design**: every version 1 screen at device size.
2. **Reading slice**: open, Home, Library, read an EPUB, controls, lockscreen, exit. Runs in the desktop emulator with screenshot tests.
3. **AI and phone page**: Explain, Translate, Ask; books, keys and photos from the phone.
4. **System layer**: boot start, crash supervision, fallback, sleep and power button, Wi-Fi setup, USB transfer, passcode, low battery, restart into Amazon's system.
5. **Install**: read-only device check, then packaged install, update and uninstall.
6. **On the device**: started by hand first, lockscreen test, full walkthrough, then boot start.

## To settle on the device, before installing

1. Does KOReader's own cover lockscreen survive five minutes of sleep? Ads or [issue 16582](https://github.com/koreader/koreader/issues/16582) could block it.
2. Settled 2026-12-23: Paperwhite 11, firmware 5.19.2, hard float, updates blocked, passcode off, no ads folder, 5.9 GB free, scripts in `documents/` start from Amazon's library.
3. Launch and exit of the pinned build beside the existing one.
4. An AI request with a wrong-host certificate must fail.
5. Settled 2026-12-23: macOS mounts it as a USB drive.
