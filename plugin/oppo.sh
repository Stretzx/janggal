#!/system/bin/sh
BRAND_ID="oppo"
_b="$(getprop ro.product.brand 2>/dev/null | tr 'A-Z' 'a-z')"
case "$_b" in
  *oppo*|*realme*|*oneplus*) BRAND_MATCH=1 ;;
  *) BRAND_MATCH=0 ;;
esac

brand_apply(){
  if [ "$BRAND_MATCH" != "1" ]; then
    skp "device ini bukan OPPO/Realme/OnePlus (brand=$_b) - knob ColorOS dilewati"
    return 0
  fi
  echo "  info: ColorOS/realme UI $(getprop ro.build.version.oplusrom)$(getprop ro.build.version.realmeui) (android $(getprop ro.build.version.release))"
  echo "  knob OPPO/Realme yang ADA di device ini:"
  discover global 'game|perf|boost|speed|thermal|oplus'
  discover secure 'game|perf|boost|speed|oplus'
  case "$1" in
    performance|gaming|cpu|ai)
      setns_if global game_mode 1
      setns_if global performance_mode 1
      ;;
    battery|balanced|reset)
      setns_if global game_mode 0
      setns_if global performance_mode 0
      ;;
  esac
}
