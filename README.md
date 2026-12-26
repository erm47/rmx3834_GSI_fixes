# Realme Note 50 (RMX3834) GSI Fixes

Fixes common bugs when running Generic System Images (GSI / Phh Treble / LineageOS / PixelExperience / Android 14/15/16/17) on the **Realme Note 50** (Unisoc Tiger T612 / `UMS9230`, Device: `RMX3834` / `RE5C9F`).

> **Branches:** `main` / `android16` carry the Android 16 build (`v1.1`, OverlayFS/property/IMS stack fixes). `android17` carries the Android 17 fixes (`v1.2-a17`): SELinux `priv_app_36` domain rules, a static TeleService IMS selection RRO, and early IMS gating properties. Install the module zip from the branch matching your GSI.

## Tested GSIs

Testing was done with crDroid GSI builds from [Doze-off/crdroid_gsi_treble](https://github.com/Doze-off/crdroid_gsi_treble/releases):

| Android version | GSI release | Link |
| --- | --- | --- |
| Android 17 | crDroid 13.1 (A17 QPR0), 2026-12-02 | [Release](https://github.com/Doze-off/crdroid_gsi_treble/releases/tag/2026-12-02) |
| Android 16 | crDroid 12.12 (A16 QPR2), 2026-09-22 | [Release](https://github.com/Doze-off/crdroid_gsi_treble/releases/tag/2026-09-22) |

---

## ⚡ What Does This Fix?

- **📞 VoLTE & VoWiFi**:
  - Fixes missing call timer during active calls.
  - Fixes incoming calls not ringing or reaching the phone.
  - Fixes calls getting stuck on a bugged "connecting" state when the other party hangs up.
  - Restores VoLTE / VoWiFi toggles in Settings and status bar indicators.
  - **Runtime recovery watchdog**: restarts `ims_bridged` and `com.spreadtrum.ims` if they die or lose IMS registration, so calls recover without a reboot. See [`docs/ims-runtime-watchdog.md`](docs/ims-runtime-watchdog.md).
  - **Android 17 (`android17` branch)**: grants the bundled IMS app access from the A17 `priv_app_36` SELinux domain (privileged apps with `targetSdk < 37`), sets a static priority-250 TeleService RRO selecting `com.spreadtrum.ims` for MMTEL, and applies IMS gating properties early in `post-fs-data.sh`.
- **☀️ Brightness & Backlight**:
  - Fixes the brightness slider dead zone (where brightness wouldn't dim below 50–60%). Gives smooth, linear 0%–100% control across the entire physical 12-bit backlight range (`1..4095`).
  - Fixes Auto-Brightness (adaptive brightness) failing or crushing down to pitch black indoors.
- **🚀 90Hz Display**:
  - Restores the 90Hz peak refresh rate profile.

---

## 🛠️ How It Works (Short Summary)

We dumped the stock Realme Note 50 Android 15 firmware (`super` partition) and analyzed it against AOSP GSI behavior. During testing, three main issues were identified:

1. **Missing Carrier Config**: AOSP doesn't ship VoLTE configurations for many regional carriers (e.g., Vodafone, WE, Orange, Etisalat). Even though the Unisoc IMS modem placed calls, AOSP Telecom never attached the call listener because it assumed the carrier didn't support VoLTE, breaking the call timer and remote hang-up signals.
2. **Brightness Curve Mismatch**: Stock firmware used non-standard resource names (`_lcd0` suffix) that AOSP ignored, while AOSP's quadratic gamma formula squeezed 50% of the slider travel into just 8% of the panel's backlight.
3. **Kernel OverlayFS on f2fs**: Kernel 5.15 on f2fs blocks KernelSU's default module overlay on `/data`.

**The Solution:**
- `treble-overlay-carrierconfig.apk`: Overlays carrier configs to force VoLTE/VoWiFi availability.
- `treble-overlay-realme-rmx3834.apk`: Standardizes backlight arrays, light sensor, and 90Hz display profiles for AOSP.
- `treble-overlay-telephony-realme-rmx3834.apk` (`android17`): Static RRO targeting `com.android.phone` (TeleService, priority 250) that sets only `config_ims_mmtel_package=com.spreadtrum.ims`. It outranks A17's `langsdorff` (80) and `sprdims_telephony` (79) overlays; RCS is intentionally not set because the bundled IMS APK does not advertise RCS.
- **KernelSU / Magisk Module**: Injects early linear brightness properties at boot (`post-fs-data.sh`), cleanly mounts overlays plus `apns-conf.xml` via tmpfs, and runs a runtime IMS watchdog (`service.sh`) that keeps the Unisoc IMS app and bridge alive.

---

## ⚠️ Known Issues / Limitations

- **Root Required**: Requires KernelSU, Magisk, or APatch to mount the IMS bridge and bypass kernel f2fs overlay restrictions.
- **Carrier Provisioning**: VoWiFi availability still depends on whether your mobile carrier allows Wi-Fi Calling on your specific SIM / APN profile.
- **SELinux**: If running Enforcing mode on a custom GKI kernel, make sure your kernel allows `sepolicy.rule` loading (already bundled in the module). On Android 17 privileged apps with `targetSdk < 37` run in the `priv_app_36` domain (the bundled IMS APK is targetSdk 34); the `android17` `sepolicy.rule` grants `priv_app_36` for both source and reverse/target rules instead of `priv_app`.
- **IMS app identity**: the bundled `com.spreadtrum.ims` is an Android 14 build without `sharedUserId`, so it runs as `priv_app` on A16 and as `priv_app_36` on A17, not `android.uid.phone`. The watchdog recovers crashes, but the clean fix is a device-tree build that signs the IMS APK with the platform key. See [`docs/ims-runtime-watchdog.md`](docs/ims-runtime-watchdog.md).
- **Android 16/17 GSIs**: the bundled IMS APK targets Android 14. A matching vendor APK is needed for newer Android versions; the watchdog still recovers the runtime, but it cannot add missing APIs. The `android17` branch additionally addresses the A17 SELinux domain split and TeleService IMS selection.

---

## 📦 How to Install

1. Grab **`realme_note_50_gsi_fix_module.zip`** from this repository (or [Releases](https://github.com/real-erm/rmx3834_GSI_fixes/releases)).
2. Open **KernelSU**, **Magisk**, or **APatch** on your phone.
3. Tap **Modules** -> **Install from storage** -> select `realme_note_50_gsi_fix_module.zip`.
4. Reboot your device.

---

## 🔍 Verification

After booting, run these commands in ADB or a root shell to confirm the fixes are active:

```bash
adb shell su -c "dumpsys carrier_config | grep -E 'carrier_volte|carrier_wfc'"
# Output:
# carrier_volte_available_bool = true
# carrier_wfc_ims_available_bool = true

adb shell su -c "dumpsys overlay | grep -E 'realme\.rmx3834|carrierconfig'"
# Output:
# mState: STATE_ENABLED for both overlays

# Android 17: TeleService MMTEL selection and IMS SELinux domain
adb shell su -c "cmd overlay list | grep rmx3834.telephony"
# Output: [x] me.phh.treble.overlay.realme.rmx3834.telephony (static)
adb shell su -c "cmd overlay lookup com.android.phone android:string/config_ims_mmtel_package"
# Output: com.spreadtrum.ims
adb shell su -c "ps -AZ | grep com.spreadtrum.ims"
# Output: u:r:priv_app_36:s0 ... com.spreadtrum.ims (Android 17; priv_app on A16)

adb shell su -c "dumpsys display | grep mBrightnessReason"
# Output:
# mBrightnessReason=automatic (when adaptive brightness is on) or manual

# Runtime IMS watchdog
adb shell su -c "cat /data/local/tmp/imsfix.log"
adb shell su -c "pidof ims_bridged"
adb shell su -c "dumpsys telephony.registry | grep -i mImsRegistered"
```

The watchdog log should show `watchdog started (interval=30s)` and then
`IMS registered`, or one of the recovery lines (`starting ims_bridged`,
`restarting com.spreadtrum.ims`, `radio reset via airplane mode`). See
[`docs/ims-runtime-watchdog.md`](docs/ims-runtime-watchdog.md) for the self-test
and the tuning properties.

---

## 📄 License

This repository is licensed under the [BSD 3-Clause License](LICENSE).
Proprietary stock firmware files and blobs remain the property of Realme / Unisoc and are provided strictly for device interoperability.
