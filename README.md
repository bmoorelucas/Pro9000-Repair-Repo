# ProForm Pro 9000 (ICON/iFit Android console) recovery notes

Full write-up: **[docs/WRITEUP.md](docs/WRITEUP.md)**

Covers, for this Android 2.2-based ICON Health & Fitness console (ProForm Pro 9000, Malata MID-C1008 board):

- Breaking out of the iFit kiosk app to reach real Android settings, using only a USB keyboard
- Getting root (via a pre-existing factory `su`, no exploit needed)
- Enabling `adb` over Wi-Fi
- A full, byte-verified device backup strategy for this YAFFS2/MTD + eMMC storage layout
- Root-causing a silent "found an update, rebooted, nothing changed" failure down to `/data` partition exhaustion, using the device's own logs
- Freeing enough storage to let the update actually install
- A permanent fix for the console's clock resetting to `Jan 1 2012` on every reboot (`patches/start-ifit.sh`)
- Fixing a screen that goes to sleep and won't wake without a power cycle
- What the update actually turned out to be (iFit's official end-of-life notice for this console), and what's realistically left afterward

## Contents

- [`docs/WRITEUP.md`](docs/WRITEUP.md) — the full write-up
- [`patches/start-ifit.sh`](patches/start-ifit.sh) — the modified boot script that adds a retry-loop NTP clock sync before the iFit app launches

## Disclaimer

Unsupported, end-of-life hardware. Everything here is done at your own risk and may not apply exactly to your console revision — see the Safety Notes section in the write-up before changing anything on your own device.
