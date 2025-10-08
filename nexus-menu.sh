#!/usr/bin/env bash
# Nexus Network – Auto Install & Runner (Menu)
# Tested on Ubuntu 22.04 / 24.04
# Author: your friendly AI :)

set -euo pipefail

REPO_URL="https://github.com/kira1752/nexus-cli.git"
REPO_DIR="$HOME/nexus-cli"
BIN_NAME="nexus-network"
BIN_PATH="/usr/local/bin/${BIN_NAME}"

# Try to source cargo if exists
maybe_source_cargo() {
  if [ -f "$HOME/.cargo/env" ]; then
    # shellcheck disable=SC1091
    source "$HOME/.cargo/env" || true
  fi
}

check_cmd() { command -v "$1" >/dev/null 2>&1; }

suggest_threads() {
  # Saran: RAM(GB) - 2 (min 1)
  local mem_gb
  mem_gb=$(free -g | awk '/^Mem:/{print $2}')
  if [[ -z "${mem_gb}" || "${mem_gb}" -lt 1 ]]; then
    echo "2"
    return
  fi
  local sug=$((mem_gb - 2))
  if [[ $sug -lt 1 ]]; then sug=1; fi
  echo "$sug"
}

install_dependencies() {
  echo "==> Update & install deps…"
  sudo apt update -y
  sudo apt install -y \
    build-essential pkg-config libssl-dev protobuf-compiler \
    git curl screen

  echo "==> Install Rust (rustup) non-interactive…"
  if ! check_cmd cargo; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
  else
    echo "Rust/Cargo sudah ada, skip."
  fi
  maybe_source_cargo

  echo "==> Clone/Update repo nexus-cli…"
  if [ -d "$REPO_DIR/.git" ]; then
    git -C "$REPO_DIR" fetch --all --tags
    git -C "$REPO_DIR" pull --ff-only
  else
    git clone "$REPO_URL" "$REPO_DIR"
  fi

  echo "==> Build release binary… (butuh waktu, sabar ya)"
  maybe_source_cargo
  cd "$REPO_DIR/clients/cli"
  cargo build --release

  echo "==> Install binary to ${BIN_PATH}…"
  sudo cp "target/release/${BIN_NAME}" "$BIN_PATH"
  sudo chmod +x "$BIN_PATH"

  echo
  echo "Selesai! Cek versi/banternya:"
  "${BIN_PATH}" --help || true
  echo
  echo "Binary terpasang di: ${BIN_PATH}"
}

run_node() {
  if [ ! -x "$BIN_PATH" ]; then
    echo "Binary ${BIN_PATH} belum ada/execute. Jalankan menu 1 dulu."
    return
  fi

  echo "=== Run Nexus Node ==="
  read -rp "Masukkan NODE ID (YOURNODEID): " NODE_ID
  if [[ -z "$NODE_ID" ]]; then
    echo "NODE ID wajib diisi."
    return
  fi

  local default_threads
  default_threads=$(suggest_threads)
  read -rp "Masukkan max threads [saran: ${default_threads}]: " MAX_THREADS
  if [[ -z "$MAX_THREADS" ]]; then MAX_THREADS="$default_threads"; fi

  local default_diff="extra_large_5"
  echo "Pilihan contoh difficulty: small_*, medium_*, large_*, extra_large_1..5"
  read -rp "Masukkan difficulty [default: ${default_diff}]: " DIFFICULTY
  if [[ -z "$DIFFICULTY" ]]; then DIFFICULTY="$default_diff"; fi

  echo
  echo "Konfigurasi:"
  echo "  NODE ID     : $NODE_ID"
  echo "  MAX THREADS : $MAX_THREADS"
  echo "  DIFFICULTY  : $DIFFICULTY"
  read -rp "Lanjut jalankan di screen bernama 'nexus'? [y/N]: " YN
  if [[ ! "$YN" =~ ^[Yy]$ ]]; then
    echo "Batal."
    return
  fi

  # Matikan screen lama jika ada
  if screen -list | grep -q "\.nexus"; then
    echo "Menutup screen lama 'nexus'…"
    screen -S nexus -X quit || true
  fi

  LOG_FILE="$HOME/nexus.log"
  CMD="${BIN_PATH} start --node-id ${NODE_ID} --max-threads ${MAX_THREADS} --max-difficulty ${DIFFICULTY}"

  echo "Menjalankan:"
  echo "  $CMD"
  echo "Log: $LOG_FILE"

  # Jalankan dalam screen, dengan shell login (-l) agar PATH & cargo env kepick
  screen -dmS nexus bash -lc "$CMD 2>&1 | tee -a \"$LOG_FILE\""

  echo
  echo "Node dijalankan di screen 'nexus'."
  echo "Perintah berguna:"
  echo "  screen -r nexus          # melihat output (attach)"
  echo "  Ctrl+A lalu D            # detach kembali"
  echo "  tail -f \"$LOG_FILE\"     # lihat log via file"
  echo "  screen -S nexus -X quit  # stop node (tutup screen)"
}

menu() {
  while true; do
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo " Nexus Network – Installer & Runner Menu "
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo " 1) Install dependencies + build & install binary"
    echo " 2) Run node (masukkan Node ID, max-threads, difficulty)"
    echo " 3) Cek status screen/log"
    echo " 4) Stop node (tutup screen)"
    echo " 0) Exit"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    read -rp "Pilih: " CH

    case "$CH" in
      1) install_dependencies ;;
      2) run_node ;;
      3)
        echo "== Screen list =="
        screen -list || true
        echo
        echo "== Last log lines =="
        tail -n 50 "$HOME/nexus.log" 2>/dev/null || echo "Belum ada log."
        echo
        ;;
      4)
        if screen -list | grep -q "\.nexus"; then
          screen -S nexus -X quit || true
          echo "Screen 'nexus' ditutup."
        else
          echo "Tidak ada screen 'nexus'."
        fi
        ;;
      0) exit 0 ;;
      *) echo "Pilihan tidak dikenali." ;;
    esac
    echo
  done
}

maybe_source_cargo
menu
