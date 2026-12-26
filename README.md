# Realme Note 50 (RMX3834) GSI Fixes

KernelSU / Magisk / APatch module for running GSI ROMs on the **Realme Note 50 (RMX3834, Unisoc Tiger T612)**.

## How to build the module

The flashable zip is the contents of `magisk_module/` zipped at its root (not inside a subfolder):

```bash
cd magisk_module
zip -r -9 ../realme_note_50_gsi_fix_module.zip .
```

Install the resulting `realme_note_50_gsi_fix_module.zip` from KernelSU / Magisk / APatch and reboot. Rebuild the zip after changing files in `magisk_module/`; a committed zip may be older than the source tree.

Overlays and the IMS app are prebuilt and shipped under `magisk_module/system/`. `zipalign.py` is included if you rebuild APKs.

## Supported Android versions

- **Android 17 GSI** — current work in progress (`android17` branch, module `v1.2-a17`), tested on RMX3834 arm64 with KernelSU.
- **Android 16 GSI** — older `main` / `android16` line (module `v1.1`), not re-verified in the latest tests.
- **Android 14/15 and other devices** — not supported by this repository.

## What currently works

Verified live on RMX3834, Android 17 GSI, module `v1.2-a17` **enabled**:

- Module mounts its IMS stack (`/system/system_ext/priv-app/ims/ims.apk`, `ims_bridged` and libraries), product overlays and `apns-conf.xml`.
- `ims_bridged` and `com.spreadtrum.ims` run; the IMS app runs in SELinux domain `priv_app_36`.
- **Vodafone SIM (SIM1 / phone 0)** registers IMS over LTE: `mImsMmTelRegistrationState = 2`, with `onImsMmTelConnected imsTransportType=WWAN`.
- A VoLTE call test on Vodafone worked without issues (user-reported, 2026-12-25).
- Active CarrierConfig reports `carrier_volte_available_bool = true` and `carrier_wfc_ims_available_bool = true`.
- MMTEL package resolves to `com.spreadtrum.ims`:
  `cmd overlay lookup com.android.phone com.android.phone:string/config_ims_mmtel_package`
- **WE SIM (SIM2 / phone 1)** stays off IMS: `mImsMmTelRegistrationState = 0` (old compatibility stack).

## What currently breaks

**When the module is disabled** (tested by disabling and rebooting):

- `com.spreadtrum.ims` and `ims_bridged` are absent and not running; IMS registration is `0` on both phones, so VoLTE is unavailable.
- Module overlays (`carrierconfig`, `realme.rmx3834`, `realme.rmx3834.telephony`) disappear and `apns-conf.xml` reverts to stock.
- Cached carrier config in `/data/user_de/0/com.android.phone/files/` still reports VoLTE/WiFi Calling as available and lists `mccmnc = [60203]` for both SIMs (actual SIMs are 60202 Vodafone and 60204 WE). The cache is stale and needs investigation.
- `persist.*` properties set by the module survive disabling, so disabling is not a clean revert.

**When the module is enabled** (current `v1.2-a17` build):

- `service.sh` watchdog cannot read `mImsRegistered` from `dumpsys telephony.registry` on Android 17. It logs `post-sim: registry state unknown; legacy restart` and cannot detect a later registration drop.
- `cmd overlay enable` on immutable static overlays throws `SecurityException: commit failed` and writes stack traces to `/data/local/tmp/imsfix.log`.
- `sepolicy.rule` still uses the old `:property set` class. Android 17 exposes `property_service` instead; the corrected rules are pending validation and a rebuilt zip.
- `ActivityManager: Permission Denial: not allowed to send broadcast com.spreadtrum.ims.VOLTE_REGISTED` repeats on IMS registration; the cause is unresolved.
- Logcat shows `SecurityException: Not allowed to bind to service ... pkg=com.spreadtrum.ims` for QualifiedNetworksService, NetworkService and DataService on both phones.
- Brightness/adaptive brightness, 90 Hz refresh, cameras, dialer behavior and WE SIM calling were **not re-verified** in the latest test.
