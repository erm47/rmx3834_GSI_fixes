#!/system/bin/sh
MODDIR=${0%/*}
LOG=/data/local/tmp/imsfix.log

# Detach so init does not kill us together with the ksud service process group.
if [ "$1" != "child" ]; then
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$0" child >/dev/null 2>&1 < /dev/null &
    else
        sh "$0" child >/dev/null 2>&1 < /dev/null &
    fi
    exit 0
fi

# ---------------------------------------------------------------------------
# Runtime IMS watchdog
#
# The module used to start ims_bridged once and force-stop com.spreadtrum.ims
# once after SIM ready. If either the bridge daemon or the IMS app died later,
# nothing restarted it: calls failed (or incoming calls never arrived) until a
# reboot re-ran the whole modem + IMS bring-up.
#
# This script keeps supervising both. It is deliberately conservative:
#   * never restarts the IMS app while a call is ringing/active
#   * rate-limits restarts
#   * only does the airplane-mode radio reset for the carriers the RRO targets
#     (Egypt 60201-60204) and at most once every 15 minutes
#   * does nothing if the framework does not expose mImsRegistered, except
#     recovering a dead process
#
# Disable the loop with: setprop persist.sys.phh.ims.watchdog 0
# ---------------------------------------------------------------------------

WATCH_INTERVAL=30             # seconds between checks
RESTART_COOLDOWN=180          # minimum seconds between IMS app restarts
BRIDGED_COOLDOWN=300          # minimum seconds between ims_bridged restart attempts
RADIO_RESET_COOLDOWN=900      # minimum seconds between airplane-mode resets
NO_REG_BEFORE_RADIO_RESET=20  # checks (~10 min) before a radio reset

now_s() {
    set -- $(cat /proc/uptime)
    echo "${1%.*}"
}

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
    # Keep the log bounded; it lives in /data/local/tmp and is only for diagnostics.
    if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 262144 ]; then
        tail -n 500 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
    fi
}

ims_registered() {
    dumpsys telephony.registry 2>/dev/null | grep -Eq 'mImsRegistered[[:space:]]*=[[:space:]]*true'
}

ims_state_known() {
    dumpsys telephony.registry 2>/dev/null | grep -q 'mImsRegistered'
}

call_idle() {
    ! dumpsys telephony.registry 2>/dev/null | grep -Eq 'mCallState[[:space:]]*=[[:space:]]*[12]'
}

ims_app_running() {
    pidof com.spreadtrum.ims >/dev/null 2>&1 && return 0
    pgrep -f 'com.spreadtrum.ims' >/dev/null 2>&1 && return 0
    ps -A 2>/dev/null | grep -q '[c]om.spreadtrum.ims'
}

start_bridged() {
    _now=$(now_s)
    if ! pidof ims_bridged >/dev/null 2>&1; then
        # 0 means "never started in this boot"; do not let a small uptime
        # (late_start service runs a minute or two after boot) swallow the
        # first start.
        if [ "$bridged_last_start" -le 0 ] \
            || [ $((_now - bridged_last_start)) -ge "$BRIDGED_COOLDOWN" ]; then
            log "starting ims_bridged"
            export LD_LIBRARY_PATH=/system_ext/lib64:/system/system_ext/lib64:$LD_LIBRARY_PATH
            /system_ext/bin/ims_bridged >> "$LOG" 2>&1 &
            bridged_last_start=$_now
        fi
    fi
}

restart_ims() {
    log "restarting com.spreadtrum.ims: $*"
    am force-stop com.spreadtrum.ims >> "$LOG" 2>&1
}

volte_carrier() {
    case "$(getprop gsm.sim.operator.numeric)" in
        *60201*|*60202*|*60203*|*60204*) return 0 ;;
    esac
    return 1
}

radio_reset() {
    log "radio reset via airplane mode (IMS never registered)"
    if ! cmd connectivity airplane-mode enable >> "$LOG" 2>&1; then
        settings put global airplane_mode_on 1
        am broadcast -a android.intent.action.AIRPLANE_MODE --ez state true >> "$LOG" 2>&1
    fi
    sleep 8
    if ! cmd connectivity airplane-mode disable >> "$LOG" 2>&1; then
        settings put global airplane_mode_on 0
        am broadcast -a android.intent.action.AIRPLANE_MODE --ez state false >> "$LOG" 2>&1
    fi
    sleep 8
}

while [ "$(getprop sys.boot_completed)" != "1" ]; do sleep 2; done
log "service.sh boot_completed"

# Brightness: 12-bit HAL scale + linear slider without SystemUI gamma dead zone
setprop persist.sys.qcom-brightness 4095
setprop persist.sys.phh.linear_brightness true
setprop persist.sys.brightness.disable_gamma_conversion true
setprop sys.brightness.disable_gamma_conversion true
setprop persist.sys.phh.backlight.min 1
setprop persist.sys.phh.backlight.max 4095
setprop persist.sys.phh.backlight.scale 1
chmod 0666 /sys/class/backlight/sprd_backlight/brightness 2>/dev/null

# Ensure SystemUI reloads BrightnessUtils with sDisableGammaConversion = true
killall com.android.systemui 2>/dev/null

# Let the real IMS stack decide VoLTE/VoWiFi
setprop persist.vendor.sys.volte.enable true
setprop persist.vendor.sys.single.imsstack true
setprop persist.ims.apn ims
setprop persist.sys.phh.ims.flavour unisoc
setprop persist.sys.phh.ims.unisoc true

settings put global hidden_api_policy 1

# Enable custom device and carrier overlays.
# The TeleService IMS overlay (me.phh.treble.overlay.realme.rmx3834.telephony)
# is static (priority 250), so it auto-enables at boot; no enable call needed.
cmd overlay enable me.phh.treble.overlay.realme.rmx3834 >> "$LOG" 2>&1
cmd overlay enable me.phh.treble.overlay.carrierconfig >> "$LOG" 2>&1
cmd overlay enable me.phh.treble.overlay.sprdims_telephony >> "$LOG" 2>&1

bridged_last_start=0
start_bridged

# The IMS app starts before the modem/RIL is up and never retries (RADIO_NOT_AVAILABLE).
# Wait for the SIM stack, then give it one clean start. If the framework already
# reports a healthy registration, leave it alone.
n=0
while [ $n -lt 60 ]; do
    case "$(getprop gsm.sim.state)" in *LOADED*|*READY*) break;; esac
    sleep 2; n=$((n+1))
done
sleep 10

last_restart=0
if ims_state_known; then
    if ims_registered; then
        log "post-sim: IMS already registered; not restarting the app"
    else
        restart_ims "post-sim: not registered"
        last_restart=$(now_s)
    fi
else
    restart_ims "post-sim: registry state unknown; legacy restart"
    last_restart=$(now_s)
fi

if [ "$(getprop persist.sys.phh.ims.watchdog)" = "0" ]; then
    log "watchdog disabled by persist.sys.phh.ims.watchdog=0"
    exit 0
fi

log "watchdog started (interval=${WATCH_INTERVAL}s)"
was_registered=0
unreg_count=0
last_radio_reset=0

while true; do
    sleep "$WATCH_INTERVAL"
    start_bridged
    _now=$(now_s)

    if ims_registered; then
        if [ "$was_registered" != "1" ]; then
            log "IMS registered"
        fi
        was_registered=1
        unreg_count=0
        continue
    fi

    if ! ims_state_known; then
        # The framework does not expose mImsRegistered on this GSI. Only
        # recover a dead process; do not guess about registration.
        if ! ims_app_running \
            && { [ "$last_restart" -le 0 ] || [ $((_now - last_restart)) -ge "$RESTART_COOLDOWN" ]; }; then
            restart_ims "process dead (registry state unknown)"
            last_restart=$_now
        fi
        continue
    fi

    # Never touch the IMS app while a call is ringing or active.
    if ! call_idle; then
        continue
    fi

    unreg_count=$((unreg_count + 1))

    if ! ims_app_running; then
        if [ "$last_restart" -le 0 ] || [ $((_now - last_restart)) -ge "$RESTART_COOLDOWN" ]; then
            restart_ims "process dead"
            last_restart=$_now
            unreg_count=0
        fi
        continue
    fi

    if [ "$was_registered" = "1" ] && [ "$unreg_count" -ge 2 ] \
        && { [ "$last_restart" -le 0 ] || [ $((_now - last_restart)) -ge "$RESTART_COOLDOWN" ]; }; then
        restart_ims "registration dropped"
        last_restart=$_now
        unreg_count=0
        was_registered=0
    elif [ "$was_registered" = "0" ] \
        && [ "$unreg_count" -ge "$NO_REG_BEFORE_RADIO_RESET" ] \
        && { [ "$last_radio_reset" -le 0 ] || [ $((_now - last_radio_reset)) -ge "$RADIO_RESET_COOLDOWN" ]; } \
        && volte_carrier; then
        radio_reset
        last_radio_reset=$(now_s)
        unreg_count=0
    fi
done
