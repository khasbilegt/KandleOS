# System layer

How KandleOS starts and runs the Kindle (Paperwhite 11 and 12, already jailbroken). **On a device, the start by hand (stage 1), the USB test of the hook (stage 2: the start was held for a minute, the storage was visible on the computer meanwhile, Amazon's home screen followed) and one start by the hook (stage 3: Library, reading, sleep and wake, then the hand-over to Amazon's home screen in about 2 minutes) have run, all on 2026-12-23.** By hand: KandleOS worked, but after Exit Amazon's sleep wallpaper showed instead of its home screen ([Handing back](#handing-back)). Since 2026-12-24 the hook starts KandleOS at every start (stage 4), and updates come over Wi-Fi. The scripts in [`system/`](../system) are tested against a fake Kindle with stub commands (`python3 dev/system_test.py`, needs Docker; it uses dash, not the Kindle's busybox sh).

There are two ways to run it, from one package and with the same data: **full mode** (the hook starts KandleOS in place of Amazon's interface) and **app mode** (tapped in Amazon's library, beside its interface). Both run on a Paperwhite 11 with firmware 5.19.2 (app mode since 2026-12-28).

Sources: `J/` = Amazon's start-up jobs from the PW5 5.19.2 update (read, not committed; PW6 and other firmware unchecked); `KO/` = KOReader source.

## Decision

- One file is written to the system partition: `/etc/upstart/kandleos.conf`. No Amazon file is edited.
- It holds Amazon's `lab126_gui` job (`J/lab126_gui.conf:1`) before it starts. Upstart waits for a task run on `starting` ([manual](https://github.com/chromium-full-mirror/chromiumos_third_party_upstart/blob/chromeos-1.13/init/man/starting.7)), so Amazon's Home and Java interface never start. When the task ends, for any reason, they start: that is the fallback. Finding no project that holds a whole session this way, we treat it as unproven.
- Trade: the jailbreak's `emergency.sh` needs no system write but runs after Amazon's interface is up, so it is rejected. The price is that a start-up which hangs holds the boot until it is forced to restart.
- Amazon's boot logo and progress animation still show before KandleOS. If holding the job fails on a device, the alternative (start beside `lab126_gui`, then stop `framework` and `kppmainapp`) may flash Amazon's screens. That needs the owner's decision.
- Boot order: bootloader, kernel, Amazon's services, storage, touch, power, X (`J/ekart_setup.conf:1`), then `starting lab126_gui`, where the hook runs.

- App mode does what KOReader's own start script does without `--framework_stop`: Amazon's interface keeps running and is only kept from drawing. Closing KandleOS needs no restart.

## App mode

[`system/tap.sh`](../system/tap.sh) ("KandleOS" in Amazon's library) runs [`system/try.sh`](../system/try.sh), which chooses the release, copies the supervisor to `/var/tmp` and leaves the tapped script, since the library kills what it started. After 2 seconds (the library draws once more) it runs `session.sh SLOT app`. That quiets Amazon's interface first and draws the opening picture half a second later: drawn before, the search bar of Amazon's home screen came back over it (seen on the device, 2026-12-28).

| | Full mode | App mode |
|---|---|---|
| Amazon's interface (`lab126_gui`) | held, or started when we end | runs all the time |
| kept from drawing by | not being there; blanket's modules unloaded | `pillow disableEnablePillow disable`, `awesome` paused |
| stopped, and started again at the end | `statusbar`, `kb` (they start with the interface) | those of `statusbar`, `stored`, `webreader`, `kfxreader`, `kfxview`, `todo`, `tmd`, `rcm`, `archive`, `scanner` that were running (`/var/tmp/kandleos.jobs`) |
| the reader's environment | `STOP_FRAMEWORK=yes` | `STOP_FRAMEWORK=no`, `KANDLEOS_APP=1` |
| leaving | Amazon's interface starts, about 2 minutes | our page is wiped, since Amazon's bars are drawn before its library, then `appmgrd start app://com.lab126.booklet.home`: the library at once |
| restart, turn off | give back, then `reboot` or `poweroff` | the other way round: woken first, Amazon's interface draws its bars over our last page (seen on the device, 2026-12-28). `awesome` goes on after 10 seconds in case the stop waits for it; if nothing has stopped 2 minutes later, the library opens |
| an update | restart of the Kindle | the new release is opened the way a tap opens it |

Nothing is written to the system partition, and the Kindle's next start is whatever it was before. Refused while Amazon's passcode is on (nothing would put it back after a power loss) or another KOReader runs. A release from before 1.0.0 cannot be opened this way.

**Settings > Start-up** (`kandle/startup.lua`) writes `mode` (`on`, `off`), which the hook reads. It never installs the hook: the first time, that is the tap on "KandleOS boot 3". Before it writes `off` it makes sure that "KandleOS" is in `documents/`, the way back in. Choosing KandleOS removes a `SAFE` file, which would undo the choice, and clears the failure count. The choice counts from the next start, so a restart right after it is enough, from either mode (`dev/session_test.py` does both with the real app).

## Files

| Where | What |
|---|---|
| `/etc/upstart/kandleos.conf` | the hook; written by install, removed by uninstall, never by updates |
| `/var/local/kandleos/` | `mode` (off, usb, once, on), `slot` (a, b), `trial` (previous slot), `tried-hand` (the release on trial that `try.sh` has started once), `fails`, `last-boot` (the hook has had its turn this boot), `passcode`, `pin-ok`, `key-secret` (opens the stored AI key; root only, removed with the key). No logs here |
| `/mnt/us/kandleos/` | the scripts and a README |
| `/mnt/us/kandleos/a/`, `b/` | one release each: `koreader/` with the plugin, `session.sh`, `picture.sh`, `release`; after an update also `ready`, and `switched` once it has been switched to |
| `/mnt/us/kandleos/data/` | settings and logs (`KO_HOME`, `KO/datastorage.lua`), outside the releases; also the updater's `kandleos-update` (what the last one came to) and `kandleos-update-inbox/` |
| `/mnt/us/kandleos/SAFE`, `RETRY` | made by the person: stay on Amazon; clear the failure count |

`python3 dev/package.py` builds `.dev/dist/kandleos-<version>.zip`, to unpack on the Kindle's storage: that folder with slot `a`, from a pinned KOReader `kindlehf` build in `.dev/kindle/`. The zip has no `data/`: `session.sh` copies `settings.default.lua` there on a first start, so unpacking it again over an existing folder keeps the settings (replacing the folder does not). Its `a/` carries a file `usb`, which no update has.

## Start-up hook

[`system/kandleos.conf`](../system/kandleos.conf), in this order:

1. Put Amazon's passcode flag back if a run that never finished removed it.
2. Act once per boot (`last-boot`): if Amazon's job is started again later, it stays Amazon's.
3. Stop unless `mode` is `on`, or `once` and it could be set to `off`.
4. Stop if Amazon's passcode is set and there is no `pin-ok`.
5. Count the attempt, before anything that could hang. A damaged count is read as two failures.
6. Wait up to 30 s for the storage; then `SAFE` and `RETRY` (only if the file could be removed).
7. Go back to the previous release if a new one has failed once, removing `trial` last, so that a power cut on the way leaves it to be done again. Then the limit of two failures.
8. Offer 3 seconds to tap for Amazon's system. The pictures (`art/boot`, drawn by `dev/scenarios/boot_pictures.lua` at the Paperwhite 11's 1236x1648) are shown by `picture.sh`, in the background. The engine's `fbink` is built without image support (read from its strings), so `picture.sh` draws with Kindle's `eips -g` (`-f -g` to flash), which works on firmware 5.19.2. The plain text is written only when the picture is missing or empty, or `eips` could not run; other exit codes are only logged. Every `eips` line is padded, since `eips` writes over only as many characters as it is given.
9. Run the supervisor from a copy in `/var/tmp`. If the supervisor itself is killed, run its `restore` step.

Leaving for a reason that is not KandleOS's fault (tap, `SAFE`, missing storage) does not count as a failure.

## Supervisor

[`system/session.sh`](../system/session.sh) replaces `koreader.sh`, which is never used to start KandleOS: its `--framework_stop` would stop the job we hold, and it has no exit trap (`KO/platform/kindle/koreader.sh:219-233`, `:373-438`). If another KOReader is running it does nothing. It copies `koreader.sh` to `/var/tmp` without running it, because KOReader compares the two at every start (`KO/reader.lua:227`). On every other way out it stops the reader, resumes the paused processes and puts the passcode flag back. On a first start, or where the settings file and its backup are empty, it copies `settings.default.lua` into `data/`. Where `/var/local/system/tz` exists it exports `TZ`; a zone chosen in KandleOS (`data/kandle_tz`, written by `kandle/clock.lua`) takes its place. The app sets `TZ` again itself at every start.

### Handing back

Before 1.0.0, `try.sh` stopped `lab126_gui` and had to end with a full restart of the Kindle: after a second start of Amazon's interface in one boot the test device showed its wallpaper and later a white screen, and a restart cured it (2026-12-23, cause not proven). App mode does not stop it, so nothing is started twice. (`session.sh SLOT hand` is still there for a `try.sh` from before.) From the hook the interface starts for the first time in that boot, so it is left as it was; on the device its home screen came after about 2 minutes.

A wallpaper after a restart is not a fault: the test device also showed it after a plain restart from Amazon's own menu. One press of the power button leaves it.

The cause of the wallpaper is not proven. Suspects: powerd was in a sleep state when `lab126_gui` started (Amazon's `framework_setup` is reported to send `goingToScreenSaver` then), or `blanket load screensaver` while giving back. So the supervisor, after giving back and before Amazon's interface starts, presses the power button once if powerd says it is asleep (`screenSaver`, `readyToSuspend`, `suspended`). The press is a toggle: never while awake, never after `lab126_gui` starts. It is skipped on restart, power off and TERM, INT or HUP, since a shutdown arrives as a signal; then nothing is logged before `give_back` either. After a supervisor killed with SIGKILL, `restore` does press.

`data/try.log` holds powerd's state `before give_back`, `after give_back` and `handing back` (after the press, if any). To read it after a hand-back:

- `before give_back` awake and `after give_back` asleep: the blanket line (or something in the same step) put it to sleep.
- asleep already `before give_back`: the blanket line is not why powerd slept.
- awake in every line and still the wallpaper: powerd's state does not explain it. The blanket line stays a suspect until a run without it shows the difference.

What it needs from the plugin (`kandle/system.lua`, `features/heartbeat.lua`):

- change `/var/tmp/kandleos.beat` every 10 s from the screen loop;
- create `/var/tmp/kandleos.touched` on the first handled tap;
- to leave, write `stock`, `reboot` or `off` to `/var/tmp/kandleos.action` and quit;
- under `KANDLEOS_SUPERVISED`, drop its own strike count and never fall back to bare KOReader.

- **Healthy:** 6 beats and a tap, or a request from the menu. Only then is the failure count cleared. So two restarts or power-offs within the first minute, or before any tap, lead to Amazon's system.
- **Hang:** no new beat for about 3 minutes of running time: the reader is killed, which counts as a crash.
- **Crash:** any exit without a request. It is restarted twice within 10 minutes; the third goes to Amazon's system.
- **Exit code 85:** restart KandleOS, not counted as a crash if that run had beaten. More than 5 restarts without a good start go to Amazon's system.

## Amazon's jobs while KandleOS runs

| Jobs | State |
|---|---|
| dbus, lipcd, powerd, deviced, wifid, cmd, appmgrd, X, blanket | run; blanket's splash and screensaver unloaded |
| volumd, awesome | paused |
| lab126_gui, framework, framework_setup, kppmainapp, pillow, content packs, readers, store, scanner, jobs waiting for `framework_ready` | never start |
| statusbar, kb | stopped by us; they start by themselves when `lab126_gui` has started (their start line, read on the Paperwhite 11) |
| otaupd, otav3 | disabled by the jailbreak's rename; checked each start |
| other services started by `lab126` (including todo, tmd) | left alone, so none hits Upstart's restart limit; revisit after measuring |

Bluetooth audio is not in version 1. The jailbreak's `kmc.conf` waits for `framework_ready` (jb.sh `kmc.conf:5-6`), so `emergency.sh`, KUAL and its repairs are unavailable while KandleOS runs.

## Duties

| Duty | Provided by | We must write or check |
|---|---|---|
| Power button, sleep, wake, cover | powerd events; KOReader answers as the framework (`KO/frontend/device/kindle/device.lua:366-383`) | missed-wake refresh; a separate stand-in only if the button fails |
| Lockscreen | KOReader screensaver hooks | our styles; check Amazon's screensaver stays away; ad models may block it |
| Frontlight, warmth | powerd through KOReader | verify on PW6 |
| Wi-Fi | wifid; KOReader joins networks | our screen, forget network, hidden network, off in sleep, retry on wake; Add books is built ([below](#wi-fi-add-books)) |
| Clock, time zone | Amazon's clock; our time zone screen | correcting a wrong time is not built: Amazon's system has to do it |
| Battery | KOReader level | low warning, save and sleep; who powers off at empty is unknown |
| Restart, power off | nothing: KOReader offers neither on Kindle (`KO/frontend/device/generic/device.lua:142-143`) | built: Settings > Restart or turn off writes `kandleos.action` |
| Updates to Amazon's firmware | jailbreak rename | checked each start; phone page refuses `.bin`; a factory reset re-enables updates. Start also trims the telemetry queue behind a [known boot loop](https://github.com/KindleModding/jb.sh/releases/tag/2.7.0) |
| Safe mode | the supervisor | under `KANDLEOS_SUPERVISED` the plugin drops its own strike count and never falls back to bare KOReader |

## Passcode

- Version 1 boot start stays off while Amazon's passcode is set and KandleOS has no PIN (`pin-ok`). Amazon's check never runs when we hold the job (`J/framework_setup.conf:124`).
- Not built: a KandleOS PIN, to be asked for at start and wake, with file transfer off while locked. Nothing creates `pin-ok` yet. It deters casual access only: nothing is encrypted, and tap-to-skip or `SAFE` reaches Amazon's system.
- Amazon's flag is removed while we run (`koreader.sh` does the same) and put back by the supervisor, and again by the hook after a crash or power loss. Without the hook nothing covers a power loss, so `try.sh` refuses while a passcode is set.

## USB

- KOReader pauses Amazon's USB handling (`koreader.sh:322-326`), so the computer sees nothing unless we act.
- MTP models: adapt [kindlemtp](https://github.com/danihrndzld/kindlemtp.koplugin) (AGPL-3.0); its 5.19+ path is untested on a device.
- If a model uses drive mode: the computer takes the storage we run from. It needs its own mode that stops the reader and runs from `/var/tmp`; until built, use "Restart into Amazon's system".
- Until then books can come over Wi-Fi ([below](#wi-fi-add-books)), with no cable and without leaving KandleOS. KandleOS updates come the same way ([Updates and rollback](#updates-and-rollback)).

## Wi-Fi: Add books

The receiver itself (address, code, firewall rules) works on the test device, where Software update and the AI key's page use it. Sending books has been tested only in the emulator, so the sleep timer and names on FAT are unproven.

- The screen turns Wi-Fi on, leads to our Wi-Fi screen when there is no connection, and turns Wi-Fi off on leaving if it was off before, and at the next start if KOReader died with the screen up.
- An HTTP server in a child process listens on the first free port of 8780 to 8783, only while the screen is up. It stops on leaving, before sleep, after 10 minutes without a touch or upload, after 5 s without Wi-Fi, and by itself if KOReader is gone.
- Kindle only: it adds two `iptables` rules for that port (INPUT and OUTPUT) and removes the same two. A note in the data directory's `cache/` lets the next start remove the rules and half files a power cut left; until then they stay. `session.sh restore` removes them too, after a killed supervisor.
- A request needs the link's token (the QR code) or the 4-digit code. Five wrong codes lock out the address that sent them; twenty from all addresses together disable the code. One address holds at most 8 of the 24 connections. Someone with several addresses can still get in the way, but not in. Only book types are accepted, nothing is listed or downloaded, names are cut to 200 bytes and never overwrite, 100 MB stays free. **Nothing is encrypted**: use a trusted network.
- While it runs, KOReader's auto-suspend is paused and powerd's sleep timer is reset every minute, except while charging and not yet full. The power button still sleeps.
- Not built: the lock on file transfer while a KandleOS PIN is asked for (there is no PIN yet).

## Updates and rollback

A new release comes over Wi-Fi as a signed package, sent from the computer ([DEVELOPING.md](DEVELOPING.md#sending-an-update)). The test device, a Paperwhite 11, has been updated this way since version 0.3.1. Falling back to the old release has run only in the emulator and against the fake Kindle (`python3 dev/update_test.py` does the whole way: package, screen, install, switch, fall back). The hook is never changed by an update; a change to it needs the USB package. The scripts at the top of `/mnt/us/kandleos` come along in the release's `top/` folder, and `session.sh` puts them in place, one renamed file at a time, once the release has had a good start and is no longer on trial.

**A release** is one slot: `koreader/` (with the plugin), `session.sh`, `picture.sh`, `top/` and `release` (the version on line 1, the build, UTC seconds when packed, on line 2).

**The package** `kandleos-<version>-<build>.kandle` is three lines (`KANDLEOS-UPDATE 1`, an Ed25519 signature in base64, the manifest's length in bytes), the manifest, then the bytes of its `+` files in manifest order. Signed: `KandleOS update 1` and a newline, then the manifest. The manifest is `version X`, `build N` and `<sha256> <size> <+|=> <path>` for every file of the slot; `=` files are copied from the running slot once their checksum matches. The Kindle holds the public key (`kandle/update_key.lua`).

**The app** (`kandle/update.lua`, `kandle/update_install.lua`) checks the signature first, unpacks into the other slot's `.new`, reads every file back, writes `ready` last and renames. The running slot is only read. It takes nothing while the running release is on trial, since the other slot is then the way back.

**From GitHub** (Settings, Software update; `kandle/releases.lua`, `kandle/fetch.lua`). A child asks `api.github.com` for the releases of `khasbilegt/KandleOS`, over TLS with the certificate checked, and keeps versions, builds, notes and addresses in `data/kandleos-releases.json`. Once a day while Wi-Fi is on already (it is never turned on for this; can be switched off), and when asked. Nothing is downloaded or installed without a tap. Downloads go only to GitHub's own hosts, also after a redirect, and into the same inbox as below: what decides is still the signature, not where the package came from. The small package is taken first, and the full one by itself when an engine file differs.

**From the computer** (Software update, Send from a computer; `screens/software_update.lua`) the screen turns Wi-Fi on, shows an address and a code, and takes one `.kandle` file of at most 400 MB through the receiver ([below](#wi-fi-add-books), same token, code and firewall rules; no page for a phone). The package is saved whole before its signature can be checked, so someone holding the code can fill up to 400 MB until it is refused and removed. Checking and copying run in a forked child; leaving or sleep stops it and removes the half slot. Then it offers Restart now, Later, or Send another (the new one takes the waiting one's place). A release is offered until `session.sh` has switched to it (`switched` in its slot), not merely until Restart now was tapped. Where no update can be taken at all, the screen says why without turning Wi-Fi on. A power cut can leave half a slot or package behind until the next try, and one right after the old slot is removed leaves no previous release until the next update.

**The switch.** The app writes the action `update` and ends. The supervisor checks that no trial is open and that the other slot has `ready`, `release`, `session.sh` and `koreader/reader.lua`; if not, it starts the reader again. Otherwise it writes, each synced and each renamed into place on `/var/local`:

1. `fails` 0 (and `tried-hand` is removed, so the same release sent again has its start)
2. `trial`: the current slot
3. `slot`: the other one

then marks the new slot `switched` and restarts the Kindle. A power cut after any single write leaves a release that starts (tested by killing everything after each one): the old one until `slot` is replaced, the new one on trial after.

**Falling back.** A good start of the new release removes `trial`. If its first start is not good (it crashes three times, hangs, is incomplete, or is restarted before the first tap), that start ends in Amazon's system, and the next one returns to the old release and stays there. A tap for Amazon's system or `SAFE` during that first start does not count against it.

| Hook | After the update's restart |
|---|---|
| `on` | the new release, on trial |
| `once`, `off`, `usb`, or no hook | Amazon's system (`usb` after its test); the new release is on trial at the next start by hand |

While a release is on trial and both slots are there, `install.sh` (`usb`, `once`, `on`) leaves `slot`, `trial` and `fails` as they are, so arming the hook keeps the way back. A release that lacks `session.sh` or `koreader/reader.lua` is not gone back to, and with nothing on trial `a` is taken instead of it. With nothing on trial, `install.sh` and `try.sh` also move from `b` to `a` when `a` is a USB package (`usb`) with a later build than `b`.

In app mode no start counts failures. The supervisor itself goes back to the old release when a release on trial gives up. A release that never gets that far (its `session.sh` does not run, the touch panel is dead, the Kindle had to be forced off) has one start: the next `try.sh` goes back, and so does one that finds files of it missing. Switching the Kindle off during that first start, before six beats and a tap, counts as a failed one.

`kandleos.conf` and the files in `taps/` reach a Kindle only with a USB package (and, for the hook, `install.sh`).

The supervisor already on a Kindle from before updates does not know the action `update` (it would count a crash), so the first release that can update comes over USB. Settings are shared by both slots, so a release must not make them unreadable to the previous one. KOReader's own updater has no effect: only `koreader.sh` applies its downloads.

## Install and uninstall

- [`system/install.sh`](../system/install.sh) takes `usb`, `once`, `on` or `off`. It refuses, saying why, if: `/proc/cmdline` has `androidboot.veritymode` or cannot be read; `lab126_gui.conf` lacks the expected start line; `/etc/upstart/functions` does not emit with `--no-wait` (a waiting emit could stall boot while we hold; older models do, so 5.19.2 is inference); `otaupd` or `otav3` is not renamed ([jb.sh](https://github.com/KindleModding/jb.sh) does that); the firmware is not hard float; a packaged file is missing; a passcode is set without `pin-ok`. It reports firmware and free space.
- It writes `/var/local` with `mode` off, then `mntroot rw`, copies the hook to a temporary name, renames it, reloads Upstart, `mntroot ro`, and confirms read-only in `/proc/mounts` (it has [silently failed](https://github.com/rorar/kindle-devkit/blob/HEAD/package/appkit/appkit.sh)). `mode` is set last, so any failure leaves KandleOS off. An identical hook is not written again. It takes effect at the next start.
- [`system/uninstall.sh`](../system/uninstall.sh): `mode` off, remove the hook the same way, put the passcode flag back, delete `/var/local/kandleos`, `/mnt/us/kandleos` and our files to tap in `documents/`; then restart. Books stay. It refuses while KandleOS is running. A firmware update should remove the hook, and a factory reset may keep it (neither verified); with its state or files gone it does nothing.

## Failures

| What happens | Result | By hand |
|---|---|---|
| reader crashes or hangs | two restarts, then Amazon's system | none |
| two starts never healthy | Amazon's system | `RETRY` file |
| new release fails | previous release | none |
| black screen, loop alive | count not cleared, since no tap lands | hold power 40 s, then tap at the prompt |
| whole device frozen | nothing automatic | the same ([Amazon](https://digprjsurvey.amazon.com/csad/help/node/G9WDGDTCSDQMSU7Z)) |
| userstore missing or damaged | Amazon's system after 30 s | reinstall |
| supervisor itself killed | the hook stops the reader and resumes what was paused; Amazon starts | restart if Amazon's system misbehaves |
| hook and supervisor both killed | Amazon starts while our reader and paused processes remain; it may not register | restart |
| hook hangs before the supervisor runs | its own time limit (2 minutes) ends it and Amazon's system starts | none |
| whole device freezes in the hook before `mode` or the count is saved | **every start freezes** | cable: `SAFE` does not help here, `DO_FACTORY_RESTORE` is [community reported](https://www.mobileread.com/forums/showthread.php?t=352392), and both need the storage to appear (the USB test shows whether it does). [Jobman's recovery mode](https://github.com/KindleTweaks/jobman) runs earlier and can delete the hook, but must be installed before, edits an Amazon job and lists the PW5 only on 5.17.1 |

## Rollout on the device

0. In [eink-emulator](https://github.com/katadelos/eink-emulator) (modified firmware): holding, fallback, shutdown, Upstart version. It cannot prove sleep or USB.
1. **App mode, no system write.** Close KOReader, then tap "KandleOS" ([`system/tap.sh`](../system/tap.sh), in `documents/`) in Amazon's library, or run [`system/try.sh`](../system/try.sh) over SSH.
2. **USB test.** `sh install.sh usb`: the next start only waits a minute, then Amazon's system follows. Connect the cable meanwhile: it proves the hold, the fallback, and whether the storage can be reached while the start is held.
3. **One boot.** `sh install.sh once`. The next reboot is Amazon's again. Repeat until tests pass; splash state differs from stage 1, so retest the power button.
4. **Permanent.** `sh install.sh on`, only when every test below has passed.

## Open device tests, in order

1. Model, firmware, `veritymode`, emit behaviour, passcode, USB mode, updates blocked (read only).
2. By hand: power button, cover, idle sleep, deep sleep; heartbeat must not fire across sleep.
3. By hand: lockscreen still ours after 5 minutes ([issue 16582](https://github.com/koreader/koreader/issues/16582)).
4. By hand: kill and freeze the reader, then kill the supervisor (each time Amazon's system must return and register).
5. One boot: no Amazon screen; tap-to-skip reads touch while X runs, and nothing else sends input events that would skip by itself; splash and animation do not draw over us.
6. One boot: fallback after `bootactions` has quit (expect a delay, no progress bar); two forced failures; `SAFE`; `RETRY`; restart and power off, from the menu and by the power button, without stalls and without Amazon's screens over the shutdown image; 40 s hold.
7. Cable attached at boot; file transfer; Amazon's USB screen never appears.
8. Join a network and reconnect after an hour asleep; low battery to empty; overnight drain against Amazon's system.
9. Add books: from a phone, by QR code and by typed code, send an EPUB and a PDF, and open both. After leaving, and after sleep, the page no longer answers and both `iptables` rules are gone; Wi-Fi is as it was before.
10. Software update: send a release, small and `--full`. Note how long receiving, checking and copying take and the free memory meanwhile; restart into it; then send a release that cannot start and see the old one come back. It proves the 32-bit libcrypto, the renames on FAT and the free-space figure, none of which has run on a device.
11. App mode: tap "KandleOS" in the library; nothing of Amazon's draws over it (status bar, clock, notices) in ten minutes; sleep and wake with the button and the cover, our lockscreen stays; Wi-Fi; Close leads to the library in seconds, which answers taps, sleeps and wakes; the USB cable shows the storage again; open and close it five times in one boot; then the same after Start-up was set to Amazon's system and the Kindle restarted.
12. An update from GitHub, in full mode and in app mode.
