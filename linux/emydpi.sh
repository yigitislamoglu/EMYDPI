#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY="${DIR}/emydpi.py"

if ! command -v python3 >/dev/null 2>&1; then
  echo "[!] python3 bulunamadı. Fedora'da: sudo dnf install python3"
  exit 1
fi

ACT="${1:-}"
if [ -z "$ACT" ]; then
  echo "=== EMYDPI (Linux / Fedora) ==="
  echo "1) Kur / Onar (Discord + Roblox)"
  echo "2) Bağlantı testi"
  echo "3) Durum"
  echo "4) Başlat"
  echo "5) Durdur"
  echo "6) Kaldır"
  echo "7) Günlük (log)"
  echo "8) Yalnızca Wattpad kur"
  echo "9) Tüm servisleri kur"
  echo "10) Ev Modunu aç (PS5, Xbox, TV, iPhone)"
  echo "11) Ev Modunu kapat"
  read -rp "Seçimin (1-11): " ch
  case "$ch" in
    1) ACT="install" ;;
    2) ACT="test" ;;
    3) ACT="status" ;;
    4) ACT="start" ;;
    5) ACT="stop" ;;
    6) ACT="uninstall" ;;
    7) ACT="log" ;;
    8) ACT="install"; set -- install --services Wattpad ;;
    9) ACT="install"; set -- install --services Discord,Roblox,Wattpad ;;
    10) ACT="lan"; set -- lan on ;;
    11) ACT="lan"; set -- lan off ;;
    *) echo "Geçersiz seçim."; exit 1 ;;
  esac
fi

NEED_ROOT=0
if [[ "$ACT" =~ ^(install|uninstall|start|stop)$ ]]; then NEED_ROOT=1; fi
if [ "$ACT" = "sites" ] && [ -n "${2:-}" ] && [ "${2:-}" != "list" ]; then NEED_ROOT=1; fi
if [ "$ACT" = "lan" ] && [[ "${2:-}" =~ ^(on|off)$ ]]; then NEED_ROOT=1; fi
if [ "$NEED_ROOT" -eq 1 ] && [ "$(id -u)" -ne 0 ]; then
  exec sudo python3 "$PY" "$ACT" "${@:2}"
fi

exec python3 "$PY" "$ACT" "${@:2}"
