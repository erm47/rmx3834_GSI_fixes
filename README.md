# Realme Note 50 (RMX3834) GSI Fixes

GSI / Phh Treble hardware fixes for the **Realme Note 50** (RMX3834, Unisoc Tiger T612 / UMS9230), packaged as a KernelSU, Magisk, or APatch module.

> **Project status:** `main` carries module **v1.1**. Android 17 support (**v1.2-a17**) is in development and has not been published to `main` yet.

## Feature status

Status is based on the latest live test on **Android 17 GSI `v1.2-a17`**; Android 16 `v1.1` was not re-tested.

| Feature | Status | Notes |
| --- | --- | --- |
| VoLTE (Vodafone / SIM1) | Works | Registers IMS over LTE; VoLTE call test passed (user-reported, 2026-12-25). |
| VoWiFi / Wi-Fi Calling | Untested | CarrierConfig flags are enabled, but no live call test was done. |
| WE SIM isolation | Works | Stays on the old compatibility stack and off IMS (`mImsMmTelRegistrationState = 0`). |
| Brightness / adaptive brightness | Works | Brightness scaling and auto-brightness work; may receive small refinements later. |
| 90 Hz refresh rate | Works | Software and settings report 90 Hz; also works without the module (not externally measured). |
| Cameras | Works | Cameras work, but quality is below the stock ROM; lens focus and AI mode are missing. A better camera app may help. |
| Dialer | Untested | Launch and crash behavior not re-verified. |
| IMS runtime watchdog | Broken | `dumpsys telephony.registry` no longer exposes `mImsRegistered` on Android 17. |
| Clean overlay enable | Broken | `cmd overlay enable` logs `SecurityException: commit failed` for immutable overlays. |
| SELinux property rules | Broken | Still uses the old `:property` class; Android 17 needs `property_service`. |
| Carrier config | Partial | VoLTE/VoWiFi flags are available, but cached config reports `mccmnc = [60203]` for both SIMs. |
| IMS broadcasts and service binds | Partial | VoLTE registers, but `VOLTE_REGISTED` broadcasts and some IMS service binds are denied. |

## What this module fixes

- **VoLTE / VoWiFi:** mounts the Unisoc IMS stack (`com.spreadtrum.ims` + `ims_bridged`), IMS permissions and carrier APNs, and enables VoLTE/VoWiFi in CarrierConfig.
- **Brightness & adaptive brightness:** linear backlight curve over the 12-bit `1..4095` range, with the SystemUI gamma conversion disabled.
- **Display:** restores the 90 Hz refresh-rate profile.
- **Camera:** enables multi-camera properties/lenses.
- **Runtime IMS watchdog:** restarts `ims_bridged` / the IMS process if they die (see known limitations below and [`docs/ims-runtime-watchdog.md`](docs/ims-runtime-watchdog.md)).
- **Android 17 work (v1.2-a17, not on main yet):** `priv_app_36` SELinux rules, a static TeleService RRO selecting `com.spreadtrum.ims` for MMTEL, and early IMS gating properties in `post-fs-data.sh`.

## Supported Android versions

| Platform | Branch / module | Status |
| --- | --- | --- |
| **Android 17 GSI** | `v1.2-a17` (in development) | Tested live on RMX3834 arm64 with KernelSU. Not published to `main` yet. |
| **Android 16 GSI** | `main` / `android16` — `v1.1` | Published module. Not re-verified in the latest tests. |
| **Android 14/15 GSIs** | — | Listed as historical targets in earlier revisions; not validated with the current build. |
| **Other devices** | — | Not supported. The payload and overlays are specific to RMX3834. |

Root (KernelSU, Magisk, or APatch) is required. SELinux rules are applied by the root manager, so the kernel must support loading module policy rules.

---

## How to build the module

The flashable zip is the contents of `magisk_module/` archived at its root (not inside a subdirectory):

```bash
rm -f realme_note_50_gsi_fix_module.zip
(cd magisk_module && zip -r -9 ../realme_note_50_gsi_fix_module.zip .)
```

Requirements:
- Linux/macOS shell with `zip`.
- Optional, only if rebuilding overlays: `apktool` / `aapt2`. Prebuilt APKs are already included under `magisk_module/system/`; `zipalign.py` is available for aligning rebuilt APKs.

The resulting zip must contain `module.prop`, `META-INF/`, the scripts, and `system/` at the top level. Install it from KernelSU / Magisk / APatch under **Modules → Install from storage**, then reboot.

> Rebuild the zip after editing anything in `magisk_module/`. The zip committed to the repository can lag behind the source tree.

### Repository layout

- `magisk_module/` — flashable module payload (scripts, properties, overlays, IMS APK, APNs).
- `treble_overlay_source/` — framework overlay resources.
- `extracted_assets/` — reference files extracted from the stock Realme Note 50 firmware.
- `docs/ims-runtime-watchdog.md` — watchdog design, behavior and limitations.

---

## What currently works

Verified live on RMX3834, **Android 17 GSI `v1.2-a17`**, module enabled (2026-12-26):

| Check | Result | Evidence / detail |
| --- | --- | --- |
| Module mounting | Working | The module mounts its IMS stack (`/system/system_ext/priv-app/ims/ims.apk`, `ims_bridged`, libraries and permission XMLs), its three product overlays, and `apns-conf.xml`. |
| IMS processes | Running | `ims_bridged` and `com.spreadtrum.ims` are running; the IMS app runs in SELinux domain `priv_app_36`. |
| Vodafone IMS (SIM1 / phone 0) | Registered over LTE | `mImsMmTelRegistrationState = 2`, with `handleImsRegistered: onImsMmTelConnected imsTransportType=WWAN`. |
| Vodafone VoLTE call | Working (user-reported) | A VoLTE call test on Vodafone worked without issues (2026-12-25). |
| CarrierConfig | VoLTE and VoWiFi available | `carrier_volte_available_bool = true` and `carrier_wfc_ims_available_bool = true`. |
| MMTEL package | `com.spreadtrum.ims` | `cmd overlay lookup com.android.phone com.android.phone:string/config_ims_mmtel_package` resolves to `com.spreadtrum.ims`. |
| WE IMS (SIM2 / phone 1) | Off IMS (expected) | Stays on the old compatibility stack: `mImsMmTelRegistrationState = 0`. |
| Brightness / adaptive brightness | Working (user-reported) | Brightness scaling and auto-brightness work; minor refinements may follow. |
| 90 Hz refresh rate | Working (user-reported) | Software/settings report 90 Hz; also works without the module, not externally measured. |
| Cameras | Working, quality reduced (user-reported) | Cameras work, but quality is below stock; lens focus and AI mode are missing. A better camera app than Lineage Aperture may help. |

The v1.1 `main` build contains the same display, brightness, 90 Hz, camera and IMS fixes for Android 16, but that build was not re-tested during the latest verification run.

---

## What currently breaks

### Android 17 build `v1.2-a17` (module enabled)

- **Watchdog registration detection is broken on Android 17.** `dumpsys telephony.registry` no longer exposes `mImsRegistered`, so `service.sh` logs `post-sim: registry state unknown; legacy restart` and cannot detect a later registration drop.
- **Overlay enable errors.** `cmd overlay enable` is called on immutable static overlays, logging `SecurityException: commit failed` stack traces to `/data/local/tmp/imsfix.log`.
- **SELinux property class mismatch.** `sepolicy.rule` still uses the old `:property set` syntax; Android 17 exposes class `property_service`. Corrected rules are pending validation and a rebuilt zip.
- **Broadcast denial.** `ActivityManager: Permission Denial: not allowed to send broadcast com.spreadtrum.ims.VOLTE_REGISTED` repeats on IMS registration; the cause is unresolved.
- **Service binding errors.** Logcat shows `SecurityException: Not allowed to bind to service ... pkg=com.spreadtrum.ims` for QualifiedNetworksService, NetworkService and DataService on both phones.
- **Carrier config cache mismatch.** Cached carrier config in `/data/user_de/0/com.android.phone/files/` reports `mccmnc = [60203]` for both SIMs, while the active SIMs are `60202` (Vodafone) and `60204` (WE). It also survives module disable and needs investigation.
- **Not re-verified in the latest run:** dialer launch/crash behavior and WE SIM calling.

### When the module is disabled

Tested by disabling the module and rebooting:

- `com.spreadtrum.ims` and `ims_bridged` are not mounted or running.
- IMS registration state is `0` on both phones and no `onImsMmTelConnected` event occurs; VoLTE is unavailable.
- The three module overlays disappear and `apns-conf.xml` reverts to the stock file.
- `persist.*` properties set by the module survive disabling, so disabling is not a complete revert.

### General limitations

- **Carrier provisioning:** VoWiFi availability still depends on the carrier enabling Wi-Fi Calling for the SIM/APN profile.
- **IMS app identity:** the bundled `com.spreadtrum.ims` is an Android 14 build without `sharedUserId`; it runs as `priv_app_36` on Android 17 instead of `android.uid.phone`, so some framework UID checks fail. The clean long-term fix is a platform-signed IMS APK in the device tree.
- **GSI API level:** the bundled IMS APK targets Android 14; a matching vendor APK is needed for full support on newer Android releases.
- **Camera quality:** cameras work but image quality is lower than the stock ROM; lens focus behavior and AI mode are missing. A better camera app than Lineage's Aperture may help.
- **Refresh rate measurement:** 90 Hz is reported by software and settings and works with or without the module; no external tool was used to measure the physical panel.

---

## Verification commands

```bash
# IMS processes and their SELinux domain
adb shell su -c "ps -AZ | grep -E 'com.spreadtrum.ims|ims_bridged'"

# Per-phone IMS registration state (phone 0 then phone 1; 2 = registered)
adb shell su -c "dumpsys activity service com.android.phone | grep mImsMmTelRegistrationState"

# MMTEL package selection
adb shell su -c "cmd overlay lookup com.android.phone com.android.phone:string/config_ims_mmtel_package"

# CarrierConfig keys per phone
adb shell su -c "dumpsys carrier_config | grep -E 'Phone Id|carrier_volte_available_bool|carrier_wfc_ims_available_bool'"

# Module log (overlay/mount/watchdog messages)
adb shell su -c "cat /data/local/tmp/imsfix.log"
```

> Note: `dumpsys telephony.registry | grep mImsRegistered` shown in older revisions returns nothing on Android 17.

## Documentation

- [`docs/ims-runtime-watchdog.md`](docs/ims-runtime-watchdog.md) — IMS runtime behavior, watchdog logic, log reference and limitations.

## License

This repository is licensed under the [BSD 3-Clause License](LICENSE). Proprietary stock firmware files and blobs remain the property of Realme / Unisoc and are provided strictly for device interoperability.
