#!/system/bin/sh
BRAND_ID="infinix"
_b="$(getprop ro.product.brand 2>/dev/null | tr 'A-Z' 'a-z')"
case "$_b" in
  *infinix*|*tecno*|*itel*|*transsion*) BRAND_MATCH=1 ;;
  *) BRAND_MATCH=0 ;;
esac

brand_apply(){
  if [ "$BRAND_MATCH" != "1" ]; then
    skp "device ini bukan Infinix/Tecno/itel (brand=$_b) - knob XOS dilewati"
    return 0
  fi
  echo "  info: XOS/HiOS $(getprop ro.build.xos.version)$(getprop ro.build.hios.version) (android $(getprop ro.build.version.release))"
  echo "  knob Infinix yang ADA di device ini:"
  discover global 'game|perf|boost|speed|thermal|power'
  discover secure 'game|perf|boost|speed|power'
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
