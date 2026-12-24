#!/bin/bash
# irlp-speaktime installer. Run on the node from this directory:
#
#   sudo ./install.sh                     install or upgrade; repoint the DTMF codes
#   sudo ./install.sh --full-code CODE    also add CODE as the "time + date + ID" code
#   sudo ./install.sh --timer on|off      switch the top-of-the-hour announcement
#   sudo ./install.sh --uninstall         remove irlp-speaktime and its DTMF codes
#   sudo ./install.sh --remove-old        delete the old speaktime/speakdate scripts
#                                         (do this after the new one works on the air)
#
# What it touches:
#   /opt/irlp-speaktime/                  program, config, backups
#   /home/irlp/custom/irlp-speaktime      symlink to the above
#   /home/irlp/custom/custom_decode       backed up first; codes are never printed
#   /etc/systemd/system/irlp-speaktime.{service,timer}   hourly run as repeater
#   apt: installs the "flite" package if it is missing
set -euo pipefail

IRLP="${IRLP_HOME:-/home/irlp}"
DEST="${DEST:-/opt/irlp-speaktime}"
IRLP_USER="${IRLP_USER:-repeater}"
SRC="$(cd "$(dirname "$0")" && pwd)"
DECODE="$IRLP/custom/custom_decode"
LINK="$IRLP/custom/irlp-speaktime"
FULL_CODE=""; REMOVE_OLD=no; TIMER=""; UNINSTALL=no
UNITDIR="${UNITDIR:-/etc/systemd/system}"; SYSTEMCTL="${SYSTEMCTL:-systemctl}"

while [ $# -gt 0 ]; do
  case "$1" in
    --full-code) FULL_CODE="${2:-}"; shift 2 ;;
    --timer) TIMER="${2:-}"; shift 2
             case "$TIMER" in on|off) ;; *) echo "--timer on|off" >&2; exit 2 ;; esac ;;
    --remove-old) REMOVE_OLD=yes; shift ;;
    --uninstall) UNINSTALL=yes; shift ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -f "$DECODE" ] || { echo "$DECODE not found - is this an IRLP node?" >&2; exit 1; }
id "$IRLP_USER" >/dev/null 2>&1 || { echo "no user $IRLP_USER" >&2; exit 1; }

if [ "$UNINSTALL" = yes ]; then
  $SYSTEMCTL disable --now irlp-speaktime.timer >/dev/null 2>&1 || true
  rm -f "$UNITDIR/irlp-speaktime.service" "$UNITDIR/irlp-speaktime.timer"
  $SYSTEMCTL daemon-reload
  if grep -q 'irlp-speaktime/speaktime' "$DECODE"; then
    install -d -m 755 "$DEST/backup"
    BAK="$DEST/backup/custom_decode.$(date +%Y%m%d-%H%M%S)"
    cp -p "$DECODE" "$BAK"; chmod 600 "$BAK"
    TMP="$(mktemp)"; grep -v 'irlp-speaktime/speaktime' "$DECODE" > "$TMP" || true
    bash -n "$TMP" && cat "$TMP" > "$DECODE"; rm -f "$TMP"
    echo "removed the time, date and full codes from custom_decode (backup: $BAK)"
  fi
  [ -L "$LINK" ] && rm -f "$LINK"
  rm -f "$DEST/speaktime" "$DEST/VERSION" "$DEST/speaktime.conf.example" "$DEST/speaktime.conf"
  echo "uninstalled. Left in place: $DEST/backup (custom_decode backups) and the flite package."
  exit 0
fi

if [ "$REMOVE_OLD" = yes ]; then
  if grep -qE 'custom/scripts/(speaktime|speakdate)/' "$DECODE"; then
    echo "custom_decode still points at the old scripts - run ./install.sh first" >&2; exit 1
  fi
  for d in "$IRLP/custom/scripts/speaktime" "$IRLP/custom/scripts/speakdate"; do
    if [ -d "$d" ]; then rm -rf "$d"; echo "removed $d"; fi
  done
  rmdir "$IRLP/custom/scripts" 2>/dev/null && echo "removed empty $IRLP/custom/scripts" || true
  exit 0
fi

if [ -n "$FULL_CODE" ]; then
  [[ "$FULL_CODE" =~ ^[0-9A-DSP]{2,12}$ ]] || {
    echo "--full-code: use digits (and A-D, S for star, P for pound), 2 to 12 long" >&2; exit 2; }
  if grep -qF "= \"$FULL_CODE\" ]" "$DECODE" && ! grep -F "= \"$FULL_CODE\" ]" "$DECODE" | grep -q 'irlp-speaktime/speaktime full'; then
    echo "that code is already used by another line in custom_decode" >&2; exit 1
  fi
fi

# 1. speech engine
if ! command -v flite >/dev/null 2>&1; then
  echo "installing flite from apt..."
  apt-get install -y --no-install-recommends flite
fi

# 2. program
install -d -m 755 "$DEST" "$DEST/backup"
install -m 755 "$SRC/speaktime" "$DEST/speaktime"
install -m 644 "$SRC/VERSION" "$SRC/speaktime.conf.example" "$DEST/"
if [ ! -f "$DEST/speaktime.conf" ]; then
  install -m 644 "$SRC/speaktime.conf.example" "$DEST/speaktime.conf"
  echo "created $DEST/speaktime.conf"
else
  echo "kept existing $DEST/speaktime.conf"
fi
ln -sfn "$DEST" "$LINK"
chown -h "$IRLP_USER:$IRLP_USER" "$LINK"

# 3. custom_decode (edited through a temp copy; written back in place so owner and mode stay)
TMP="$(mktemp)"; trap 'rm -f "$TMP"' EXIT
cp "$DECODE" "$TMP"
sed -i \
  -e "s#[^ ;]*/custom/scripts/speaktime/speaktime#$LINK/speaktime time#" \
  -e "s#[^ ;]*/custom/scripts/speakdate/speakdate#$LINK/speaktime date#" \
  -e 's#[^ ;]*/custom/scripts/speakinuse/speakinuse#${SCRIPT}/speakinuse/speakinuse#' \
  -e 's#[^ ;]*/custom/scripts/star69/star69#${SCRIPT}/star69/star69#' \
  "$TMP"
if [ -n "$FULL_CODE" ] && ! grep -q 'irlp-speaktime/speaktime full' "$TMP"; then
  LINE="if [ \"\${1}\" = \"$FULL_CODE\" ] ; then $LINK/speaktime full ; exit 1 ; fi"
  if grep -q 'irlp-speaktime/speaktime date' "$TMP"; then
    awk -v l="$LINE" '{print} /irlp-speaktime\/speaktime date/ && !d {print l; d=1}' "$TMP" > "$TMP.2"
  else
    awk -v l="$LINE" '/^exit 0/ && !d {print l; print ""; d=1} {print}' "$TMP" > "$TMP.2"
  fi
  mv "$TMP.2" "$TMP"
fi
bash -n "$TMP" || { echo "edited custom_decode fails a syntax check - nothing changed" >&2; exit 1; }
if cmp -s "$TMP" "$DECODE"; then
  echo "custom_decode already up to date"
else
  BAK="$DEST/backup/custom_decode.$(date +%Y%m%d-%H%M%S)"
  cp -p "$DECODE" "$BAK"; chmod 600 "$BAK"
  cat "$TMP" > "$DECODE"
  echo "custom_decode updated (backup: $BAK)"
fi
for w in time date full; do
  grep -q "irlp-speaktime/speaktime $w" "$DECODE" && echo "  DTMF code for '$w': set" || echo "  DTMF code for '$w': NOT set"
done
for s in speakinuse star69; do
  [ -x "$IRLP/scripts/$s/$s" ] || echo "  note: $IRLP/scripts/$s/$s not found"
done

# 4. hourly timer (units are always written; only --timer changes whether it runs)
cat > "$UNITDIR/irlp-speaktime.service" <<UNIT
[Unit]
Description=irlp-speaktime top-of-the-hour announcement

[Service]
Type=oneshot
User=$IRLP_USER
ExecStart=$DEST/speaktime hourly
UNIT
cat > "$UNITDIR/irlp-speaktime.timer" <<UNIT
[Unit]
Description=irlp-speaktime every hour on the hour

[Timer]
OnCalendar=hourly
AccuracySec=1s

[Install]
WantedBy=timers.target
UNIT
$SYSTEMCTL daemon-reload
case "$TIMER" in
  on)  $SYSTEMCTL enable --now irlp-speaktime.timer >/dev/null 2>&1; echo "hourly timer: ON" ;;
  off) $SYSTEMCTL disable --now irlp-speaktime.timer >/dev/null 2>&1; echo "hourly timer: OFF" ;;
  *)   echo "hourly timer: $($SYSTEMCTL is-enabled irlp-speaktime.timer 2>/dev/null || true) (change with --timer on|off)" ;;
esac

echo
echo "installed irlp-speaktime $(cat "$DEST/VERSION"). Try, in this order:"
echo "  sudo -u $IRLP_USER $LINK/speaktime status"
echo "  sudo -u $IRLP_USER $LINK/speaktime full --dry-run"
echo "  sudo -u $IRLP_USER $LINK/speaktime full        (keys the radio)"
