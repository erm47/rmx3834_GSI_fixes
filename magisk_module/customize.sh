SKIPUNZIP=0

ui_print "***********************************************"
ui_print "       Realme Note 50 (RMX3834) GSI Fixes     "
ui_print "  Brightness / VoLTE / VoWiFi / 90Hz / Camera  "
ui_print "***********************************************"

# Set permissions
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/system/system_ext/bin/ims_bridged" 0 0 0755

ui_print "- Overlay: treble-overlay-realme-rmx3834 installed"
ui_print "- CarrierConfig: treble-overlay-carrierconfig installed"
ui_print "- TeleService IMS overlay: treble-overlay-telephony-realme-rmx3834 installed (static, MMTEL)"
ui_print "- IMS Stack: com.spreadtrum.ims + ims_bridged installed"
ui_print "- Early IMS gating properties: applied in post-fs-data.sh"
ui_print "- Runtime IMS watchdog: enabled (service.sh)"
ui_print "- SELinux: Enforcing A17 rules for priv_app_36 IMS domain"
ui_print "- Brightness: Linear 1-4095 curve + auto-brightness configured"
ui_print " "
ui_print "- Installation complete! Please reboot your device."
