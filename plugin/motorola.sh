#!/system/bin/sh
BRAND_ID="motorola"
_b="$(getprop ro.product.brand 2>/dev/null | tr 'A-Z' 'a-z')"
case "$_b" in
  *motorola*|*moto*) BRAND_MATCH=1 ;;
  *) BRAND_MATCH=0 ;;
esac

brand_apply(){
  if [ "$BRAND_MATCH" != "1" ]; then
    skp "device ini bukan Motorola (brand=$_b) - knob dilewati"
    return 0
  fi
  echo "  info: Motorola (My UX) $(getprop ro.motorola.build.version 2>/dev/null) (android $(getprop ro.build.version.release))"
  echo "  knob yang ADA di device ini:"
  discover global 'game|perf|boost|speed|thermal|motorola'
  discover secure 'game|perf|boost|speed|thermal|motorola'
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
