#!/system/bin/sh
BRAND_ID="redmi"
_b="$(getprop ro.product.brand 2>/dev/null | tr 'A-Z' 'a-z')"
case "$_b" in
  *redmi*|*xiaomi*|*poco*) BRAND_MATCH=1 ;;
  *) BRAND_MATCH=0 ;;
esac

brand_apply(){
  if [ "$BRAND_MATCH" != "1" ]; then
    skp "device ini bukan Redmi/Xiaomi/POCO (brand=$_b) - knob MIUI dilewati"
    return 0
  fi
  echo "  info: ROM $(getprop ro.miui.ui.version.name)$(getprop ro.mi.os.version.name) (android $(getprop ro.build.version.release))"
  echo "  info: speed_mode_enable sekarang = $(settings get secure speed_mode_enable 2>/dev/null)"
  case "$1" in
    performance|gaming|cpu|ai)
      setns_if secure speed_mode_enable 1
      ;;
    battery|balanced|reset)
      setns_if secure speed_mode_enable 0
      ;;
  esac
}
