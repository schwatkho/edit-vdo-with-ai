#!/usr/bin/env bash
# setup-nosudo.sh — Edit VDO with AI: From Zero to Your Own Style
# ติดตั้งเครื่องมือแบบ "ไม่ใช้ sudo และไม่ใช้ Homebrew" ลงในโฟลเดอร์ ~/.local ของผู้ใช้เอง
# Installs the tools WITHOUT sudo and WITHOUT Homebrew, into the user's own ~/.local.
# ใช้บน macOS เท่านั้น (Apple Silicon และ Intel) / macOS only (arm64 and x86_64).
# รันซ้ำได้ ข้ามตัวที่มีอยู่แล้ว / Safe to re-run; skips what already works.
#
# รัน / Run:
#   bash setup-nosudo.sh
# หรือ / or:
#   curl -fsSL https://schwatkho.github.io/edit-vdo-with-ai/setup-nosudo.sh | bash
#
# ตัวแปรที่ปรับได้ / Optional variables:
#   NODE_MAJOR=22   สายเวอร์ชัน Node ที่จะลงถ้ายังไม่มี (ค่าเริ่มต้น 22 LTS ใช้ได้กับ macOS 13 ขึ้นไป) / Node line to install if missing

# Do not abort the whole run on a single failure.
set +e

MIN_NODE="22.19.0"
NODE_MAJOR="${NODE_MAJOR:-22}"
LOCAL_DIR="$HOME/.local"
BIN_DIR="$LOCAL_DIR/bin"
NODE_DIR="$LOCAL_DIR/node"

# ffmpeg / ffprobe: pinned static builds (ffmpeg 6.1.1) from the eugeneware/ffmpeg-static GitHub release b6.1.1.
# Each file is checked against the SHA-256 below before use.
FF_BASE="https://github.com/eugeneware/ffmpeg-static/releases/download/b6.1.1"
SHA_FFMPEG_ARM64="8923876afa8db5585022d7860ec7e589af192f441c56793971276d450ed3bbfa"
SHA_FFMPEG_X64="929b375c1182d956c51f7ac25e0b2b0411fb01f6f407aa15c9758efeb4242106"
SHA_FFPROBE_ARM64="d986a8ec7b030899fe66a8a288ed809a3543338705a3ce178cfb85869c5d80be"
SHA_FFPROBE_X64="d4da574d6e2e197bd259b47d69cf262df9e312af24ad960444f6d806d3d4c186"
# Fallback source (ffmpeg.martin-riedl.de, builds listed on ffmpeg.org): single-binary zip files.
FF_FALLBACK_BASE="https://ffmpeg.martin-riedl.de/redirect/latest/macos"

# --- output helpers (Thai / English) ---
if [ -t 1 ]; then
  C_OK="$(printf '\033[32m')"
  C_BAD="$(printf '\033[31m')"
  C_BOLD="$(printf '\033[1m')"
  C_RESET="$(printf '\033[0m')"
else
  C_OK=""; C_BAD=""; C_BOLD=""; C_RESET=""
fi

info() { printf '%s\n' "$*"; }
step() { printf '\n%s==> %s%s\n' "$C_BOLD" "$*" "$C_RESET"; }
note() { printf '    %s\n' "$*"; }
ok()   { printf '    %s✓ %s%s\n' "$C_OK" "$*" "$C_RESET"; }
warn() { printf '    %s! %s%s\n' "$C_BAD" "$*" "$C_RESET"; }

cmd_exists() { command -v "$1" >/dev/null 2>&1; }

# --- version helpers (bash 3.2 compatible) ---
normalize_ver() {
  local raw="$1"
  local v x=0 y=0 z=0
  v="$(printf '%s' "$raw" | grep -oE '[0-9]+(\.[0-9]+)+' | head -n 1)"
  if [ -z "$v" ]; then
    v="$(printf '%s' "$raw" | grep -oE '[0-9]+' | head -n 1)"
  fi
  [ -n "$v" ] || { printf '0.0.0'; return; }
  x="${v%%.*}"
  if [ "$v" != "$x" ]; then
    v="${v#*.}"
    y="${v%%.*}"
    if [ "$v" != "$y" ]; then
      v="${v#*.}"
      z="${v%%.*}"
    fi
  fi
  printf '%d.%d.%d' "${x:-0}" "${y:-0}" "${z:-0}"
}

# Return 0 if $1 >= $2
ver_ge() {
  local a b ax ay az bx by bz
  a="$(normalize_ver "$1")"
  b="$(normalize_ver "$2")"
  ax="${a%%.*}"; a="${a#*.}"; ay="${a%%.*}"; az="${a#*.}"
  bx="${b%%.*}"; b="${b#*.}"; by="${b%%.*}"; bz="${b#*.}"
  if [ "$ax" -gt "$bx" ]; then return 0; fi
  if [ "$ax" -lt "$bx" ]; then return 1; fi
  if [ "$ay" -gt "$by" ]; then return 0; fi
  if [ "$ay" -lt "$by" ]; then return 1; fi
  if [ "$az" -ge "$bz" ]; then return 0; fi
  return 1
}

# --- status tracking ---
ST_NODE="❌"; VER_NODE="—"; NOTE_NODE=""
ST_FFMPEG="❌"; VER_FFMPEG="—"; NOTE_FFMPEG=""
ST_FFPROBE="❌"; VER_FFPROBE="—"; NOTE_FFPROBE=""
ST_SKILLS="❌"; VER_SKILLS="—"; NOTE_SKILLS=""
ST_DOCTOR="❌"; VER_DOCTOR="—"; NOTE_DOCTOR=""
ST_WHISPER="➖"; VER_WHISPER="—"; NOTE_WHISPER=""

# --- OS guard ---
if [ "$(uname -s)" != "Darwin" ]; then
  info "สคริปต์นี้ใช้บน macOS เท่านั้น / This script is for macOS only."
  info "ตอนนี้ระบบคือ / Current OS: $(uname -s)"
  exit 1
fi

# --- architecture: arm64 (Apple Silicon) or x64 (Intel) ---
# A shell running under Rosetta reports x86_64 even on Apple Silicon, so ask the hardware.
ARCH="x64"
if [ "$(uname -m)" = "arm64" ] || [ "$(sysctl -in hw.optional.arm64 2>/dev/null)" = "1" ]; then
  ARCH="arm64"
fi

printf '%s\n' "--------------------------------------------------"
info "Edit VDO with AI — ติดตั้งแบบไม่ใช้ sudo / no-sudo install"
info "เครื่อง / Machine: $(sw_vers -productName 2>/dev/null) $(sw_vers -productVersion 2>/dev/null) ($(uname -m), ใช้ชุด / using: $ARCH)"
info "ติดตั้งลง / Install dir: $LOCAL_DIR (ไม่ต้องใช้รหัสผ่านเครื่อง / no Mac password needed)"
printf '%s\n' "--------------------------------------------------"

# --- PATH for THIS run (Claude Code's shell may not load ~/.zprofile) ---
mkdir -p "$BIN_DIR"
PATH="$BIN_DIR:/opt/homebrew/bin:/usr/local/bin:$PATH"
export PATH
export npm_config_update_notifier=false

# --- small helpers ---
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/edit-vdo-setup.XXXXXX" 2>/dev/null)"
if [ -z "$TMP_ROOT" ] || [ ! -d "$TMP_ROOT" ]; then
  TMP_ROOT="$HOME/.local/tmp-edit-vdo-setup"
  mkdir -p "$TMP_ROOT"
fi
# shellcheck disable=SC2317  # called by the EXIT trap
cleanup() { rm -rf "$TMP_ROOT"; }
trap cleanup EXIT

download() {
  # $1=url $2=output file
  curl -fL --retry 3 --retry-delay 2 --connect-timeout 20 --max-time 900 -sS -o "$2" "$1"
}

sha256_of() {
  shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'
}

clear_quarantine() {
  xattr -dr com.apple.quarantine "$1" >/dev/null 2>&1 || true
}

# Does this tool start and print a version? (used before we trust a binary)
tool_runs() {
  "$1" -version >/dev/null 2>&1
}

append_unique_line() {
  # $1=file $2=line $3=grep needle
  local file="$1" line="$2" needle="$3"
  mkdir -p "$(dirname "$file")"
  if [ -f "$file" ] && grep -F "$needle" "$file" >/dev/null 2>&1; then
    return 0
  fi
  if [ -f "$file" ] && [ -s "$file" ]; then
    printf '\n' >> "$file"
  fi
  printf '%s\n' "$line" >> "$file"
}

# ============================================================
# 1. Node.js >= 22.19 into ~/.local/node (no sudo)
# ============================================================
step "1/6 Node.js (ต้อง / need v${MIN_NODE}+)"

node_current() {
  if cmd_exists node; then
    node -v 2>/dev/null
  fi
}

node_ok() {
  local cur
  cur="$(node_current)"
  [ -n "$cur" ] && cmd_exists npx && ver_ge "$cur" "$MIN_NODE"
}

install_node() {
  local sums file ver url sum_expected sum_actual tarball extract
  # Pick the newest release of the chosen line and read its official checksum list.
  sums="$TMP_ROOT/SHASUMS256.txt"
  if ! download "https://nodejs.org/dist/latest-v${NODE_MAJOR}.x/SHASUMS256.txt" "$sums"; then
    note "โหลดรายการเวอร์ชัน v${NODE_MAJOR} ไม่ได้ / cannot read the v${NODE_MAJOR} release list"
    return 1
  fi
  file="$(grep -E " node-v[0-9.]+-darwin-${ARCH}\.tar\.gz\$" "$sums" | awk '{print $2}' | head -n 1)"
  sum_expected="$(grep -E " node-v[0-9.]+-darwin-${ARCH}\.tar\.gz\$" "$sums" | awk '{print $1}' | head -n 1)"
  if [ -z "$file" ] || [ -z "$sum_expected" ]; then
    note "ไม่พบไฟล์ Node สำหรับ darwin-${ARCH} / no Node tarball found for darwin-${ARCH}"
    return 1
  fi
  ver="${file#node-}"; ver="${ver%%-darwin*}"
  url="https://nodejs.org/dist/${ver}/${file}"
  note "กำลังโหลด / downloading: $url"
  tarball="$TMP_ROOT/$file"
  if ! download "$url" "$tarball"; then
    note "โหลดไม่สำเร็จ / download failed"
    return 1
  fi
  sum_actual="$(sha256_of "$tarball")"
  if [ "$sum_actual" != "$sum_expected" ]; then
    note "checksum ไม่ตรง / checksum mismatch ($sum_actual)"
    return 1
  fi
  extract="$TMP_ROOT/node-extract"
  rm -rf "$extract"; mkdir -p "$extract"
  if ! tar -xzf "$tarball" -C "$extract" --strip-components=1; then
    note "แตกไฟล์ไม่สำเร็จ / extract failed"
    return 1
  fi
  if [ ! -x "$extract/bin/node" ]; then
    note "ไม่พบ bin/node ในไฟล์ที่แตก / bin/node missing after extract"
    return 1
  fi
  clear_quarantine "$extract"
  rm -rf "$NODE_DIR"
  mkdir -p "$LOCAL_DIR"
  if ! mv "$extract" "$NODE_DIR"; then
    note "ย้ายไฟล์ไป $NODE_DIR ไม่สำเร็จ / could not move into $NODE_DIR"
    return 1
  fi
  # Symlink the commands into ~/.local/bin
  ln -sf "$NODE_DIR/bin/node" "$BIN_DIR/node"
  ln -sf "$NODE_DIR/bin/npm" "$BIN_DIR/npm"
  ln -sf "$NODE_DIR/bin/npx" "$BIN_DIR/npx"
  if [ -e "$NODE_DIR/bin/corepack" ]; then ln -sf "$NODE_DIR/bin/corepack" "$BIN_DIR/corepack"; fi
  hash -r 2>/dev/null
  return 0
}

if node_ok; then
  VER_NODE="$(node_current)"
  ST_NODE="✅"
  NOTE_NODE="มีอยู่แล้ว / already installed ($(command -v node))"
  ok "มีอยู่แล้ว / already installed: $VER_NODE ($(command -v node))"
else
  cur="$(node_current)"
  if [ -n "$cur" ]; then
    note "เวอร์ชันปัจจุบันต่ำเกินไปหรือไม่มี npx / current node is too old or npx missing: $cur"
  else
    note "ยังไม่มี — กำลังติดตั้งลง ~/.local/node / not found — installing into ~/.local/node"
  fi
  if install_node && node_ok; then
    VER_NODE="$(node_current)"
    ST_NODE="✅"
    NOTE_NODE="ติดตั้งแล้ว / installed ($NODE_DIR)"
    ok "พร้อมใช้ / ready: $VER_NODE ($(command -v node))"
  else
    VER_NODE="$(node_current)"
    [ -n "$VER_NODE" ] || VER_NODE="—"
    NOTE_NODE="ติดตั้งไม่สำเร็จ / install failed (ตอนนี้ / now: $VER_NODE)"
    warn "$NOTE_NODE"
  fi
fi

# ============================================================
# 2-3. FFmpeg + FFprobe static builds into ~/.local/bin (no sudo)
# ============================================================
# install_media_tool NAME   (NAME = ffmpeg or ffprobe)
install_media_tool() {
  local name="$1" file url sum_expected sum_actual gz out work
  work="$TMP_ROOT/$name"
  rm -rf "$work"; mkdir -p "$work"
  out="$work/$name"

  # Source 1: pinned GitHub release asset (gzip of the single binary), SHA-256 checked.
  file="${name}-darwin-${ARCH}.gz"
  url="$FF_BASE/$file"
  case "$name-$ARCH" in
    ffmpeg-arm64) sum_expected="$SHA_FFMPEG_ARM64" ;;
    ffmpeg-x64) sum_expected="$SHA_FFMPEG_X64" ;;
    ffprobe-arm64) sum_expected="$SHA_FFPROBE_ARM64" ;;
    ffprobe-x64) sum_expected="$SHA_FFPROBE_X64" ;;
  esac
  gz="$work/$file"
  note "แหล่งที่ 1 / source 1: $url"
  if download "$url" "$gz"; then
    sum_actual="$(sha256_of "$gz")"
    if [ "$sum_actual" = "$sum_expected" ] && gunzip -c "$gz" > "$out" 2>/dev/null && [ -s "$out" ]; then
      if finish_media_tool "$name" "$out"; then return 0; fi
    else
      note "checksum หรือการแตกไฟล์ไม่ผ่าน / checksum or unzip failed"
    fi
  else
    note "โหลดจากแหล่งที่ 1 ไม่ได้ / source 1 download failed"
  fi

  # Source 2: ffmpeg.martin-riedl.de (zip containing one binary). Try release, then snapshot.
  local arch_dir kind zipf
  if [ "$ARCH" = "arm64" ]; then arch_dir="arm64"; else arch_dir="amd64"; fi
  for kind in release snapshot; do
    url="$FF_FALLBACK_BASE/$arch_dir/$kind/$name.zip"
    zipf="$work/$name-$kind.zip"
    note "แหล่งสำรอง / fallback: $url"
    if download "$url" "$zipf"; then
      rm -f "$out"
      if unzip -oq "$zipf" -d "$work" 2>/dev/null && [ -s "$out" ]; then
        if finish_media_tool "$name" "$out"; then return 0; fi
      else
        note "แตกไฟล์ zip ไม่สำเร็จ / unzip failed"
      fi
    fi
  done
  return 1
}

# Make a downloaded binary runnable and move it into ~/.local/bin.
finish_media_tool() {
  local name="$1" src="$2"
  chmod +x "$src"
  clear_quarantine "$src"
  if ! tool_runs "$src"; then
    # Apple Silicon only runs signed binaries; ad-hoc sign (no certificate, no sudo).
    if cmd_exists codesign; then
      codesign -s - --force "$src" >/dev/null 2>&1 || true
    fi
  fi
  if ! tool_runs "$src"; then
    note "ไฟล์นี้รันไม่ได้ / this binary does not run"
    return 1
  fi
  mv -f "$src" "$BIN_DIR/$name" || return 1
  clear_quarantine "$BIN_DIR/$name"
  hash -r 2>/dev/null
  return 0
}

media_step() {
  # $1=label (e.g. "2/6 FFmpeg") $2=name  -> sets ST_/VER_/NOTE_ via eval-free case
  local name="$2" ver
  step "$1"
  if cmd_exists "$name" && tool_runs "$(command -v "$name")"; then
    ver="$("$name" -version 2>/dev/null | head -n 1)"
    set_media "$name" "✅" "$ver" "มีอยู่แล้ว / already installed ($(command -v "$name"))"
    ok "มีอยู่แล้ว / already installed: $ver ($(command -v "$name"))"
    return 0
  fi
  note "ยังไม่มี — กำลังโหลดไบนารีสำเร็จรูป / not found — downloading a static build"
  if install_media_tool "$name" && cmd_exists "$name" && tool_runs "$(command -v "$name")"; then
    ver="$("$name" -version 2>/dev/null | head -n 1)"
    set_media "$name" "✅" "$ver" "ติดตั้งแล้ว / installed ($BIN_DIR/$name)"
    ok "ติดตั้งแล้ว / installed: $ver"
  else
    set_media "$name" "❌" "—" "ติดตั้งไม่สำเร็จ / install failed"
    warn "ติดตั้ง $name ไม่สำเร็จ / could not install $name"
  fi
}

set_media() {
  # $1=name $2=status $3=version $4=note
  if [ "$1" = "ffmpeg" ]; then
    ST_FFMPEG="$2"; VER_FFMPEG="$3"; NOTE_FFMPEG="$4"
  else
    ST_FFPROBE="$2"; VER_FFPROBE="$3"; NOTE_FFPROBE="$4"
  fi
}

media_step "2/6 FFmpeg" ffmpeg
media_step "3/6 FFprobe" ffprobe

# ============================================================
# 4. PATH in ~/.zprofile and ~/.zshrc (only if missing)
# ============================================================
step "4/6 PATH (~/.zprofile, ~/.zshrc)"
# shellcheck disable=SC2016  # write a literal PATH line into the profile files
PATH_LINE='export PATH="$HOME/.local/bin:$PATH"'
append_unique_line "$HOME/.zprofile" "$PATH_LINE" '.local/bin'
append_unique_line "$HOME/.zshrc" "$PATH_LINE" '.local/bin'
if grep -F '.local/bin' "$HOME/.zprofile" >/dev/null 2>&1 && grep -F '.local/bin' "$HOME/.zshrc" >/dev/null 2>&1; then
  ok "มี ~/.local/bin ใน PATH ของ ~/.zprofile และ ~/.zshrc แล้ว / ~/.local/bin is in both files"
else
  warn "เขียน PATH ไม่ครบ / could not write PATH lines — ใช้ export PATH=\"\$HOME/.local/bin:\$PATH\" ก่อนรันคำสั่ง"
fi

# ============================================================
# 5. HyperFrames skills, then doctor
# ============================================================
step "5/6 HyperFrames skills"
if ! cmd_exists npx || [ "$ST_NODE" != "✅" ]; then
  NOTE_SKILLS="ข้าม เพราะยังไม่มี Node.js/npx / skipped — Node.js/npx is required first"
  warn "$NOTE_SKILLS"
else
  note "ติดตั้งชุดหลัก / installing core skills: npx hyperframes skills update"
  if npx --yes hyperframes skills update; then
    note "กำลังเช็ก / checking: npx hyperframes skills check"
    if npx --yes hyperframes skills check; then
      ST_SKILLS="✅"
      VER_SKILLS="skills check ผ่าน / passed"
      NOTE_SKILLS="ติดตั้งแล้ว / installed"
      ok "เช็กผ่าน / check passed"
    else
      ST_SKILLS="❌"
      VER_SKILLS="skills check ไม่ผ่าน / failed"
      NOTE_SKILLS="อัปเดตแล้วแต่เช็กไม่ผ่าน / update ran but check failed"
      warn "$NOTE_SKILLS"
    fi
  else
    NOTE_SKILLS="ติดตั้งไม่สำเร็จ / install failed"
    warn "$NOTE_SKILLS"
  fi
fi

step "6/6 npx hyperframes doctor"
if ! cmd_exists npx || [ "$ST_NODE" != "✅" ]; then
  NOTE_DOCTOR="ข้าม เพราะยังไม่มี Node.js/npx / skipped — Node.js/npx is required first"
  warn "$NOTE_DOCTOR"
else
  note "กำลังรัน / running: npx hyperframes doctor"
  note "ตัวที่ต้องผ่าน / required: Node.js 22.19+, FFmpeg/FFprobe, Chrome headless"
  doctor_log="$(mktemp "$TMP_ROOT/doctor.XXXXXX")"
  npx --yes hyperframes doctor 2>&1 | tee "$doctor_log"
  if grep -q "Required checks passed" "$doctor_log" 2>/dev/null; then
    ST_DOCTOR="✅"
    VER_DOCTOR="Required checks passed"
    NOTE_DOCTOR="ตัวที่จำเป็นผ่านแล้ว / required checks passed (บรรทัด ! เป็นตัวเลือก / ! lines are optional)"
    ok "$NOTE_DOCTOR"
  else
    ST_DOCTOR="❌"
    VER_DOCTOR="required checks ไม่ผ่าน / failed"
    NOTE_DOCTOR="ยังมีตัวที่จำเป็นไม่ผ่าน / a required check failed — ดูผลด้านบน / see output above"
    warn "$NOTE_DOCTOR"
  fi
fi

# ============================================================
# Optional: whisper-cpp (only if Homebrew already exists)
# ============================================================
step "ตัวเลือก / Optional: whisper-cpp"
whisper_cmd() {
  if cmd_exists whisper-cli; then
    printf '%s' whisper-cli
  elif cmd_exists whisper-cpp; then
    printf '%s' whisper-cpp
  elif cmd_exists whisper; then
    printf '%s' whisper
  fi
}
wcmd="$(whisper_cmd)"
if [ -n "$wcmd" ]; then
  VER_WHISPER="$("$wcmd" --version 2>&1 | head -n 1)"
  [ -n "$VER_WHISPER" ] || VER_WHISPER="$wcmd"
  ST_WHISPER="✅"
  NOTE_WHISPER="มีอยู่แล้ว / already installed"
  ok "มีอยู่แล้ว / already installed: $VER_WHISPER"
elif cmd_exists brew; then
  note "พบ Homebrew — กำลังติดตั้ง / Homebrew found — brew install whisper-cpp"
  if brew install whisper-cpp; then
    hash -r 2>/dev/null
    wcmd="$(whisper_cmd)"
    if [ -n "$wcmd" ]; then
      VER_WHISPER="$("$wcmd" --version 2>&1 | head -n 1)"
      [ -n "$VER_WHISPER" ] || VER_WHISPER="$wcmd"
      ST_WHISPER="✅"
      NOTE_WHISPER="ติดตั้งแล้ว / installed"
      ok "ติดตั้งแล้ว / installed: $VER_WHISPER"
    else
      ST_WHISPER="➖"
      NOTE_WHISPER="ติดตั้งแล้วแต่ยังหาคำสั่งไม่เจอ / installed but command not found"
      note "$NOTE_WHISPER"
    fi
  else
    ST_WHISPER="➖"
    NOTE_WHISPER="brew install ไม่สำเร็จ ข้ามได้ / brew install failed, optional"
    note "$NOTE_WHISPER"
  fi
else
  ST_WHISPER="➖"
  NOTE_WHISPER="ข้าม เพราะไม่มี Homebrew (ไม่จำเป็นสำหรับบทเรียนหลัก) / skipped — no Homebrew (optional)"
  note "$NOTE_WHISPER"
  note "ใช้ตอนทำซับจากเสียงเท่านั้น / only needed for transcribing speech to subtitles"
fi

# ============================================================
# Summary
# ============================================================
printf '\n%s' ""
info "=================================================="
info "สรุป / Summary"
info "=================================================="
printf '%s\n' "--------------------------------------------------"
printf '%-4s %-18s %s\n' "" "เครื่องมือ / Tool" "เวอร์ชัน / Version"
printf '%s\n' "--------------------------------------------------"
printf '%-4s %-18s %s\n' "$ST_NODE" "Node.js" "$VER_NODE"
printf '%-4s %-18s %s\n' "$ST_FFMPEG" "FFmpeg" "$VER_FFMPEG"
printf '%-4s %-18s %s\n' "$ST_FFPROBE" "FFprobe" "$VER_FFPROBE"
printf '%-4s %-18s %s\n' "$ST_SKILLS" "HyperFrames skills" "$VER_SKILLS"
printf '%-4s %-18s %s\n' "$ST_DOCTOR" "hyperframes doctor" "$VER_DOCTOR"
printf '%-4s %-18s %s\n' "$ST_WHISPER" "whisper-cpp (ตัวเลือก)" "$VER_WHISPER"
printf '%s\n' "--------------------------------------------------"

if [ -n "$NOTE_NODE" ]; then note "Node.js: $NOTE_NODE"; fi
if [ -n "$NOTE_FFMPEG" ]; then note "FFmpeg: $NOTE_FFMPEG"; fi
if [ -n "$NOTE_FFPROBE" ]; then note "FFprobe: $NOTE_FFPROBE"; fi
if [ -n "$NOTE_SKILLS" ]; then note "HyperFrames skills: $NOTE_SKILLS"; fi
if [ -n "$NOTE_DOCTOR" ]; then note "doctor: $NOTE_DOCTOR"; fi
if [ -n "$NOTE_WHISPER" ]; then note "whisper-cpp: $NOTE_WHISPER"; fi

info ""
info "พาธเต็มของเครื่องมือ / Full paths:"
info "  node:    $(command -v node 2>/dev/null || echo '—')"
info "  npx:     $(command -v npx 2>/dev/null || echo '—')"
info "  ffmpeg:  $(command -v ffmpeg 2>/dev/null || echo '—')"
info "  ffprobe: $(command -v ffprobe 2>/dev/null || echo '—')"
info "  ถ้าเปิดเทอร์มินัลใหม่แล้วหาคำสั่งไม่เจอ ให้รัน / if a new terminal can't find them, run:"
info "    export PATH=\"\$HOME/.local/bin:\$PATH\""
info ""
info "ขั้นถัดไป / Next:"
info "  1. ออกจากแอป Claude ให้หมด แล้วเปิดใหม่ (Cmd+Q แล้วเปิดอีกครั้ง)"
info "     Quit Claude Desktop completely (Cmd+Q), then reopen it."
info "  2. เปิดแท็บ Code เลือกโฟลเดอร์งาน แล้วพิมพ์ / ดูว่ามี /hyperframes"
info "     Open the Code tab, pick your folder, type / and look for /hyperframes."
info ""

if [ "$ST_NODE" = "✅" ] && [ "$ST_FFMPEG" = "✅" ] && [ "$ST_FFPROBE" = "✅" ] && [ "$ST_SKILLS" = "✅" ] && [ "$ST_DOCTOR" = "✅" ]; then
  ok "ครบทุกตัวที่จำเป็นแล้ว / All required tools are ready."
  exit 0
fi

warn "ยังมีบางตัวที่ไม่พร้อม — ดูตารางด้านบน แล้วรันสคริปต์นี้ซ้ำได้ / Some tools are not ready — see the table above; re-running this script is safe."
exit 1
