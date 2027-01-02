#!/system/bin/sh
MODDIR=${0%/*}
. "$MODDIR/common/updater.sh"
case "${1:-scan}" in
  scan) run_scan ;;
  status) show_status ;;
  *) echo "Usage: action.sh [scan|status]" >&2; exit 2 ;;
esac
