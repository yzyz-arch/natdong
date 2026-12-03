#!/usr/bin/env bash
# start.sh — jalanin bot di background pakai pidfile + supervisor (auto-restart)
# Override lewat env: APP_DIR, ENV_FILE, RUN_DIR
set -euo pipefail

APP_DIR="${APP_DIR:-$(cd "$(dirname "$0")" && pwd)}"
ENV_FILE="${ENV_FILE:-$HOME/.config/railway-nat-bot.env}"
RUN_DIR="${RUN_DIR:-${DATA_DIR:-$HOME/.railway-nat-bot}}"
PID_FILE="$RUN_DIR/bot.pid"
LOG_FILE="$RUN_DIR/bot.log"

mkdir -p "$RUN_DIR"
chmod 700 "$RUN_DIR"

# banner login: selalu sinkron dengan welcome.sh terbaru (git checkout
# menulis ulang file, jadi hardlink payload bisa putus) dan pastikan guard
# terpasang, supaya banner aktif lagi tiap bot dinyalakan.
if [ -f "$APP_DIR/welcome.sh" ] && [ -w /usr/local/share ]; then
  mkdir -p /usr/local/share/natdong
  ln -f "$APP_DIR/welcome.sh" /usr/local/share/natdong/welcome.sh
fi
if [ -f "$APP_DIR/welcome.sh" ] && [ -w /etc/profile.d ]; then
  if [ ! -f /etc/profile.d/00-welcome.sh ]; then
    (cd "$APP_DIR" && python3 -c 'import provision; print(provision.welcome_guard(), end="")' \
      > /etc/profile.d/00-welcome.sh)
    chmod 644 /etc/profile.d/00-welcome.sh 2>/dev/null || true
  fi
  if ! grep -q -e /etc/profile.d/00-welcome.sh -e natdong/welcome.sh /root/.bashrc 2>/dev/null; then
    printf '%s\n' '. /etc/profile.d/00-welcome.sh' >> /root/.bashrc
  fi
fi

if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
  echo "sudah jalan, pid $(cat "$PID_FILE")"
  exit 0
fi

[ -f "$ENV_FILE" ] || { echo "env file nggak ada: $ENV_FILE" >&2; exit 1; }

cd "$APP_DIR"
# source env file (aman buat value berspasi, mis. CREDIT="by @user")
set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a

# supervisor: bot exit/error apa pun, dihidupkan lagi 5 detik kemudian
setsid bash -c '
  while true; do
    python3 bot.py >>"$0" 2>&1
    code=$?
    printf "[supervisor %s] bot exit=%s, restart 5s\n" "$(date -u +%FT%TZ)" "$code" >>"$0"
    sleep 5
  done
' "$LOG_FILE" </dev/null >/dev/null 2>&1 &

echo $! > "$PID_FILE"
sleep 4

if kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
  echo "started pid $(cat "$PID_FILE") (supervisor + bot)"
else
  echo "gagal start, cek $LOG_FILE" >&2
  tail -5 "$LOG_FILE" >&2
  rm -f "$PID_FILE"
  exit 1
fi
