#!/system/bin/sh
SKIPUNZIP=0
ui_print "Az Release Updater"
ui_print "Configure /data/adb/modules/az_release_updater/config.conf after flashing."
ui_print "Requires curl, unzip and an Android-compatible aapt executable."
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/customize.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/common/updater.sh" 0 0 0755
set_perm "$MODPATH/config.conf" 0 0 0600
