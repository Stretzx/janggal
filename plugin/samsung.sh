#!/system/bin/sh
BRAND_ID="samsung"
_b="$(getprop ro.product.brand 2>/dev/null | tr 'A-Z' 'a-z')"
case "$_b" in
  *samsung*|*galaxy*) BRAND_MATCH=1 ;;
  *) BRAND_MATCH=0 ;;
esac

brand_apply(){
  if [ "$BRAND_MATCH" != "1" ]; then
    skp "device ini bukan Samsung (brand=$_b) - knob dilewati"
    return 0
  fi
  echo "  info: Samsung (One UI) $(getprop ro.build.version.oneui 2>/dev/null) (android $(getprop ro.build.version.release))"
  echo "  knob yang ADA di device ini:"
  discover global 'game|perf|boost|speed|thermal|samsung|gos'
  discover secure 'game|perf|boost|speed|thermal|samsung|gos'
  case "$1" in
    performance|gaming|cpu|ai)
      setns_if global game_mode 1
      setns_if global performance_mode 1
      setns_if secure game_auto_temperature_control 0
      ;;
    battery|balanced|reset)
      setns_if global game_mode 0
      setns_if global performance_mode 0
      setns_if secure game_auto_temperature_control 1
      ;;
  esac
}
