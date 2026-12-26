# Realme Note 50 (RMX3834) GSI Fixes

GSI / Phh Treble hardware fixes for the **Realme Note 50** (RMX3834, Unisoc Tiger T612 / UMS9230), packaged as a KernelSU, Magisk, or APatch module.

> **Project status:** `main` carries module **v1.1**. Android 17 support (**v1.2-a17**) is in development on the `android17` branch and is available as a [GitHub pre-release](https://github.com/erm47/rmx3834_GSI_fixes/releases/tag/v1.2-a17); it has not been merged into `main` yet.

## Feature status

Status is based on the latest Android 17 GSI `v1.2-a17` live test plus user testing on Android 16 and 17 GSIs. **Requires module** shows whether the feature needs this module on that GSI version.

| Feature | Status | Requires module | Notes |
| --- | --- | --- | --- |
| VoLTE (SIM1, 4G-capable carrier) | Works | Yes | Registers IMS over LTE; VoLTE call test passed (user-reported, 2026-12-25). Disabling the module drops IMS registration to 0. |
| VoWiFi / Wi-Fi Calling (SIM1, 4G-capable carrier) | Works on Android 16; untested on Android 17 | Yes | Worked on Android 16 GSI. Not yet tested on Android 17 GSI. |
| SIM2 legacy compatibility | Works | No | SIM2 stays on the old compatibility stack: H+ only, with no VoLTE/VoWiFi provisioned by the carrier. Module changes apply to SIM1 only. |
| Brightness / adaptive brightness | Works | Android 16: Yes; Android 17: No | On Android 17 GSI, brightness works as well as with the module even without it. On Android 16 GSI without the module, brightness scaling is awkward and auto-brightness usually doesn't work. May receive small refinements later. |
| 90 Hz refresh rate | Works | No | Works on Android 16 and Android 17 GSIs with or without the module. Software and settings report 90 Hz; not externally measured. |
| Cameras | Works | No | Work on Android 16 and Android 17 GSIs. Quality is below the stock ROM; lens focus and AI mode are missing. A better camera app than Lineage's Aperture may help. |
| Dialer | Untested | Unknown | Launch and crash behavior not re-verified. |
| IMS runtime watchdog | Broken | Module-only | `dumpsys telephony.registry` no longer exposes `mImsRegistered` on Android 17. |
| Clean overlay enable | Broken | Module-only | `cmd overlay enable` logs `SecurityException: commit failed` for immutable overlays. |
| SELinux property rules | Broken | Module-only | Still uses the old `:property` class; Android 17 needs `property_service`. |
| Carrier config | Partial | Yes | VoLTE/VoWiFi flags are available, but cached carrier config has a mismatched MCC/MNC for both SIMs. |
| IMS broadcasts and service binds | Partial | Yes | VoLTE registers, but `VOLTE_REGISTED` broadcasts and some IMS service binds are denied. |

## What this module fixes

- **VoLTE / VoWiFi:** mounts the Unisoc IMS stack (`com.spreadtrum.ims` + `ims_bridged`), IMS permissions and carrier APNs, and enables VoLTE/VoWiFi in CarrierConfig. Required for VoLTE, and for VoWiFi on the tested Android 16 build.
- **Brightness & adaptive brightness:** linear backlight curve over the 12-bit `1..4095` range, with the SystemUI gamma conversion disabled. Needed on Android 16 GSIs for proper scaling and auto-brightness; Android 17 GSIs already scale brightness well without it.
- **90 Hz display:** tunes the refresh-rate profile. 90 Hz also works on Android 16/17 GSIs without the module.
- **Camera:** enables multi-camera properties/lenses. Base cameras also work without the module, though quality remains below the stock ROM.
- **Runtime IMS watchdog:** restarts `ims_bridged` / the IMS process if they die (see known limitations below and [`docs/ims-runtime-watchdog.md`](docs/ims-runtime-watchdog.md)).
- **Android 17 work (v1.2-a17, not on main yet):** `priv_app_36` SELinux rules, a static TeleService RRO selecting `com.spreadtrum.ims` for MMTEL, and early IMS gating properties in `post-fs-data.sh`.

## Supported Android versions

| Platform | Branch / module | Status |
| --- | --- | --- |
| **Android 17 GSI** | `android17` — `v1.2-a17` (pre-release) | Tested live on RMX3834 arm64 with KernelSU. Available as a [pre-release](https://github.com/erm47/rmx3834_GSI_fixes/releases/tag/v1.2-a17); not merged into `main` yet. |
| **Android 16 GSI** | `main` / `android16` — `v1.1` | Published module. Not re-verified in the latest tests. |
| **Android 14/15 GSIs** | — | Listed as historical targets in earlier revisions; not validated with the current build. |
| **Other devices** | — | Not supported. The payload and overlays are specific to RMX3834. |

Root (KernelSU, Magisk, or APatch) is required. SELinux rules are applied by the root manager, so the kernel must support loading module policy rules.

---

## Tested GSIs

Testing was done with crDroid GSI builds from [Doze-off/crdroid_gsi_treble](https://github.com/Doze-off/crdroid_gsi_treble/releases):

| Android version | GSI release | Link |
| --- | --- | --- |
| Android 17 | crDroid 13.1 (A17 QPR0), 2026-12-02 | [Release](https://github.com/Doze-off/crdroid_gsi_treble/releases/tag/2026-12-02) |
| Android 16 | crDroid 12.12 (A16 QPR2), 2026-09-22 | [Release](https://github.com/Doze-off/crdroid_gsi_treble/releases/tag/2026-09-22) |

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

Verified live on RMX3834, **Android 17 GSI `v1.2-a17`**, module enabled (2026-12-26), plus user testing on Android 16 and 17 GSIs:

| Check | Result | Evidence / detail |
| --- | --- | --- |
| Module mounting | Working | The module mounts its IMS stack (`/system/system_ext/priv-app/ims/ims.apk`, `ims_bridged`, libraries and permission XMLs), its three product overlays, and `apns-conf.xml`. |
| IMS processes | Running | `ims_bridged` and `com.spreadtrum.ims` are running; the IMS app runs in SELinux domain `priv_app_36`. |
| SIM1 IMS (4G-capable carrier / phone 0) | Registered over LTE | `mImsMmTelRegistrationState = 2`, with `handleImsRegistered: onImsMmTelConnected imsTransportType=WWAN`. |
| SIM1 VoLTE call | Working (user-reported) | A VoLTE call test on SIM1 worked without issues (2026-12-25). |
| SIM1 VoWiFi / Wi-Fi Calling | Works on Android 16; untested on Android 17 (user-reported) | Worked on Android 16 GSI; not yet tested on Android 17 GSI. |
| CarrierConfig | VoLTE and VoWiFi available | `carrier_volte_available_bool = true` and `carrier_wfc_ims_available_bool = true`. |
| MMTEL package | `com.spreadtrum.ims` | `cmd overlay lookup com.android.phone com.android.phone:string/config_ims_mmtel_package` resolves to `com.spreadtrum.ims`. |
| SIM2 IMS (legacy carrier / phone 1) | Off IMS (expected) | Stays on the old compatibility stack: `mImsMmTelRegistrationState = 0` (H+ only, no VoLTE/VoWiFi provisioned by the carrier). |
| Brightness / adaptive brightness | Working (user-reported) | Works on Android 17 GSI with or without the module; on Android 16 GSI without the module, scaling is awkward and auto-brightness usually doesn't work. Minor refinements may follow. |
| 90 Hz refresh rate | Working (user-reported) | Works on Android 16/17 GSIs with or without the module; software/settings report 90 Hz, not externally measured. |
| Cameras | Working, quality reduced (user-reported) | Cameras work on Android 16/17; quality is below stock, with lens focus and AI mode missing. A better camera app than Lineage Aperture may help. |

The v1.1 `main` build contains the same display, brightness, 90 Hz, camera and IMS fixes for Android 16, but that build was not re-tested during the latest verification run.

---

## What currently breaks

### Android 17 build `v1.2-a17` (module enabled)

- **Watchdog registration detection is broken on Android 17.** `dumpsys telephony.registry` no longer exposes `mImsRegistered`, so `service.sh` logs `post-sim: registry state unknown; legacy restart` and cannot detect a later registration drop.
- **Overlay enable errors.** `cmd overlay enable` is called on immutable static overlays, logging `SecurityException: commit failed` stack traces to `/data/local/tmp/imsfix.log`.
- **SELinux property class mismatch.** `sepolicy.rule` still uses the old `:property set` syntax; Android 17 exposes class `property_service`. Corrected rules are pending validation and a rebuilt zip.
- **Broadcast denial.** `ActivityManager: Permission Denial: not allowed to send broadcast com.spreadtrum.ims.VOLTE_REGISTED` repeats on IMS registration; the cause is unresolved.
- **Service binding errors.** Logcat shows `SecurityException: Not allowed to bind to service ... pkg=com.spreadtrum.ims` for QualifiedNetworksService, NetworkService and DataService on both phones.
- **Carrier config cache mismatch.** Cached carrier config in `/data/user_de/0/com.android.phone/files/` has a mismatched MCC/MNC for both SIMs. It also survives module disable and needs investigation.
- **Not re-verified in the latest run:** dialer launch/crash behavior and SIM2 calling.

### When the module is disabled

Tested by disabling the module and rebooting:

- `com.spreadtrum.ims` and `ims_bridged` are not mounted or running.
- IMS registration state is `0` on both phones and no `onImsMmTelConnected` event occurs; VoLTE is unavailable.
- The three module overlays disappear and `apns-conf.xml` reverts to the stock file.
- `persist.*` properties set by the module survive disabling, so disabling is not a complete revert.

### General limitations

- **Carrier provisioning:** VoWiFi and VoLTE availability depend on the carrier provisioning them for the SIM/APN profile. A SIM whose carrier does not provision VoLTE/VoWiFi stays on the legacy H+ stack.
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
