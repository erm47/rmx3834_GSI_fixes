# Runtime IMS recovery (VoLTE / VoWiFi)

## Symptom

On a GSI, calls work for a while, then:

- outgoing calls fail and the dialer/IMS process appears to respawn,
- incoming calls do not ring, or ring but cannot be answered,
- a quick reboot fixes it.

The module used to fix this only at boot. Nothing repaired the IMS runtime
after a crash, a registration drop, or the bridge daemon dying.

## Why the old module was fragile

`service.sh` did two things exactly once:

1. start `ims_bridged` if it was not already running,
2. after the SIM reached `LOADED`/`READY`, run `am force-stop com.spreadtrum.ims`
   so telephony would bind the IMS app again.

After that the script exited. There was no supervisor for either process, and
`post-fs-data.sh` never mounted the APN file or the `ims_bridged.rc`:

| Weak point | Consequence |
| --- | --- |
| `ims_bridged` started with `&`, no supervisor | If it dies, VoWiFi packet marking is gone until reboot |
| One-shot `am force-stop` | If it races the framework binding, the IMS app can stay dead until reboot |
| `system/system_ext/etc/init/ims_bridged.rc` shipped but never mounted | init never creates/restarts the service |
| `system/product/etc/apns-conf.xml` shipped but never mounted | the IMS APN fix was inert |
| `sepolicy.rule` allowed the property socket but not `set` on property types | `avc: denied { set } for property=...` can still crash the IMS app |
| Bundled IMS APK is Android 14 and has no `sharedUserId` | it runs as `priv_app` (A16) / `priv_app_36` (A17), not `android.uid.phone`, so some framework UID checks fail |

The reboot worked because it re-ran the whole modem + IMS bring-up; the module
never did that again.

## What changed in v1.2-a17 (Android 17 branch)

Android 17 splits privileged apps in `plat_seapp_contexts` by target SDK:
`targetSdk >= 37` keeps `priv_app`, while `targetSdk < 37` enters
`priv_app_36`. The bundled `com.spreadtrum.ims` APK is targetSdk 34, so on A17
it runs as `priv_app_36`; the v1.1 `priv_app` grants did not apply.

### 1. SELinux rules use `priv_app_36`

Every allow rule in the `android17` `sepolicy.rule` (including the reverse
`rild`/`hal_telephony_default` rules, service lookups, property socket, and
property `set` rules) uses `priv_app_36`. The `android16` branch keeps the
`priv_app` rules. The diagnostic template at the bottom now suggests
`allow priv_app_36 <type>:property set`.

### 2. Static TeleService IMS selection overlay

`config_ims_mmtel_package` and `config_ims_rcs_package` are TeleService
(`com.android.phone`) resources, not framework resources, so the strings in
`treble-overlay-realme-rmx3834.apk` (target `android`) never applied. A17 also
ships `langsdorff-overlay-telephony-ims.apk` (non-static, priority 80, points
at an absent package) and non-static `sprdims_telephony` (priority 79, enabled
late by `service.sh`).

The new `treble-overlay-telephony-realme-rmx3834.apk`
(`me.phh.treble.overlay.realme.rmx3834.telephony`) is a static RRO with
priority 250 targeting `com.android.phone`. It sets only
`config_ims_mmtel_package` to `com.spreadtrum.ims`; it does not set
`config_ims_rcs_package` because the bundled APK does not advertise RCS. Since
the overlay is static, it is active from boot and outranks both A17 overlays.
`post-fs-data.sh` already copies all `system/product/overlay/*` files into the
tmpfs overlay.

### 3. Early IMS gating properties

`post-fs-data.sh` now sets the gating properties before PackageManager scans
the app, so the first bind does not race `service.sh` (which waits for
`sys.boot_completed` and SIM state):

```
setprop persist.vendor.sys.volte.enable true
setprop persist.vendor.sys.single.imsstack true
setprop persist.dbg.wfc_avail_ovr 1
```

### 4. Module metadata

`module.prop` is `v1.2-a17` / `versionCode=3`, and the rebuilt
`realme_note_50_gsi_fix_module.zip` includes the new overlay and updated
scripts/rules. The device tree is unchanged.

## What changed in v1.1

### 1. `service.sh` is now a watchdog

After the existing boot-time setup (brightness props, overlays, IMS props) it
enters a loop every 30 seconds:

- restart `ims_bridged` if `pidof ims_bridged` is empty (5 minute cooldown),
- restart `com.spreadtrum.ims` if the process is dead (3 minute cooldown),
- restart the app if IMS was registered and then dropped on two consecutive
  checks (3 minute cooldown),
- if the app is alive but IMS has never registered for ~10 minutes, toggle
  airplane mode once (15 minute cooldown) to force a fresh radio + IMS
  registration.

It never touches the IMS app while a call is ringing or active
(`mCallState=1/2`).

The airplane-mode reset is limited to the carriers the carrierconfig RRO
targets (`gsm.sim.operator.numeric` containing `60201`-`60204`). On any other
carrier the watchdog still restarts a dead process, but it will not toggle the
radio.

If the framework does not expose `mImsRegistered` in
`dumpsys telephony.registry`, the watchdog falls back to process liveness only
and does not guess about registration.

### 2. APNs are actually mounted

`post-fs-data.sh` now copies `system/product/etc/apns-conf.xml` into the tmpfs
payload and overlays `/system/product/etc`. The file was already in the zip but
had no effect before.

### 3. SELinux property `set` rules

`sepolicy.rule` adds the property-type permissions the IMS app needs at
call setup. On `android17` they use `priv_app_36`; on `android16` they use
`priv_app`:

```
# android17 branch (A17: targetSdk < 37 -> priv_app_36)
allow priv_app_36 vendor_default_prop:property set
allow priv_app_36 radio_prop:property set
allow priv_app_36 system_prop:property set
```

The existing `property_socket` write + `init` connectto rules are kept (with
`priv_app_36` on `android17`).

### 4. `ims_bridged.rc` note

The rc file is still shipped, but it is not mounted at post-fs-data because
init has already parsed `/system_ext/etc/init` by then. It remains useful for a
device build that can place it in the image before init runs.

## Log

Everything goes to `/data/local/tmp/imsfix.log`:

```bash
adb shell su -c "cat /data/local/tmp/imsfix.log"
```

Typical lines:

```
post-fs-data start ...
mounted /system/product/overlay
mounted /system/product/etc
service.sh boot_completed
watchdog started (interval=30s)
IMS registered
restarting com.spreadtrum.ims: registration dropped
starting ims_bridged
radio reset via airplane mode (IMS never registered)
```

If an overlay failed you will see `FAILED /system/...` from
`post-fs-data.sh`. If the IMS package is not installed, check
`pm path com.spreadtrum.ims`.

## Verification

```bash
# Is the bridge alive?
adb shell su -c "pidof ims_bridged"

# Is the IMS app alive and what UID does it run as?
adb shell su -c "ps -A -o USER,PID,NAME | grep -i spreadtrum"

# Real IMS registration (not just the VoLTE icon)
adb shell su -c "dumpsys telephony.registry | grep -i mImsRegistered"

# Watchdog self-test: kill the bridge, wait one interval, check the log
adb shell su -c "kill \$(pidof ims_bridged)"
adb shell su -c "sleep 35; tail -n 20 /data/local/tmp/imsfix.log"
```

`pidof ims_bridged` should return a PID again and the log should contain a new
`starting ims_bridged` line.

## Tuning / disabling

- Disable the recovery loop while keeping the boot-time fixes:

  ```bash
  adb shell su -c "setprop persist.sys.phh.ims.watchdog 0"
  ```

  The property is also written by `system.prop` (`=1` by default). A reboot
  re-applies it.

- The intervals are constants at the top of `service.sh`:

  ```sh
  WATCH_INTERVAL=30
  RESTART_COOLDOWN=180
  BRIDGED_COOLDOWN=300
  RADIO_RESET_COOLDOWN=900
  NO_REG_BEFORE_RADIO_RESET=20
  ```

- To extend the radio-reset carrier list, edit `volte_carrier()` in
  `service.sh` and add the MCCMNC patterns.

## Remaining limitation: the IMS app identity

The module ships an Android 14 `ims.apk` (`versionCode 34`) with **no**
`sharedUserId`. The stock Android 15 APK extracted from the device has
`sharedUserId="android.uid.phone"`. On a GSI the module's app therefore runs as
`priv_app` on Android 16 and `priv_app_36` on Android 17 (`targetSdk 34 < 37`),
and some telephony framework checks compare the caller UID with the phone UID.
Those checks cannot be fixed with `privapp-permissions`; they need the app to
run as `android.uid.phone`. On `android17`, the static TeleService overlay makes
package selection deterministic from boot, but does not change the UID
identity.

The clean fix is a device-tree / device-specific GSI build:

- ship the stock IMS APK as a prebuilt signed with the build's platform key,
- keep `sharedUserId="android.uid.phone"`,
- put `ims_bridged.rc` in `/system_ext/etc/init` at build time so init
  supervises it,
- put the SELinux rules in the device `sepolicy` instead of live-patching.

That also removes the tmpfs overlay race, because `PackageManager` scans the
IMS app from the image at boot. See the README's "Upstream / device-tree
integration" note for the layout.

Until then the watchdog is the recovery mechanism: it does not make the app
identity correct, but it turns "calls dead until reboot" into "calls recover
within a minute" in the common crash/registration-drop cases.

## If it still fails

Capture the following before rebooting:

```bash
adb shell su -c "dumpsys package com.spreadtrum.ims | grep -E 'userId=|versionName|granted=true'"
adb shell su -c "dumpsys telephony.registry | grep -iE 'mImsRegistered|mCallState'"
adb shell su -c "dmesg | grep 'avc: denied' | tail -50"
adb shell su -c "logcat -b all -d | grep -iE 'avc: denied|com.spreadtrum.ims|FATAL EXCEPTION|ImsResolver' | tail -300"
```

An `avc: denied { set } for property=...` line names the missing type in
`tcontext=u:object_r:<type>:s0`; add `allow priv_app_36 <type>:property set` to
`sepolicy.rule` on `android17` (or `allow priv_app <type>:property set` on
`android16`). A `FATAL EXCEPTION` in `com.spreadtrum.ims` is the app crash
that the watchdog is recovering from; the stack trace names the missing
permission or API.
