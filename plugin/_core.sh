#!/system/bin/sh
set +e

SXB_CORE_VER="2027-01-01a"

MODE="$1"
shift 2>/dev/null
ARGS="$*"
BRAND_ID="${BRAND_ID:-all}"

OK=0; SKIP=0; FAIL=0; APPLIED=""

ok(){  OK=$((OK+1));   APPLIED="$APPLIED|$1"; echo "  [ok]   $1"; }
skp(){ SKIP=$((SKIP+1)); echo "  [skip] $1"; }
bad(){ FAIL=$((FAIL+1)); echo "  [fail] $1"; }

SXB_DIR="${SXB_DIR:-/data/local/tmp}"
STATE="$SXB_DIR/sxb_plugin_state"
EXTRA="$SXB_DIR/sxb_plugin_extra"
DEXLOG="$SXB_DIR/sxb_dexopt.log"
STATE_OK=0
if [ -d "$SXB_DIR" ] && [ -w "$SXB_DIR" ]; then
  STATE_OK=1
elif mkdir -p "$SXB_DIR" 2>/dev/null && [ -w "$SXB_DIR" ]; then
  STATE_OK=1
fi
sxb_remember(){
  [ "$STATE_OK" = "1" ] || return 0
  grep -q "^$1 $2 " "$STATE" 2>/dev/null && return 0
  cur=$(settings get "$1" "$2" 2>/dev/null)
  { echo "$1 $2 ${cur:-null}" >> "$STATE"; } 2>/dev/null
  return 0
}
sxb_remember_extra(){
  [ "$STATE_OK" = "1" ] || return 0
  case "$1" in
    dispmode|matchpref) xkey="$1" ;;
    *) xkey="$1 $2" ;;
  esac
  grep -q "^$xkey " "$EXTRA" 2>/dev/null && return 0
  { echo "$1 $2 ${3:-}"; } >> "$EXTRA" 2>/dev/null
  return 0
}
sxb_restore(){
  [ "$STATE_OK" = "1" ] || return 1
  [ -s "$STATE" ] || return 1
  while read -r ns k v; do
    [ -z "$ns" ] && continue
    if [ -z "$v" ] || [ "$v" = "null" ]; then
      if settings delete "$ns" "$k" >/dev/null 2>&1; then ok "restore $ns $k -> default (dihapus)"; else skp "$ns $k (sudah default)"; fi
    else
      if settings put "$ns" "$k" "$v" >/dev/null 2>&1; then ok "restore $ns $k=$v (nilai asli)"; else skp "restore $ns $k=$v (ditolak ROM, dilewati)"; fi
    fi
  done < "$STATE"
  rm -f "$STATE" 2>/dev/null
  return 0
}
sxb_restore_extra(){
  [ "$STATE_OK" = "1" ] || return 1
  [ -s "$EXTRA" ] || return 1
  echo "  pemulihan tambahan (bucket App Standby + kompilasi AOT + device_config + appops + display):"
  while read -r kind a b; do
    [ -z "$kind" ] && continue
    case "$kind" in
      bucket)
        if am set-standby-bucket "$a" "$b" >/dev/null 2>&1; then ok "bucket $a -> $b (nilai asli)"; else skp "bucket $a (gagal dipulihkan)"; fi ;;
      compiled)
        dexopt_reset "$a" ;;
      dcfg)
        ns=$(echo "$a" | cut -d/ -f1); key=$(echo "$a" | cut -d/ -f2)
        if [ -z "$ns" ] || [ -z "$key" ]; then skp "dcfg baris rusak"; continue; fi
        if [ -z "$b" ]; then
          if device_config delete "$ns" "$key" >/dev/null 2>&1; then ok "dcfg $ns $key -> default (dihapus)"; else skp "dcfg $ns $key"; fi
        else
          if device_config put "$ns" "$key" "$b" >/dev/null 2>&1; then ok "dcfg $ns $key -> $b (nilai asli)"; else skp "dcfg $ns $key"; fi
        fi ;;
      appops)
        pkg=$(echo "$a" | cut -d/ -f1); op=$(echo "$a" | cut -d/ -f2)
        if [ -z "$pkg" ] || [ -z "$op" ]; then skp "appops baris rusak"; continue; fi
        [ -z "$b" ] && b="default"
        if cmd appops set "$pkg" "$op" "$b" >/dev/null 2>&1; then ok "appops $pkg $op -> $b"; else skp "appops $pkg $op"; fi ;;
      dispmode)
        if cmd display clear-user-preferred-display-mode 0 >/dev/null 2>&1; then ok "display mode -> clear (kembali otomatis)"; else skp "display clear-user-preferred-display-mode"; fi ;;
      matchpref)
        if [ -z "$a" ]; then a=1; fi
        if cmd display set-match-content-frame-rate-pref "$a" >/dev/null 2>&1; then ok "match content frame rate -> $a (nilai asli)"; else skp "match content frame rate -> $a"; fi ;;
    esac
  done < "$EXTRA"
  rm -f "$EXTRA" 2>/dev/null
  return 0
}

sxb_state_clear(){
  rm -f "$STATE" "$EXTRA" 2>/dev/null
  return 0
}
sxb_brand_used(){
  [ "$STATE_OK" = "1" ] || return 0
  f="$SXB_DIR/sxb_brands_used"
  grep -qx "$BRAND_ID" "$f" 2>/dev/null && return 0
  echo "$BRAND_ID" >> "$f" 2>/dev/null
  return 0
}

mem_avail_mb(){
  v=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo 2>/dev/null)
  [ -z "$v" ] && v=$(awk '/^MemFree:/{print $2}' /proc/meminfo 2>/dev/null)
  case "$v" in ''|*[!0-9]*) echo 0 ;; *) echo $((v/1024)) ;; esac
}
mem_total_mb(){
  v=$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null)
  case "$v" in ''|*[!0-9]*) echo 0 ;; *) echo $((v/1024)) ;; esac
}
free_data_mb(){
  v=$(df /data 2>/dev/null | awk 'NR>1{print $4; exit}')
  case "$v" in ''|*[!0-9]*) echo 0 ;; *) echo $((v/1024)) ;; esac
}
th_status(){
  s=$(dumpsys thermalservice 2>/dev/null | awk -F': *' '/Thermal Status/{print $2; exit}' | tr -dc '0-9')
  echo "${s:-?}"
}

kill_bg(){
  b=$(mem_avail_mb)
  if am kill-all >/dev/null 2>&1; then
    sleep 1
    a=$(mem_avail_mb)
    d=$((a-b))
    [ "$d" -ge 0 ] && d="+$d"
    ok "proses cache dibuang (am kill-all): RAM bebas ${b} MB -> ${a} MB (${d} MB)"
  else
    skp "am kill-all tidak didukung ROM ini"
  fi
}

standby_active(){
  pkg="$1"
  [ -z "$pkg" ] && return 0
  cur=$(am get-standby-bucket "$pkg" 2>/dev/null | tr -d '\r' | tr -dc '0-9')
  [ -n "$cur" ] && sxb_remember_extra bucket "$pkg" "$cur"
  if am set-standby-bucket "$pkg" active >/dev/null 2>&1; then
    now=$(am get-standby-bucket "$pkg" 2>/dev/null | tr -d '\r' | tr -dc '0-9')
    if [ "$now" = "10" ]; then ok "bucket $pkg -> active (asli: ${cur:-?})"; else skp "bucket $pkg terbaca '${now:-?}'"; fi
  else
    skp "set-standby-bucket $pkg (butuh Android 9+)"
  fi
}
standby_games(){
  if [ -z "$ARGS" ]; then skp "bucket game: belum ada game di daftar aplikasi (tambah di tab Games)"; return 0; fi
  n=0
  for p in $ARGS; do
    n=$((n+1)); [ "$n" -gt 12 ] && break
    standby_active "$p"
  done
}

DCFG_PHANTOM_NS="activity_manager"
DCFG_PHANTOM_KEY="max_phantom_processes"
DCFG_PHANTOM_MAX="2147483647"
phantom_processes(){
  prev=$(device_config get "$DCFG_PHANTOM_NS" "$DCFG_PHANTOM_KEY" 2>/dev/null | tr -d '\r')
  [ "$prev" = "null" ] && prev=""
  case "$prev" in *[!0-9]*|"") prev_mark="" ;; *) prev_mark="$prev" ;; esac
  sxb_remember_extra dcfg "$DCFG_PHANTOM_NS/$DCFG_PHANTOM_KEY" "$prev_mark"
  if device_config put "$DCFG_PHANTOM_NS" "$DCFG_PHANTOM_KEY" "$DCFG_PHANTOM_MAX" >/dev/null 2>&1; then
    now=$(device_config get "$DCFG_PHANTOM_NS" "$DCFG_PHANTOM_KEY" 2>/dev/null | tr -d '\r')
    if [ "$now" = "$DCFG_PHANTOM_MAX" ]; then ok "phantom processes dimatikan (asli: ${prev_mark:-?})"; else skp "phantom processes (baca-balik '${now:-?}')"; fi
  else
    skp "phantom processes (device_config ditolak ROM ini)"
  fi
}
appops_allow(){
  pkg="$1"
  [ -z "$pkg" ] && return 0
  op="RUN_ANY_IN_BACKGROUND"
  prev=$(cmd appops get "$pkg" "$op" 2>/dev/null | grep -m1 "$op" | awk '{print $NF}' | tr -d '\r;:' | tr 'A-Z' 'a-z')
  case "$prev" in allow|ignore|deny|default|foreground) ;; *) prev="" ;; esac
  sxb_remember_extra appops "$pkg/$op" "$prev"
  if cmd appops set "$pkg" "$op" allow >/dev/null 2>&1; then
    now=$(cmd appops get "$pkg" "$op" 2>/dev/null | grep -m1 "$op" | awk '{print $NF}' | tr -d '\r;:' | tr 'A-Z' 'a-z')
    if [ "$now" = "allow" ]; then ok "background $pkg -> allow (asli: ${prev:-?})"; else skp "background $pkg (ROM tak melaporkan balik)"; fi
  else
    skp "background $pkg (appops ditolak ROM ini)"
  fi
}
appops_games(){
  if [ -z "$ARGS" ]; then skp "background game: belum ada game di daftar aplikasi (tambah di tab Games)"; return 0; fi
  n=0
  for p in $ARGS; do
    n=$((n+1)); [ "$n" -gt 12 ] && break
    appops_allow "$p"
  done
}

DEXOPT_MAX=2
DEXOPT_RUN=""
dexopt_start(){
  pkg="$1"; filt="${2:-speed}"
  [ -z "$pkg" ] && return 0
  case " $DEXOPT_RUN " in
    *" $pkg "*) skp "kompilasi AOT $pkg sudah dijadwalkan di jalan ini"; return 0 ;;
  esac
  DEXOPT_RUN="$DEXOPT_RUN $pkg"
  sxb_remember_extra compiled "$pkg"
  case "$filt" in
    everything)
      ( cmd package compile -f -m everything "$pkg" >/dev/null 2>&1; echo "done $pkg everything rc=$?" >>"$DEXLOG" 2>/dev/null ) >/dev/null 2>&1 &
      ok "kompilasi AOT everything dimulai di latar: $pkg (semua metode, bukan cuma yang panas)"
      ;;
    *)
      ( cmd package compile -f -m speed "$pkg" >/dev/null 2>&1; echo "done $pkg speed rc=$?" >>"$DEXLOG" 2>/dev/null ) >/dev/null 2>&1 &
      ok "kompilasi AOT speed dimulai di latar: $pkg"
      ;;
  esac
}
dexopt_reset(){
  pkg="$1"
  ( cmd package compile --reset "$pkg" >/dev/null 2>&1; echo "reset $pkg rc=$?" >>"$DEXLOG" 2>/dev/null ) >/dev/null 2>&1 &
  ok "kompilasi AOT $pkg dikembalikan ke default device (latar)"
}
dexopt_games(){
  if [ -z "$ARGS" ]; then skp "kompilasi AOT: belum ada game di daftar aplikasi"; return 0; fi
  n=0
  for p in $ARGS; do
    n=$((n+1)); [ "$n" -gt "$DEXOPT_MAX" ] && break
    dexopt_start "$p" everything
  done
  echo "  catatan: kompilasi berjalan di LATAR dalam HP (hemat jank saat game dibuka,"
  echo "           tapi pakai CPU/ruang sebentar) - jalankan saat tidak main, hasil"
  echo "           dipakai Android saat game dibuka. Reset mengembalikannya."
}
dexopt_report(){
  [ -s "$DEXLOG" ] || return 0
  n=$(grep -c '^\(done\|reset\) ' "$DEXLOG" 2>/dev/null)
  echo "  hasil kompilasi (log $DEXLOG): ${n:-0} baris selesai"
  tail -n 2 "$DEXLOG" 2>/dev/null | sed 's/^/    /'
}

trim_if_low(){
  f=$(free_data_mb)
  if [ "$f" -gt 0 ] && [ "$f" -lt 2048 ]; then
    sync >/dev/null 2>&1
    if pm trim-caches 128G >/dev/null 2>&1; then ok "pm trim-caches 128G (ruang /data ${f} MB -> $(free_data_mb) MB)"; else skp "pm trim-caches (butuh izin)"; fi
  else
    skp "pm trim-caches dilewati (ruang /data ${f:-?} MB)"
  fi
}

perf_summary(){
  pmmax=$(disp_max_mode); pact=$(disp_active)
  mpref=$(cmd display get-match-content-frame-rate-pref 2>/dev/null | tr -d '\r' | sed -n 's/^Match content frame rate type: //p')
  echo "  --- kondisi NYATA sesudah tweak ---"
  echo "    RAM bebas : $(mem_avail_mb) MB / $(mem_total_mb) MB"
  echo "    refresh   : min=$(settings get system min_refresh_rate 2>/dev/null | tr -d '\r') peak=$(settings get system peak_refresh_rate 2>/dev/null | tr -d '\r') (panel maks $(maxfps) Hz)"
  echo "    panel     : mode maks ${pmmax:-?} | aktif (mode fps) ${pact:-?}"
  echo "    matchness : ${mpref:-?} (0 = refresh tidak diturunkan mengikuti isi)"
  echo "    thermal   : $(th_status)   low_power: $(settings get global low_power 2>/dev/null | tr -d '\r')"
  echo "    animasi   : $(settings get global window_animation_scale 2>/dev/null | tr -d '\r')x"
  echo "    doze      : $(dumpsys deviceidle 2>/dev/null | grep -m1 -i 'mState=' | tr -d '\r' | sed 's/^ *//')"
  echo "    phantom   : $(device_config get activity_manager max_phantom_processes 2>/dev/null | tr -d '\r')"
  echo "    adaptif   : $(settings get global adaptive_battery_management_enabled 2>/dev/null | tr -d '\r')"
  echo "    captive   : $(settings get global captive_portal_mode 2>/dev/null | tr -d '\r')   scan-throttle: $(settings get global wifi_scan_throttle_enabled 2>/dev/null | tr -d '\r')"
  echo "    hemat     : low_power=$(settings get global low_power 2>/dev/null | tr -d '\r') trigger=$(settings get global low_power_trigger_level 2>/dev/null | tr -d '\r') freezer=$(settings get global enforce_native_freezer_enabled 2>/dev/null | tr -d '\r')"
  echo "    cerah     : screen_brightness_mode=$(settings get system screen_brightness_mode 2>/dev/null | tr -d '\r') (0=manual/1=auto) adaptive_secure=$(settings get secure adaptive_brightness_enabled 2>/dev/null | tr -d '\r')"
  echo "    sentuh    : win=$(settings get global window_animation_scale 2>/dev/null | tr -d '\r') trans=$(settings get global transition_animation_scale 2>/dev/null | tr -d '\r') longpress=$(settings get secure long_press_timeout 2>/dev/null | tr -d '\r') haptik=$(settings get system haptic_feedback_enabled 2>/dev/null | tr -d '\r')"
  cpu_ceiling_probe
}

setns(){
  sxb_remember "$1" "$2"
  settings put "$1" "$2" "$3" >/dev/null 2>&1
  cur=$(settings get "$1" "$2" 2>/dev/null)
  if [ "$cur" = "$3" ]; then ok "$1 $2=$3"; else skp "$1 $2 tidak didukung/ditolak ROM (terbaca '$cur')"; fi
}
setns_raw(){
  settings put "$1" "$2" "$3" >/dev/null 2>&1
  cur=$(settings get "$1" "$2" 2>/dev/null)
  if [ "$cur" = "$3" ]; then ok "$1 $2=$3"; else skp "$1 $2 tidak didukung/ditolak ROM (terbaca '$cur')"; fi
}
setns_if_raw(){
  cur=$(settings get "$1" "$2" 2>/dev/null)
  if [ -z "$cur" ] || [ "$cur" = "null" ]; then skp "$1 $2 (key tidak ada di device ini)"; return; fi
  setns_raw "$1" "$2" "$3"
}
setns_if(){
  cur=$(settings get "$1" "$2" 2>/dev/null)
  if [ -z "$cur" ] || [ "$cur" = "null" ]; then skp "$1 $2 (tidak ada di device ini)"; return; fi
  setns "$1" "$2" "$3"
}
setns_try(){
  sxb_remember "$1" "$2"
  settings put "$1" "$2" "$3" >/dev/null 2>&1
  cur=$(settings get "$1" "$2" 2>/dev/null)
  if [ "$cur" = "$3" ]; then ok "$1 $2=$3"; else skp "$1 $2 tidak didukung device ini"; fi
}
try_keys(){
  ns="$1"; shift
  for k in "$@"; do setns_if "$ns" "$k" 1; done
}
delns(){
  sxb_remember "$1" "$2"
  if settings delete "$1" "$2" >/dev/null 2>&1; then ok "$1 $2 -> default (dihapus)"; else skp "$1 $2"; fi
}

anim(){
  setns global window_animation_scale "$1"
  setns global transition_animation_scale "$1"
  setns global animator_duration_scale "$1"
}
fixed_perf(){
  if cmd power set-fixed-performance-mode-enabled "$1" >/dev/null 2>&1; then
    ok "fixed-performance-mode=$1 (batas CPU/GPU atas-bawah; BUKAN pemutus throttle thermal)"
  else
    skp "fixed-performance-mode tidak didukung ROM ini"
  fi
}
adaptive_saver(){
  if cmd power set-adaptive-power-saver-enabled "$1" >/dev/null 2>&1; then
    ok "adaptive-power-saver=$1"
  else
    skp "adaptive-power-saver (tak didukung ROM ini)"
  fi
}
net_games(){
  setns global captive_portal_mode 0
  setns global network_recommendations_enabled 0
  setns global wifi_suspend_optimizations_enabled 0
  setns_try global adaptive_connectivity_enabled 1
}
batt_deep(){
  adaptive_saver true
  setns global mobile_data_always_on 0
  setns global wifi_sleep_policy 0
  setns global wifi_suspend_optimizations_enabled 1
  setns global wifi_scan_throttle_enabled 1
  setns_try global enforce_native_freezer_enabled 1
  setns_try global cached_apps_freezer enabled
  setns_try global low_power_trigger_level 25
  setns_try global data_activity_timeout_mobile 10
  setns_try global data_activity_timeout_wifi 10
  setns_try system screen_off_timeout 30000
  setns_try system screensaver_enabled 0
  setns_try global nfc_on 0
  cached_max_batt
  setns_try system haptic_feedback_enabled 0
}
cached_max_batt(){
  prev=$(device_config get activity_manager max_cached_processes 2>/dev/null | tr -d '\r')
  sxb_remember_extra dcfg activity_manager/max_cached_processes "$prev"
  if device_config put activity_manager max_cached_processes 16 >/dev/null 2>&1; then
    now=$(device_config get activity_manager max_cached_processes 2>/dev/null | tr -d '\r')
    if [ "$now" = "16" ]; then ok "dcfg max_cached_processes=16 (bangun aplikasi cache dikurangi)"; else skp "dcfg max_cached_processes=16 tidak diterapkan ROM (terbaca '$now')"; fi
  else
    skp "dcfg max_cached_processes (tak didukung ROM ini)"
  fi
}
touch_zero(){
  setns global window_animation_scale 0
  setns global transition_animation_scale 0
  setns_try secure long_press_timeout 250
  setns_try system haptic_feedback_enabled 0
}
perf_boost(){
  setns_try system scheduler_preference performance
  setns_try global pep_perf_mode 4
  setns_try global power_mode 1
  echo "  thermal throttle TIDAK dimatikan (rem panas device tetap aktif = FPS stabil)"
}
thermal_reset(){
  if cmd thermalservice reset >/dev/null 2>&1; then ok "thermal override direset (sinyal panas asli kembali)"; else skp "thermalservice reset"; fi
}
doze(){
  if dumpsys deviceidle "$1" >/dev/null 2>&1; then ok "deviceidle $1"; else skp "deviceidle $1"; fi
}
stayon(){
  if svc power stayon "$1" >/dev/null 2>&1; then ok "stayon=$1"; else skp "stayon=$1 tidak didukung ROM"; fi
}
maxfps(){
  dumpsys display 2>/dev/null | tr ' ' '\n' | sed -n 's/^fps=\([0-9.]*\)/\1/p' | sort -n | tail -1 | cut -d. -f1
}
refresh_max(){
  f=$(maxfps); [ -z "$f" ] && f=120
  setns system peak_refresh_rate "$f"
  setns system min_refresh_rate "$f"
  echo "  (fps tertinggi terdeteksi: $f)"
  setns_if secure user_refresh_rate "$f"
}
refresh_low(){
  setns_try system peak_refresh_rate 60
  setns_try system min_refresh_rate 60
  setns_if secure user_refresh_rate 60
}
refresh_auto(){
  delns system peak_refresh_rate
  delns system min_refresh_rate
  delns secure user_refresh_rate
}
panel_stable(){
  setns system screen_brightness_mode 0
  setns_if secure adaptive_brightness_enabled 0
}
disp_modes(){
  mm=$(dumpsys display 2>/dev/null | sed -n '/mSupportedModesByDisplay/,/mAppSupportedModesByDisplay/p' \
        | grep -m1 '^ *0 -> ' | grep -o 'width=[0-9]*, height=[0-9]*, fps=[0-9.]*')
  if [ -z "$mm" ]; then
    mm=$(dumpsys display 2>/dev/null | grep -o 'width=[0-9]*, height=[0-9]*, fps=[0-9.]*' | sort -u)
  fi
  [ -z "$mm" ] && return 0
  echo "$mm" | sed 's/width=//; s/, height=/ /; s/, fps=/ /'
}
disp_max_mode(){
  disp_modes | awk 'NF >= 3 && $3 + 0 > 0 {k = ($3 + 0) * 1000000000 + ($1 + 0) * ($2 + 0);
    if (k > best) {best = k; w = $1; h = $2; f = $3}} END {if (w != "") print w, h, f}'
}
disp_active(){
  dumpsys display 2>/dev/null | grep -m1 'displayId 0,' \
    | sed -n 's/.* mode \([0-9][0-9]*\), renderFrameRate \([0-9.][0-9.]*\).*/\1 \2/p'
}
display_mode_max(){
  m=$(disp_max_mode)
  if [ -z "$m" ]; then
    skp "mode panel maksimum: device tidak melaporkan daftar mode (dumpsys display kosong)"
    return 0
  fi
  set -- $m; w="$1"; h="$2"; f="$3"
  before=$(disp_active)
  sxb_remember_extra dispmode 1
  if ! cmd display set-user-preferred-display-mode "$w" "$h" "$f" 0 >/dev/null 2>&1; then
    skp "display set-user-preferred-display-mode $w $h $f (ditolak ROM ini)"
    return 0
  fi
  now=$(cmd display get-user-preferred-display-mode 0 2>/dev/null | tr -d '\r' | sed -n 's/^User preferred display mode: //p')
  same=$(awk -v a="$now" -v e="$w $h $f" 'BEGIN{n = split(a, x, " "); split(e, y, " ");
    if (n < 3) {print 0; exit}
    dd = x[3] - y[3]; if (dd < 0) dd = -dd;
    print (x[1] == y[1] && x[2] == y[2] && dd < 0.05) ? 1 : 0}')
  sleep 1
  after=$(disp_active)
  if [ "$same" = "1" ]; then
    ok "display mode ${w}x${h} @${f}Hz (baca-balik '$now'; aktif ${before:-?} -> ${after:-?})"
    if [ -n "$before" ] && [ "$before" = "$after" ]; then
      echo "  catatan: mode aktif tidak berubah - device memang sudah di mode itu (atau"
      echo "           ROM menerapkan mode setelah layar mati/nyala)."
    fi
  else
    skp "display mode ${w}x${h} @${f}Hz tidak diterapkan ROM (baca-balik '${now:-?}')"
  fi
}
match_content_max(){
  prev=$(cmd display get-match-content-frame-rate-pref 2>/dev/null | tr -d '\r' | sed -n 's/^Match content frame rate type: //p')
  case "$prev" in ''|*[!0-9]*) prev_mark="" ;; *) prev_mark="$prev" ;; esac
  sxb_remember_extra matchpref "$prev_mark"
  if ! cmd display set-match-content-frame-rate-pref 0 >/dev/null 2>&1; then
    skp "match content frame rate (ditolak ROM ini)"
    return 0
  fi
  now=$(cmd display get-match-content-frame-rate-pref 2>/dev/null | tr -d '\r' | sed -n 's/^Match content frame rate type: //p')
  if [ "$now" = "0" ]; then
    ok "match content frame rate=0 NEVER (refresh tidak diturunkan; asli: ${prev_mark:-?})"
  else
    skp "match content frame rate (baca-balik '${now:-?}')"
  fi
}
match_content_reset(){
  if cmd display set-match-content-frame-rate-pref 1 >/dev/null 2>&1; then
    ok "match content frame rate -> 1 (default AOSP: seamless-only)"
  else
    skp "match content frame rate reset (tak didukung ROM ini)"
  fi
}
perf_display(){
  setns_try global disable_window_blurs 1
}
perf_display_reset(){
  setns_raw global disable_window_blurs 0
  if cmd display clear-user-preferred-display-mode 0 >/dev/null 2>&1; then ok "display mode -> clear"; else skp "display clear-user-preferred-display-mode"; fi
}

cpu_ceiling_probe(){
  cpudir="/sys/devices/system/cpu/cpu0/cpufreq"
  gov=$(cat "$cpudir/scaling_governor" 2>/dev/null | tr -d '\r')
  hw=$(cat "$cpudir/cpuinfo_max_freq" 2>/dev/null | tr -d '\r')
  cap=$(cat "$cpudir/scaling_max_freq" 2>/dev/null | tr -d '\r')
  echo "    cpu       : governor=${gov:-?} plafon-kernel=${cap:-?}kHz hw-max=${hw:-?}kHz (baca-saja; menulis frekuensi butuh root)"
}

game_mode_apply(){
  if [ -z "$ARGS" ]; then
    skp "GameMode per-game: belum ada game di daftar aplikasi (tambah di tab Games)"
    return 0
  fi
  n=0
  for p in $ARGS; do
    n=$((n+1)); [ "$n" -gt 12 ] && break
    if cmd game set --mode performance "$p" >/dev/null 2>&1; then
      ok "GameMode performance: $p"
    else
      skp "GameMode: $p (butuh Android 12+ / paket game)"
    fi
    if dumpsys deviceidle whitelist "+$p" >/dev/null 2>&1; then
      ok "doze whitelist: $p (tidak dibunuh saat idle)"
    else
      skp "doze whitelist: $p"
    fi
  done
}
game_whitelist_clear(){
  [ -z "$ARGS" ] && return 0
  n=0
  for p in $ARGS; do
    n=$((n+1)); [ "$n" -gt 12 ] && break
    if dumpsys deviceidle whitelist "-$p" >/dev/null 2>&1; then ok "whitelist dilepas: $p"; else skp "whitelist: $p"; fi
  done
}
game_mode_reset(){
  [ -z "$ARGS" ] && return 0
  n=0
  for p in $ARGS; do
    n=$((n+1)); [ "$n" -gt 12 ] && break
    if cmd game reset "$p" >/dev/null 2>&1; then ok "GameMode override direset: $p"; else skp "GameMode reset: $p (butuh Android 12+)"; fi
  done
}

GFX_GL_KEYS="game_driver_angle_gl_opt_in_apps angle_gl_driver_selection_pkgs"
GFX_VK_KEYS="game_driver_angle_vulkan_opt_in_apps angle_gl_driver_selection_values"
gfx_key(){
  for k in $1; do
    settings list global 2>/dev/null | grep -q "^$k=" && { echo "$k"; return 0; }
  done
  echo "$1" | awk '{print $1}'
}
gfx_get(){ settings get global "$1" 2>/dev/null | tr -d '\r'; }
gfx_write(){
  cur=$(gfx_get "$1"); [ "$cur" = "null" ] && cur=""
  out=""
  oldifs=$IFS; IFS=,
  for it in $cur; do
    keep=1
    for p in $PKGS; do [ "$it" = "$p" ] && keep=0; done
    [ "$keep" = "1" ] && [ -n "$it" ] && out="${out}${out:+,}$it"
  done
  IFS=$oldifs
  if [ "$2" = "add" ]; then
    for p in $PKGS; do out="${out}${out:+,}$p"; done
  fi
  sxb_remember global "$1"
  settings put global "$1" "$out" >/dev/null 2>&1
  now=$(gfx_get "$1"); [ "$now" = "null" ] && now=""
  if [ "$now" = "$out" ]; then ok "global $1 = '${out:-<kosong>}'"; else skp "global $1 tidak diterapkan ROM (tetap '$now')"; fi
}
gfx_state(){
  gl=$(gfx_get "$(gfx_key "$GFX_GL_KEYS")"); [ "$gl" = "null" ] && gl=""
  vk=$(gfx_get "$(gfx_key "$GFX_VK_KEYS")"); [ "$vk" = "null" ] && vk=""
  echo "  daftar ANGLE-GL     : ${gl:-<kosong>}"
  echo "  daftar ANGLE-Vulkan : ${vk:-<kosong>}"
  if [ -n "$PKGS" ]; then
    for p in $PKGS; do
      case ",$gl," in *",$p,"*) s="ANGLE (OpenGL ES)";; esac
      case ",$vk," in *",$p,"*) s="ANGLE (Vulkan)";; esac
      [ -z "$s" ] && s="driver bawaan ROM"
      echo "    $p -> $s"
      s=""
    done
  fi
}
mode_gfx(){
  set -- $ARGS
  B="$1"; shift 2>/dev/null; PKGS="$*"
  KGL=$(gfx_key "$GFX_GL_KEYS")
  KVK=$(gfx_key "$GFX_VK_KEYS")
  echo "  key yang dipakai: GL=$KGL VK=$KVK"
  case "$B" in
    angle|gl|skiagl)
      if [ -z "$PKGS" ]; then skp "belum ada game di daftar aplikasi (tambah di tab Games)"; else
        gfx_write "$KGL" add
        gfx_write "$KVK" del
      fi
      echo "SXB_GFX=angle"
      ;;
    vulkan|vk)
      if [ -z "$PKGS" ]; then skp "belum ada game di daftar aplikasi (tambah di tab Games)"; else
        gfx_write "$KVK" add
        gfx_write "$KGL" del
      fi
      echo "SXB_GFX=vulkan"
      ;;
    opengl|default|auto)
      if [ -z "$PKGS" ]; then skp "belum ada game di daftar aplikasi (tambah di tab Games)"; else
        gfx_write "$KGL" del
        gfx_write "$KVK" del
      fi
      echo "SXB_GFX=opengl"
      ;;
    info|"")
      echo "SXB_GFX=info"
      ;;
    *)
      echo "  backend tidak dikenal: '$B' (pakai: angle | vulkan | opengl | info)"
      exit 1
      ;;
  esac
  gfx_state
  echo "SXB_GFX_PKGS=$(echo $PKGS | wc -w)"
  echo "  CATATAN: pilihan driver dibaca Android saat game DILUNCURKAN, jadi"
  echo "           tutup game lalu buka lagi (kalau perlu keluar paksa) supaya"
  echo "           backend yang dipilih benar-benar dipakai."
  echo "           ANGLE hanya berpengaruh pada game yang memakai OpenGL ES;"
  echo "           kalau game-nya sudah Vulkan native, pilihan Vulkan/ANGLE-Vulkan yang dipakai."
}

preset_perf(){
  echo "  [P1] lepas pembatas daya (baterai saver OFF, tanpa kunci clock fixed-performance)"
  setns global low_power 0
  setns_if global low_power_mode 0
  echo "  [P2] buang beban tampilan & logging"
  anim 0
  setns_try global accessibility_reduce_transparency 1
  setns_try system send_security_reports 0
  setns_try secure send_action_app_error 0
  setns_try global activity_starts_logging_enabled 0
  setns_try global sem_enhanced_cpu_responsiveness 1
  setns_try global enhanced_processing 1
  setns_try secure wifi_scan_always_enabled 0
  setns_if global wifi_scan_always_enabled 0
  echo "  [P3] refresh maksimum (setelan SYSTEM yang dibaca DisplayModeDirector)"
  refresh_max
  echo "  [P3b] policy scheduler (rem thermal device TIDAK dimatikan)"
  perf_boost
  echo "  [P4] RAM: buang proses cache"
  kill_bg
  echo "  [P5] freezer proses cache + game di bucket active"
  setns_try global cached_apps_freezer enabled
  standby_games
  echo "  [P6] kompilasi AOT game penuh (filter everything, anti-jank)"
  dexopt_games
  dexopt_report
  echo "  [P7] kebersihan ruang (hanya kalau /data sempit)"
  trim_if_low
  echo "  [P9] background game dibuka + adaptive saver mati"
  appops_games
  adaptive_saver false
  echo "  [P10] jaringan game (konek kilat + tanpa throttle scan)"
  net_games
  echo "  [P11] sentuh tanpa jeda (animasi instan + long-press cepat + haptik mati)"
  touch_zero
  echo "  [P12] display (blur mati)"
  perf_display
  echo "  [P13] tweak tambahan dari riset (best-effort, skip kalau tidak ada)"
  setns_try global network_scoring_ui_enabled 0
  setns_try global tether_offload_disabled 0
  setns_try global enable_cellular_on_boot 1
  setns_try global wifi_scan_interval 30000
  setns_try global app_restriction_enabled true
  setns_try global dynamic_power_savings_disable_threshold 20
  setns_try secure screensaver_activate_on_sleep 0
  setns_try secure screensaver_activate_on_dock 0
  setns_try secure multi_press_timeout 250
  setns_try system sound_effects_enabled 0
  setns_try global hotword_detection_enabled 0
  setns_try system motion_engine 0
  setns_try system air_motion_engine 0
  setns_try system air_motion_wake_up 0
  setns_try global online_manual_url 0
  setns_try system remote_control 0
  setns_try global bixby_pregranted_permissions 0
  setns_try system rakuten_denwa 0
  setns_try system multicore_packet_scheduler 1
  setns_try global burn_in_protection 1
  setns_try secure tap_duration_threshold 0.0
  setns_try secure touch_blocking_period 0.0
  setns_try system nearby_scanning_permission_allowed 0
  setns_try global mcf_continuity 0
  setns_try secure adaptive_sleep 0
  setns_try global wifi_poor_connection_warning 0
  setns_try secure gamesdk_version 0
  setns_try secure game_home_enable 0
  setns_try secure game_bixby_block 1
  setns_try global galaxy_system_update_block 1
  echo "  [P14] panel maksimum (mode display tertinggi panel + match content frame rate)"
  display_mode_max
  match_content_max
  echo "  [P15] panel stabil (auto-brightness off saat main; riset 2026-10-27)"
  panel_stable
  perf_summary
}
preset_gaming(){
  preset_perf
  stayon true
  game_mode_apply
}
preset_batt(){
  fixed_perf false
  setns global low_power 1
  setns_if global low_power_mode 1
  setns_try global automatic_power_save_mode 1
  setns_try global dynamic_power_savings_enabled 1
  anim 0.0
  setns global wifi_scan_always_enabled 0
  setns_try global ble_scan_always_enabled 0
  setns_try global wifi_power_save 1
  setns_try global app_standby_enabled 1
  setns_try global adaptive_battery_management_enabled 1
  setns_try system nearby_scanning_enabled 0
  setns_try system intelligent_sleep_mode 1
  setns_try secure adaptive_sleep 1
  setns_try system lift_to_wake 0
  setns_try secure doze_quick_pickup_gesture 0
  setns_try system master_motion 0
  setns_try global ambient_enabled 0
  setns_try secure double_tap_to_wake 0
  setns_try secure wake_gesture_enabled 0
  refresh_low
  stayon false
  doze enable
  thermal_reset
  echo "  [B8] penghemat dalam (radio tidur + freezer + saver agresif)"
  batt_deep
  perf_summary
}
preset_balanced(){
  fixed_perf false
  adaptive_saver true
  setns global low_power 0
  setns_if global low_power_mode 0
  setns_try global app_standby_enabled 1
  setns_try global adaptive_battery_management_enabled 1
  setns_try system intelligent_sleep_mode 1
  anim 1.0
  setns global wifi_scan_always_enabled 1
  doze enable
  stayon false
  refresh_auto
  delns global disable_window_blurs
  delns global accessibility_reduce_transparency
  delns global sem_enhanced_cpu_responsiveness
  delns global enhanced_processing
  thermal_reset
}

mode_cpu(){
  echo "  cara: lepas semua pembatas yang bisa dilepas TANPA root -"
  echo "        baterai saver OFF + refresh maksimum (tanpa kunci clock"
  echo "        fixed-performance yang justru menahan FPS puncak)."
  setns global low_power 0
  setns_if global low_power_mode 0
  setns_try global automatic_power_save_mode 0
  setns_try global dynamic_power_savings_enabled 0
  setns_try system intelligent_sleep_mode 0
  setns_try global sem_enhanced_cpu_responsiveness 1
  setns_try global enhanced_processing 1
  setns global wifi_scan_always_enabled 0
  setns_try global disable_window_blurs 1
  setns_try global accessibility_reduce_transparency 1
  refresh_max
  panel_stable
  perf_boost
  adaptive_saver false
  echo "  CATATAN JUJUR: batas frekuensi di kernel (/sys cpufreq) TIDAK bisa diubah"
  echo "  tanpa root, jadi app tidak mengklaim 'unlimited' di level kernel."
  echo "  Yang benar-benar dilepas: penghemat daya/standby + policy scheduler."
  echo "  Rem thermal TIDAK dimatikan (HP panas -> sistem turunkan clock = FPS stabil)."
  cpu_ceiling_probe
}

mode_ai(){
  echo "  [1/3] dump kondisi device"
  mem=$(cat /proc/meminfo 2>/dev/null)
  memtotal=$(echo "$mem" | awk '/^MemTotal:/{print $2}')
  memavail=$(echo "$mem" | awk '/^MemAvailable:/{print $2}')
  [ -z "$memavail" ] && memavail=$(echo "$mem" | awk '/^MemFree:/{print $2}')
  load=$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null)
  bat=$(dumpsys battery 2>/dev/null | awk -F': *' '/level:/{print $2; exit}')
  th=$(dumpsys thermalservice 2>/dev/null | awk -F': *' '/Thermal Status/{print $2; exit}' | tr -dc '0-9')
  f=$(maxfps)
  procs=$(dumpsys activity processes 2>/dev/null | grep -c 'ProcessRecord')
  storage=$(df /data 2>/dev/null | awk 'NR>1{print $4; exit}')
  echo "    RAM    : ${memavail:-?} kB tersedia dari ${memtotal:-?} kB"
  echo "    load   : ${load:-?}"
  echo "    baterai: ${bat:-?}%   thermal: ${th:-?}   fps maks: ${f:-?}   proses: ${procs:-?}"
  [ -n "$storage" ] && echo "    ruang /data: $((storage/1024)) MB bebas"
  echo "    proses paling berat (dumpsys cpuinfo):"
  dumpsys cpuinfo 2>/dev/null | sed -n '2,4p' | sed 's/^/      /'
  echo "  [2/3] keputusan (rule-based, ditampilkan supaya bisa diperiksa)"
  av_mb=0
  case "${memavail:-}" in ''|*[!0-9]*) av_mb=0 ;; *) av_mb=$((memavail/1024)) ;; esac
  free_mb=0
  case "${storage:-}" in ''|*[!0-9]*) free_mb=0 ;; *) free_mb=$((storage/1024)) ;; esac
  echo "    RAM tersedia: ${av_mb} MB   ruang bebas: ${free_mb} MB"
  do_trim=0; pilih="perf"
  if [ "$av_mb" -gt 0 ] && [ "$av_mb" -lt 800 ]; then
    do_trim=1; echo "    RAM < 800 MB -> bersihkan cache dulu (pm trim-caches)"
  fi
  if [ "$free_mb" -gt 0 ] && [ "$free_mb" -lt 2048 ]; then
    do_trim=1; echo "    ruang /data < 2 GB -> bersihkan cache dulu"
  fi
  case "${bat:-}" in ''|*[!0-9]*) ;; *) if [ "$bat" -le 25 ]; then pilih="batt"; echo "    baterai <= 25% -> preset HEMAT (bukan performance)"; fi ;; esac
  case "${th:-}" in ''|*[!0-9]*) ;; *) if [ "$th" -ge 3 ]; then pilih="bal"; echo "    thermal $th (panas) -> preset SEIMBANG, hindari beban maksimum"; elif [ "$th" -ge 2 ]; then echo "    peringatan: thermal $th (device mulai hangat)"; fi ;; esac
  if [ "$pilih" = "perf" ]; then echo "    kesimpulan: preset PERFORMANCE"; elif [ "$pilih" = "batt" ]; then echo "    kesimpulan: preset HEMAT"; else echo "    kesimpulan: preset SEIMBANG"; fi
  echo "  [3/3] terapkan"
  if [ "$do_trim" = 1 ]; then
    if sync 2>/dev/null; then ok "sync (flush tulis disk)"; else skp "sync"; fi
    if pm trim-caches 128G >/dev/null 2>&1; then ok "pm trim-caches 128G (buang cache aplikasi)"; else skp "trim-caches (butuh izin)"; fi
  fi
  if [ "$pilih" = "perf" ]; then preset_perf; preset_gaming >/dev/null 2>&1; elif [ "$pilih" = "batt" ]; then preset_batt; else preset_balanced; fi
}

discover(){ echo "android $(getprop ro.build.version.release) (sdk $(getprop ro.build.version.sdk))"; }
caps(){
  echo "  kemampuan terdeteksi:"
  echo "    sdk: $(getprop ro.build.version.sdk)"
  if cmd power set-fixed-performance-mode-enabled >/dev/null 2>&1; then
    echo "    fixed-performance-mode: didukung"
  else
    echo "    fixed-performance-mode: tidak didukung ROM ini"
  fi
  if cmd game set --mode 0 com.android.shell >/dev/null 2>&1; then
    echo "    gamemode (cmd game): ada"
  else
    echo "    gamemode (cmd game): tidak ada / butuh Android 12+"
  fi
  gk=$(settings list global 2>/dev/null | grep -c 'game_driver_\|angle_gl_driver_selection')
  if [ "${gk:-0}" -gt 0 ]; then
    echo "    driver grafis (ANGLE): $gk key tersedia di device"
  else
    echo "    driver grafis (ANGLE): key belum ada (device mungkin belum pernah memakai ANGLE)"
  fi
  pmaxmode=$(disp_max_mode)
  mpref=$(cmd display get-match-content-frame-rate-pref 2>/dev/null | tr -d '\r' | sed -n 's/^Match content frame rate type: //p')
  if [ -n "$pmaxmode" ]; then
    echo "    panel: mode tertinggi $pmaxmode (dibaca dari dumpsys display)"
  else
    echo "    panel: daftar mode tidak dilaporkan device"
  fi
  echo "    match-content frame rate: ${mpref:-tidak didukung ROM ini} (0=NEVER)"
  [ -n "$ARGS" ] && echo "    paket game dari app: $(echo $ARGS | wc -w)"
}

reset_defaults_fallback(){
  echo "  (setiap key di bawah dikembalikan; yang tidak ada di device = skip)"
  fixed_perf false
  setns_raw global window_animation_scale 1.0
  setns_raw global transition_animation_scale 1.0
  setns_raw global animator_duration_scale 1.0
  setns_raw global wifi_scan_always_enabled 1
  setns_raw global low_power 0
  setns_if_raw global low_power_mode 0
  setns_if_raw global app_standby_enabled 1
  setns_if_raw global adaptive_battery_management_enabled 1
  setns_if_raw system intelligent_sleep_mode 1
  for k in accessibility_reduce_transparency \
      sem_enhanced_cpu_responsiveness enhanced_processing cached_apps_freezer \
      automatic_power_save_mode dynamic_power_savings_enabled ble_scan_always_enabled \
      wifi_power_save ambient_enabled activity_starts_logging_enabled \
      mobile_data_always_on wifi_sleep_policy wifi_suspend_optimizations_enabled \
      wifi_scan_throttle_enabled enforce_native_freezer_enabled low_power_trigger_level \
      data_activity_timeout_mobile data_activity_timeout_wifi nfc_on \
      captive_portal_mode network_recommendations_enabled; do
    delns global "$k"
  done
  for k in send_action_app_error adaptive_sleep doze_quick_pickup_gesture \
      double_tap_to_wake wake_gesture_enabled wifi_scan_always_enabled \
      long_press_timeout; do
    delns secure "$k"
  done
  for k in intelligent_sleep_mode nearby_scanning_enabled lift_to_wake master_motion \
      send_security_reports screen_off_timeout screensaver_enabled \
      haptic_feedback_enabled rakuten_denwa; do
    delns system "$k"
  done
  setns_raw system screen_brightness_mode 1
  delns secure adaptive_brightness_enabled
  if device_config delete activity_manager max_cached_processes >/dev/null 2>&1; then
    ok "dcfg max_cached_processes -> default (dihapus)"
  else
    skp "dcfg max_cached_processes (sudah default/tak didukung)"
  fi
  if device_config delete activity_manager max_phantom_processes >/dev/null 2>&1; then
    ok "dcfg max_phantom_processes -> default (dihapus)"
  else
    skp "dcfg max_phantom_processes (sudah default/tak didukung)"
  fi
  for k in game_driver_angle_gl_opt_in_apps game_driver_angle_vulkan_opt_in_apps \
      angle_gl_driver_selection_pkgs angle_gl_driver_selection_values; do
    delns global "$k"
  done
  perf_display_reset
  match_content_reset
}

echo "=== SxBooster Plugin ==="
echo "skrip   : core $SXB_CORE_VER"
echo "brand   : $BRAND_ID"
echo "device  : $(getprop ro.product.brand) $(getprop ro.product.model)"
echo "android : $(discover)"
echo "mode    : $MODE"
caps
echo

case "$MODE" in
  performance)
    echo "[Performance]"
    preset_perf
    ;;
  gaming)
    echo "[Gaming]"
    preset_gaming
    ;;
  battery)
    echo "[Battery Saver]"
    preset_batt
    ;;
  cpu)
    echo "[CPU Tanpa Batas]"
    mode_cpu
    ;;
  ai)
    echo "[AI Optimize]"
    mode_ai
    ;;
  gfx)
    echo "[Change Graphic]"
    mode_gfx
    ;;
  balanced)
    echo "[Balanced]"
    preset_balanced
    ;;
  reset)
    echo "[Reset / Stock]"
    echo "  skrip core $SXB_CORE_VER (salinan yang baru diambil dari internet oleh app)"
    if [ -s "$STATE" ] || [ -s "$EXTRA" ]; then
      SXB_HAD_SNAPSHOT=1
      echo "  snapshot ditemukan -> nilai asli device dipulihkan di tahap 2 (setelah knob brand dibersihkan)"
    else
      SXB_HAD_SNAPSHOT=0
      echo "  belum ada snapshot (belum pernah tweak dari app ini) -> default AOSP di tahap 2"
    fi
    SXB_DEFER_RESET=1
    fixed_perf false
    doze enable
    thermal_reset
    stayon false
    adaptive_saver true
    game_whitelist_clear
    game_mode_reset
    refresh_auto
    for k in thermal_throttling thermal_limit thermal_limit_cpu thermal_limit_gpu thermal_limit_refresh_rate smart_thermal thermal_optimization_level game_thermal_mode cpu_power_saving_mode pep_perf_mode power_mode "thermal.gpu_core_clock_throttle.disable" "thermal.gpu_shader_clock_throttle.disable"; do delns global "$k"; done
    delns system scheduler_preference
    for k in network_scoring_ui_enabled tether_offload_disabled enable_cellular_on_boot wifi_scan_interval app_restriction_enabled dynamic_power_savings_disable_threshold screensaver_activate_on_sleep screensaver_activate_on_dock multi_press_timeout sound_effects_enabled hotword_detection_enabled motion_engine air_motion_engine air_motion_wake_up online_manual_url remote_control bixby_pregranted_permissions rakuten_denwa multicore_packet_scheduler burn_in_protection tap_duration_threshold touch_blocking_period nearby_scanning_permission_allowed mcf_continuity ram_expand_size_list zram_enabled wifi_poor_connection_warning gamesdk_version game_home_enable game_bixby_block galaxy_system_update_block mobile_data_always_on adaptive_connectivity_enabled; do delns global "$k"; done
    for k in screensaver_activate_on_sleep screensaver_activate_on_dock multi_press_timeout sound_effects_enabled motion_engine air_motion_engine air_motion_wake_up remote_control tap_duration_threshold touch_blocking_period nearby_scanning_permission_allowed rakuten_denwa; do delns system "$k"; done
    for k in screensaver_activate_on_sleep screensaver_activate_on_dock multi_press_timeout tap_duration_threshold touch_blocking_period gamesdk_version game_home_enable game_bixby_block; do delns secure "$k"; done
    ;;
  resetbrand)
    echo "[Reset knob brand]"
    echo "  hanya knob OEM brand yang dibersihkan (inti reset jalan di mode reset)"
    ;;
  launch)
    echo "[Launch] refresh maksimum (panel)"
    refresh_max
    ;;
  restore)
    echo "[$MODE] hanya knob brand (core dilewati)"
    ;;
  *)
    echo "[Error] mode tidak dikenal: $MODE"
    echo "mode yang tersedia: performance | gaming | battery | cpu | ai | gfx | balanced | reset"
    exit 1
    ;;
esac

if type brand_apply >/dev/null 2>&1; then
  echo
  echo "[Brand: $BRAND_ID]"
  if [ "$MODE" = "resetbrand" ]; then
    brand_apply "reset"
  else
    brand_apply "$MODE"
  fi
else
  echo
  echo "[Brand: $BRAND_ID]"
  skp "tidak ada knob khusus brand (setelan umum sudah diterapkan)"
fi

if [ "$SXB_DEFER_RESET" = "1" ]; then
  echo
  echo "[Reset tahap 2] memulihkan nilai asli device"
  if [ "$SXB_HAD_SNAPSHOT" = "1" ]; then
    if sxb_restore; then
      echo "  nilai ASLI device yang pernah diubah sudah dikembalikan dari snapshot."
    else
      skp "snapshot tak terbaca -> fallback ke default AOSP"
      reset_defaults_fallback
    fi
  else
    reset_defaults_fallback
  fi
  sxb_restore_extra
  rm -f "$SXB_DIR/sxb_brands_used" 2>/dev/null
  sxb_state_clear
  dexopt_report
  perf_summary
fi

case "$MODE" in
  reset|resetbrand) : ;;
  *) sxb_brand_used ;;
esac

echo
echo "ringkasan: ok=$OK skip=$SKIP gagal=$FAIL"
if [ -n "$APPLIED" ]; then
  echo "diterapkan:"
  echo "$APPLIED" | tr '|' '\n' | sed '/^$/d;s/^/  - /'
fi
exit 0
