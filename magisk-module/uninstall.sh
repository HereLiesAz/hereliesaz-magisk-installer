#!/system/bin/sh
MODDIR=${0%/*}
rm -f "$MODDIR"/state/apk-*.apk
# Installed applications are intentionally left untouched.
