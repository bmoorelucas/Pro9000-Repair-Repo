# Reviving a "bricked" ProForm Pro 9000 (ICON/iFit Android console) after iFit end-of-life

## Hardware covered

- Treadmill: ProForm Pro 9000
- Console: Android-based, manufactured by Malata (`MalataModel=MID-C1008`)
- Board/update identity (from `/fw-version.xml`): `FileModel=ETPF17116`, `ComputerType=MP10v1`, `TouchScreen=CAPACITIVE`, `CPUSpeed=1000`
- OS: **Android 2.2 "Froyo"**, kernel 2.6.32.9, an **engineering/test-keys build** (`build.prop` reports `ro.secure=0`, `ro.debuggable=1`), build id `eng.brian.20150305.091749:eng/test-keys`

This likely applies, with minor variation, to other ICON Health & Fitness consoles of the same console generation (shared by several ProForm and NordicTrack models of that era) — check your own `/fw-version.xml` and build props before assuming an exact match.

## Symptoms that started this

- Random app crashes with no apparent trigger.
- The console reported finding an update, rebooted a few times, and came back reporting the **same** software version every time — no error shown to the user.
- iFit/ProForm no longer support this model (aged out of the support window), so no official help is available.

## Table of contents

1. [Getting past the iFit kiosk](#1-getting-past-the-ifit-kiosk)
2. [Reaching real Android settings and fixing the clock (temporarily)](#2-reaching-real-android-settings-and-fixing-the-clock-temporarily)
3. [Getting root](#3-getting-root)
4. [Enabling adb over the network](#4-enabling-adb-over-the-network)
5. [Typing symbols a USB keyboard won't produce](#5-typing-symbols-a-usb-keyboard-wont-produce)
6. [Full device backup, byte-verified](#6-full-device-backup-byte-verified)
7. [Root-causing the "update" failure](#7-root-causing-the-update-failure)
8. [Freeing enough storage for the update to actually install](#8-freeing-enough-storage-for-the-update-to-actually-install)
9. [The actual update, and the unwelcome surprise inside it](#9-the-actual-update-and-the-unwelcome-surprise-inside-it)
10. [Permanent clock fix: NTP sync on every boot](#10-permanent-clock-fix-ntp-sync-on-every-boot)
11. [Post-update quirks](#11-post-update-quirks)
12. [What's left: life after iFit](#12-whats-left-life-after-ifit)
13. [Screen goes to sleep and won't wake](#13-screen-goes-to-sleep-and-wont-wake)
14. [Safety notes / disclaimer](#14-safety-notes--disclaimer)

---

## 1. Getting past the iFit kiosk

The iFit app is set as the device's default Home launcher, and is a touch-only kiosk: there's no visible way to reach the real Android Settings app from inside it. A few dead ends first:

- Swiping down from the top of the screen does nothing (intercepted by the kiosk).
- The console's own "Maintenance" and "Keycodes" screens exist, but only expose diagnostic button-press feedback, not system settings.
- "Network Setup" inside the iFit settings menu *does* open the real Android Wi-Fi settings screen — but that screen has no on-screen back button, so you're stuck there too.

**What worked:** plugging in a **USB keyboard** (via a USB-OTG adapter if your console only has a single USB-A port like this one). Physical key events aren't blocked the same way touch gestures are:

- **Long-press Home** opens Android 2.2's built-in "recent apps" dialog (a real system UI the kiosk doesn't fully suppress).
- From a stuck/crashed state, or from certain screens, a **double-tap on Home** reliably drops you back to the real Android launcher.

Once at the stock launcher, you'll see the full app drawer: the iFit app, any OEM diagnostic/test tools (on this unit, a Chinese-language factory test menu and a tool called `MyTool2.5`), a file manager (`ASTRO` was present here), Dev Tools, and so on.

## 2. Reaching real Android settings and fixing the clock (temporarily)

Once in the stock launcher: **Settings → Date & Time** lets you fix the clock. This console's clock resets to **`Sun Jan 1 2012`** on every plain *software* reboot (not just a cold power-on) — more on why in [section 10](#10-permanent-clock-fix-ntp-sync-on-every-boot).

Android 2.2 predates the "tap Build Number 7 times" Developer Options trick entirely (that's a 4.2+ feature). On this version, **Settings → Applications → Development → USB debugging** is a plain, always-visible checkbox — enable it there.

## 3. Getting root

No sideloaded root exploit was needed. This build already ships an **unrestricted factory `/system/bin/su`** (a leftover from engineering/QA), reachable the moment you have any shell access:

```sh
$ which su
/system/bin/su
$ su
# id
uid=0(root) gid=0(root)
```

(`sudo` is *not* a real command in this busybox/toolbox shell — don't waste time on it; just run `su`.)

Shell access itself came from the **Dev Tools app's built-in Terminal Emulator**, present in the app drawer once you're at the stock launcher.

## 4. Enabling adb over the network

With only one USB-A port on the console and no OTG data cable to a PC, the practical path is **adb over Wi-Fi**, enabled live from the rooted terminal:

```sh
su
setprop service.adb.tcp.port 5555
stop adbd
start adbd
```

From another machine on the same LAN:

```sh
adb connect <console-ip>:5555
adb shell
```

**This does not survive a reboot** on this build — `persist.adb.tcp.port` isn't wired to an automatic adbd-restart trigger in this device's `init.rc`, so you'll need to re-run the `setprop`/`stop`/`start` sequence (from the on-device terminal, via the keyboard-escape trick) after every reboot, unless you choose to patch `init.rc` yourself (not covered here — higher risk of a bad boot).

## 5. Typing symbols a USB keyboard won't produce

Some USB keyboards don't map `>>` (shell redirection) correctly against this ancient Android build's keymap. Symptoms and workarounds:

- **Don't** fall back to a single `>` as a substitute — it **truncates/overwrites** the whole target file. If you do this to `build.prop` you risk an unbootable device.
- Use **`busybox tee -a file`** piped from `echo`, e.g. `echo 'some.prop=value' | busybox tee -a /system/build.prop`, instead of `>>`.
- Avoid editing `build.prop` via `vi` if possible — this build's minimal busybox `vi` doesn't implement `G` or `o`, and pressing Escape exits the whole terminal app (intercepted as Android **Back**) instead of leaving insert mode. If you get stuck, `Ctrl+[` is an alternate Escape sequence worth trying; otherwise just kill the terminal app and start over with the `tee` approach.
- For the adb-over-network case specifically, you don't need to edit `build.prop` at all — `setprop` (section 4) is simpler and avoids this whole problem, since `persist.*` properties are written automatically by Android's property service.
- `/system` must be remounted read-write first: `mount -o remount,rw /system` (requires root — this fails with "only root can do that" otherwise).

## 6. Full device backup, byte-verified

Before changing anything else, back up everything. This device's storage is a mix of raw NAND (YAFFS2 via MTD) and eMMC partitions:

| Partition | Mount / device | Backup method |
|---|---|---|
| misc, recovery, kernel, ramdisk | raw MTD blocks | `dd` the raw `mtdblockN` device, then `adb pull` |
| `/system`, `/data`, `/cache` | YAFFS2 on MTD | `tar -czf` the **mounted tree** on-device, then pull the archive — a raw `dd` of a YAFFS2 MTD device does **not** reliably preserve out-of-band/spare metadata |
| `/mnt/nonvolatile`, `/mnt/firmware` | eMMC partitions | `tar -czf` on-device, then pull |
| internal "sdcard" (actually eMMC-backed vfat) | `/mnt/sdcard` | `tar` (excluding any staging directory you created there), then pull |

Two protocol gotchas with this ancient `adbd`:

- **`adb exec-out` doesn't work** — it returns `error: closed`. This `adbd` predates that feature.
- **Plain `adb shell dd ... > localfile` corrupts binary data** (CRLF translation in the old shell protocol — a 262,144-byte file came back as 262,239 bytes). The reliable pattern is always: write the file **on-device** first (`dd if=... of=/mnt/sdcard/tmp/out.img`), then `adb pull` it (the binary-safe `sync:` protocol), and verify with matching `md5sum`/`sha256sum` on both sides.

Package the result into one archive and verify its checksum again after moving it anywhere.

## 7. Root-causing the "update" failure

The console's self-reported "found an update, rebooted, came back the same" turned out to be a **storage** problem, not a firmware problem, confirmed directly from the device's own rotated logcat logs at `/mnt/firmware/log/main*`:

```
D/NEWUPDATE( 7380): {"success":true,"firmware":{"name":"NONE", ...},
  "android":{"name":"...","url":"http://.../apk/2.19.5.apk","version":"2.19.5","filesize":20273565}, ...}
...
I/JWD ( 7380): Downloading file: 2.19.5.apk URL: http://.../apk/2.19.5.apk
D/Downloader( 7380): Reading file: /mnt/sdcard/iFit/apk/com.ifit.android.apk
I/check-apk-directory.sh(11616): /mnt/sdcard/iFit/apk/com.ifit.android.apk found.
I/check-apk-directory.sh(11634): Updating /mnt/sdcard/iFit/apk/com.ifit.android.apk
I/pm      (11657): Failure [INSTALL_FAILED_INSUFFICIENT_STORAGE]
```

Key finding: the console's "firmware" field was `"name":"NONE"` — there was never a firmware update being offered. The `"android"` field is a newer **app APK**. The always-running watcher script `/system/opt/icon/bin/check-apk-directory.sh` polls a drop directory every ~3 seconds, detects the downloaded APK, runs `pm install -r`, and — regardless of whether that install succeeded or failed — **unconditionally deletes the APK afterward**. That's why the symptom looked like "it found an update and then just... didn't" with no trace left for a user to diagnose.

To confirm this safely and capture the APK for analysis: kill the watcher script's process first (so it won't delete the evidence), trigger the update check again (`am start -n com.ifit.android/.activity.Update` or just let the normal background checker fire), and `adb pull` the downloaded APK once it lands in the drop directory, before restarting the watcher (or just reboot the device afterward to restore all services cleanly — attempts to detach/background the watcher manually via `setsid`/`nohup` over an adb shell session did not survive; a reboot was the reliable way to restore it).

## 8. Freeing enough storage for the update to actually install

`/data` on this unit is a 96MB raw NAND partition, and was found **100% full (40KB free)** at the time of diagnosis. Cleanup, in order of safety/impact:

1. Clear `/data/dalvik-cache/*` — safe, it self-regenerates. Note: **actively-running** core framework jars (`framework.jar`, `core.jar`, `services.jar`, `ext.jar`, `android.policy.jar`) will immediately re-populate a chunk of this (~13MB combined on this build) since they're required live by the running system — you cannot reclaim that portion while the system is up.
2. Look for large, clearly disposable app-cache files under `/data/data/*/`. On this device, `com.ifit.android`'s own cache held a **14.8MB `.bak` file** (`cached_request_results.xml.bak`) that was pure disposable cache.
3. Uninstall genuinely dead software. `com.adobe.flashplayer` (Flash Player, ~12.2MB combined APK+lib) was present and obviously unused on a kiosk fitness console — `pm uninstall com.adobe.flashplayer`.
4. **Push the update APK to `/mnt/sdcard` (the eMMC-backed storage with gigabytes free), not to `/data/local/tmp` or anywhere on the `/data` partition itself.** This was the actual fix that made the install succeed: an earlier attempt that staged the APK inside `/data/local/tmp` competed directly with the install's own temporary/staging space needs on the same tiny partition, and failed with `INSUFFICIENT_STORAGE` even with ~18MB nominally free. Installing straight from `/mnt/sdcard/iFit/apk/` — the same path the real updater uses — worked immediately once there was ~28MB free on `/data` itself:
   ```sh
   pm install -r /mnt/sdcard/iFit/apk/com.ifit.android.apk
   ```

**Do not attempt to resize the `/data` partition.** It's a fixed MTD partition defined by the bootloader's partition table; resizing it means repartitioning the whole NAND layout, risking the bootloader and other partitions, on a device with no accessible recovery/JTAG path if it goes wrong. Cleanup is the right approach, not repartitioning.

## 9. The actual update, and the unwelcome surprise inside it

Once installed, the console displayed:

> **YOUR MACHINE HAS UPDATED** — Version 2.19.0 (dated the console's own release notes screen shows): *"Thank you for being an iFIT member. This unit has reached end of life support... iFIT connectivity has been removed from this machine."*

This is **not a bug and not something the storage/clock fixes caused** — it's iFit deliberately shipping an app update whose entire purpose is to formally sunset cloud connectivity for this discontinued console. Manual workouts and built-in on-device workouts continue to work; iFit's account features, streamed workout videos, and auto-incline map routes do not, and won't, regardless of anything done locally. See [section 12](#12-whats-left-life-after-ifit) for what can realistically replace that.

## 10. Permanent clock fix: NTP sync on every boot

Root cause of the clock resetting: the console does it on purpose. `init.rc` runs this on every boot:

```
# Set the system clock to a more recent date than Jan 1, 1970
# This is so SSL certificates have a better chance of being valid
service setclock /system/bin/busybox date --set "2012-01-01 08:00"
```

A `time-sync` service that would have corrected it afterward is present in the same file but commented out. The board does have an RTC (`s3c2410-rtc`, `/dev/rtc0`), but because the date is overwritten at every boot, the reset says nothing about whether it has a working backup battery.

*Correction: an earlier version of this document blamed a missing or dead RTC battery. That was wrong.*

The device already ships working time-sync tooling that just isn't wired into the boot sequence:

- `/system/opt/icon/bin/time-sync.sh` — tries `ntpdate pool.ntp.org`, falling back to `htpdate` (HTTP Date-header sync) against a few well-known hosts if NTP fails. **This works correctly when run manually** — the only problem was that nothing called it at boot.

The actual boot entry point is `/system/opt/icon/bin/start-ifit.sh`, invoked by Android's init once the boot animation stops. The patch in [`patches/start-ifit.sh`](../patches/start-ifit.sh) adds a short retry loop right before the app launches:

```sh
print_log "Syncing clock via NTP before launch..."
i=0
while [ $i -lt 6 ]; do
    ${APP_DIRECTORY}/time-sync.sh
    if [ $? -eq 0 ]; then
        print_log "Clock sync succeeded on attempt $((i+1))"
        break
    fi
    print_log "Clock sync attempt $((i+1)) failed, retrying in 5s..."
    i=$((i+1))
    sleep 5
done
```

To deploy: `mount -o remount,rw /system`, then `adb push patches/start-ifit.sh /system/opt/icon/bin/start-ifit.sh` (back up the original first!), `chmod 755` it, and reboot to test.

**Tested on real reboots.** After the first test reboot the clock was still wrong several minutes later. The cause was not confirmed; Wi-Fi not being connected during the 30-second retry window is the likely one. A later reboot succeeded on the very first attempt, confirmed directly from the on-device logs (`/mnt/firmware/log/main*`):
```
D/iFit: Syncing clock via NTP before launch...
D/iFit: Clock sync succeeded on attempt 1
D/iFit: Launching utwatch...
```
**If you adapt this fix,** consider lengthening the retry window further (more attempts, or checking for a bound IP address via `getprop dhcp.wlan0.ipaddress` before even attempting NTP) rather than relying on luck — this write-up's fix works, but the margin on a slow boot is thinner than it should be.

## 11. Post-update quirks

- After the 2.19.0 update, the iFit app's **own in-app network/Wi-Fi settings display appeared empty**, as if Wi-Fi had been wiped. It had not: the real `/data/misc/wifi/wpa_supplicant.conf` still had all saved networks, and `wlan0` reconnected and got its DHCP lease normally on boot. This is cosmetic — the update's "connectivity removed" messaging evidently extends to the app's own settings UI, not the underlying OS network stack.
- The previously-reliable "wait for the kiosk to crash" method of reaching the stock launcher stopped working after this update (presumably because the update incidentally fixed whatever crash was being exploited). **Double-tap Home** turned out to be a simpler, more reliable kiosk-escape method that still works post-update.

## 12. What's left: life after iFit

iFit's own licensed workout videos and route/map content are gone for good on an end-of-life console — that's proprietary, server-hosted content, not something any local fix restores. Options worth knowing about if you want to keep the console useful beyond manual mode:

- **[QZ Companion](https://github.com/cagnulein/QZCompanionNordictrackTreadmill)** + **[QZ / qdomyos-zwift](https://apps.apple.com/app/id1543684531)** — installs onto the console via adb (the same access this guide sets up), and relays the console's live speed/incline to an external device running QZ, which can in turn drive Zwift (or similar) to auto-adjust incline to match a route — a workable substitute for iFit's own auto-incline maps feature, using Zwift's courses instead of iFit's. Reported to need the console to enter an internal "control mode" (sometimes 20+ minutes after boot) before incline control responds on some models — not itself a sign of breakage. Compatibility is community-reported per model, not guaranteed.
- **[zwifit](https://github.com/dawsontoth/zwifit)** and **[ianchi/ifit](https://github.com/ianchi/ifit)** — the underlying reverse-engineered iFit BLE protocol work that QZ's iFit support is built on, if you want to go lower-level.
- Lowest-effort fallback: since the console is just rooted Android with a writable internal "SD card", you can drop local `.mp4` files and play them with any basic video player app, with no backend dependency at all.

None of this was implemented as part of this write-up — it's left here as a pointer for further work.

## 13. Screen goes to sleep and won't wake

**Symptom:** the display goes dark and won't come back. The console's touch buttons still beep, but only pulling the power restores the screen.

**Immediate recovery:** plug in a USB keyboard and press **Home**. No power cycle needed.

**Fix:** in Android (not iFit) settings, set **Settings > Display > Screen timeout** to **Never**. No root or adb required.

**Cause:** Android's screen timeout was 10 minutes. The iFit app normally keeps the screen on, but it restarts itself after 60 idle minutes, and Android turned the screen off at that moment:

```
09:51:43.162 D/IdleService: Idled out, restarting
09:51:43.162 D/IdleService: Seconds idle -- 3621
09:51:43.525 I/power: *** set_screen_state 0
```

A second logged failure came as a workout closed. This Android build's key layout wakes the screen only for certain keys (Home, Back, Menu, Power and similar), and nothing on the console appeared to send one. Android also starts a 15-minute Wi-Fi shutoff timer when the screen goes off, so the console may drop off the network too.

**Result:** with the timeout set to Never, the screen stays on while the safety key is in. With the key removed the screen still goes black after a while, but reinserting the key wakes it.

**Tradeoff:** the backlight stays on while the treadmill is powered with the key in, so remove the key or switch it off when you're done.

## 14. Safety notes / disclaimer

- This device is end-of-life and unsupported by iFit/ProForm. Everything here is done at your own risk, voids any remaining warranty, and could render your console unbootable if a step is done incorrectly (especially anything touching `/system/build.prop` or the partition table).
- **Always back up before changing anything** (section 6). A tested, checksum-verified backup is what makes every other step here safe to attempt.
- This is not affiliated with, endorsed by, or reverse-engineered on behalf of iFit, ProForm, ICON Health & Fitness, ZWIFT, or any of the linked third-party projects' maintainers. Links are provided for reference; check each project's own license and disclaimers before use.
- If you adapt this for a different console model, verify your own `/fw-version.xml`, build props, and script paths first — the file paths and watcher/script names here are specific to this console's firmware build and may differ on other models/years.
