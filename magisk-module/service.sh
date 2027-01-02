#!/system/bin/sh
MODDIR=${0%/*}
(
  sleep 90
  "$MODDIR/action.sh" scan >>"$MODDIR/updater.log" 2>&1
  while true; do
    sleep 21600
    "$MODDIR/action.sh" scan >>"$MODDIR/updater.log" 2>&1
  done
) &
