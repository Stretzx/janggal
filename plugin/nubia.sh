#!/system/bin/sh
BRAND_ID="nubia"
_b="$(getprop ro.product.brand 2>/dev/null | tr 'A-Z' 'a-z')"
case "$_b" in
  *nubia*|*redmagic*|*red* ) BRAND_MATCH=1 ;;
  *) BRAND_MATCH=0 ;;
esac

brand_apply(){
  if [ "$BRAND_MATCH" != "1" ]; then
    skp "device ini bukan Nubia/RedMagic (brand=$_b) - knob Red Magic OS dilewati"
    return 0
  fi
  echo "  info: Red Magic OS $(getprop ro.build.nubia.rom.name) (android $(getprop ro.build.version.release))"
  echo "  info: fan mode sekarang = $(settings get global fan_mode 2>/dev/null)"
  echo "  knob Nubia/RedMagic yang ADA di device ini:"
  discover global 'game|perf|boost|speed|thermal|fan|nubia|touch|gpu'
  discover secure 'game|perf|boost|speed|nubia'
  case "$1" in
    launch)
      setns_if global NubiaperformanceMode "com.dts.freefireth+300,com.mobile.legends+300,com.mojang.minecraftpe+300,com.netease.newspike+200,com.dts.freefiremax+300,com.roblox.client+300,com.kurogame.wutheringwaves.global+300,com.moco.crgame+300,"
      setns_if global NubiaperformanceTouchFollow "com.mobile.legends+0,com.mojang.minecraftpe+0,com.roblox.client+0,com.dts.freefireth+0,"
      setns_if global NubiaperformanceTouchMicroSensitive "com.mobile.legends+0,com.mojang.minecraftpe+0,com.roblox.client+0,com.dts.freefireth+0,"
      setns_if global NubiaperformanceTouchSen "com.mobile.legends+0,com.mojang.minecraftpe+0,com.roblox.client+0,com.dts.freefireth+0,"
      setns_if global db_game_strengthen_mode_list "null,com.dts.freefireth+1,com.mobile.legends+1,com.mojang.minecraftpe+0,com.roblox.client+0,com.dts.freefiremax+0"
      setns_if global db_game_strengthen_packagename "com.dts.freefireth"
      ;;
    performance|gaming|cpu|ai)
      setns_if global game_mode 1
      setns_if global performance_mode 1
      setns_if global NubiaperformanceMode "com.dts.freefireth+300,com.mobile.legends+300,com.mojang.minecraftpe+300,com.netease.newspike+200,com.dts.freefiremax+300,com.roblox.client+300,com.kurogame.wutheringwaves.global+300,com.moco.crgame+300,"
      setns_if global NubiaperformanceTouchFollow "com.mobile.legends+0,com.mojang.minecraftpe+0,com.roblox.client+0,com.dts.freefireth+0,"
      setns_if global NubiaperformanceTouchMicroSensitive "com.mobile.legends+0,com.mojang.minecraftpe+0,com.roblox.client+0,com.dts.freefireth+0,"
      setns_if global NubiaperformanceTouchSen "com.mobile.legends+0,com.mojang.minecraftpe+0,com.roblox.client+0,com.dts.freefireth+0,"
      setns_if global db_game_strengthen_mode_list "null,com.dts.freefireth+1,com.mobile.legends+1,com.mojang.minecraftpe+0,com.roblox.client+0,com.dts.freefiremax+0"
      setns_if global db_game_strengthen_packagename "com.dts.freefireth"
      setns_if global app_restriction_enabled true
      setns_if global auto_wifi 1
      setns_if global assisted_gps_enabled 1
      setns_if global adaptive_connectivity_enabled 1
      setns_if global captive_portal_mode 0
      ;;
    restore)
      for k in NubiaperformanceMode NubiaperformanceTouchFollow NubiaperformanceTouchMicroSensitive NubiaperformanceTouchSen db_game_strengthen_mode_list db_game_strengthen_packagename; do
        delns global "$k"
      done
      ;;
    battery|balanced|reset)
      setns_if global game_mode 0
      setns_if global performance_mode 0
      for k in NubiaperformanceMode NubiaperformanceTouchFollow NubiaperformanceTouchMicroSensitive NubiaperformanceTouchSen db_game_strengthen_mode_list db_game_strengthen_packagename app_restriction_enabled auto_wifi assisted_gps_enabled adaptive_connectivity_enabled captive_portal_mode; do
        delns global "$k"
      done
      ;;
  esac
}
