#!/system/bin/sh
BRAND_ID="blackshark"
_b="$(getprop ro.product.brand 2>/dev/null | tr 'A-Z' 'a-z')"
case "$_b" in
  *blackshark*|*shark*) BRAND_MATCH=1 ;;
  *) BRAND_MATCH=0 ;;
esac

brand_apply(){
  if [ "$BRAND_MATCH" != "1" ]; then
    skp "device ini bukan Black Shark (brand=$_b) - knob dilewati"
    return 0
  fi
  echo "  info: Black Shark (JOYUI) $(getprop ro.blackshark.version 2>/dev/null) (android $(getprop ro.build.version.release))"
  echo "  knob yang ADA di device ini:"
  discover global 'game|perf|boost|speed|thermal|shark'
  discover secure 'game|perf|boost|speed|thermal|shark'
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
