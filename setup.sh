#!/usr/bin/env bash
# setup.sh — Edit VDO with AI: From Zero to Your Own Style
# เช็กแล้วติดตั้งเฉพาะตัวที่ยังไม่มีหรือเวอร์ชันต่ำเกินไป
# Checks, then installs only what's missing or too old.
# ใช้บน macOS เท่านั้น / macOS only.
#
# รัน / Run:
#   curl -fsSL https://schwatkho.github.io/edit-vdo-with-ai/setup.sh | bash
# หรือดาวน์โหลดมาอ่านก่อน / or read it first, then:
#   bash setup.sh

# Do not abort the whole run on a single failure.
set +e

MIN_NODE="22.19.0"
BREW_INSTALL='https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh'
CLAUDE_INSTALL='https://claude.ai/install.sh'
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

# --- version helpers (bash 3.2 compatible, no sort -V required) ---
# Prints x.y.z from strings like "v22.19.0", "ffmpeg version 7.1.1", "2.1.118 (Claude Code)".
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
ST_BREW="❌"; VER_BREW="—"; NOTE_BREW=""
ST_NODE="❌"; VER_NODE="—"; NOTE_NODE=""
ST_FFMPEG="❌"; VER_FFMPEG="—"; NOTE_FFMPEG=""
ST_CLAUDE="❌"; VER_CLAUDE="—"; NOTE_CLAUDE=""
ST_SKILLS="❌"; VER_SKILLS="—"; NOTE_SKILLS=""
ST_WHISPER="❌"; VER_WHISPER="—"; NOTE_WHISPER=""
ST_DOCTOR="❌"; VER_DOCTOR="—"; NOTE_DOCTOR=""

cmd_exists() { command -v "$1" >/dev/null 2>&1; }

# Prefer the terminal for prompts when this script is piped (curl | bash),
# so Homebrew can ask for the Mac password.
if [ ! -t 0 ]; then
  { exec </dev/tty; } 2>/dev/null || true
fi

# --- OS guard ---
if [ "$(uname -s)" != "Darwin" ]; then
  info "สคริปต์นี้ใช้บน macOS เท่านั้น / This script is for macOS only."
  info "ตอนนี้ระบบคือ / Current OS: $(uname -s)"
  info "ถ้าไม่ใช่ Mac ให้ลงทีละตัวตามหน้าบทเรียน / Follow the manual steps on the class page instead:"
  info "  https://schwatkho.github.io/edit-vdo-with-ai/#setup"
  exit 1
fi

printf '%s\n' "--------------------------------------------------"
info "Edit VDO with AI — เช็กและติดตั้งเครื่องมือ / check & install tools"
info "เครื่อง / Machine: $(sw_vers -productName 2>/dev/null) $(sw_vers -productVersion 2>/dev/null) ($(uname -m))"
printf '%s\n' "--------------------------------------------------"

# --- PATH helpers ---
ensure_brew_in_session() {
  if cmd_exists brew; then
    eval "$(brew shellenv 2>/dev/null)"
    return 0
  fi
  if [ -x /opt/homebrew/bin/brew ]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
    return 0
  fi
  if [ -x /usr/local/bin/brew ]; then
    eval "$(/usr/local/bin/brew shellenv)"
    return 0
  fi
  return 1
}

brew_bin_path() {
  if [ -x /opt/homebrew/bin/brew ]; then
    printf '%s' /opt/homebrew/bin/brew
  elif [ -x /usr/local/bin/brew ]; then
    printf '%s' /usr/local/bin/brew
  elif cmd_exists brew; then
    command -v brew
  fi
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

persist_brew_path() {
  local bin line
  bin="$(brew_bin_path)"
  [ -n "$bin" ] || return 1
  line="eval \"\$(${bin} shellenv)\""
  append_unique_line "$HOME/.zprofile" "$line" "brew shellenv"
}

persist_local_bin() {
  # shellcheck disable=SC2016  # write a literal PATH line into ~/.zprofile
  append_unique_line "$HOME/.zprofile" 'export PATH="$HOME/.local/bin:$PATH"' '.local/bin'
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
  esac
}

# ============================================================
# 1. Homebrew
# ============================================================
step "1/7 Homebrew"
ensure_brew_in_session
if cmd_exists brew; then
  VER_BREW="$(brew -v 2>/dev/null | head -n 1)"
  persist_brew_path
  ST_BREW="✅"
  NOTE_BREW="มีอยู่แล้ว / already installed"
  ok "มีอยู่แล้ว / already installed: $VER_BREW"
else
  note "ยังไม่มี — กำลังติดตั้งจาก brew.sh / not found — installing from brew.sh"
  note "อาจถามรหัสผ่าน Mac / may ask for your Mac password"
  # ไม่ตั้ง NONINTERACTIVE: ตัวติดตั้ง Homebrew ต้องถามรหัสผ่านและรอกด Enter เอง
  # Do not set NONINTERACTIVE: the Homebrew installer must ask for the password (sudo) and wait for Enter.
  if /bin/bash -c "$(curl -fsSL "$BREW_INSTALL")"; then
    ensure_brew_in_session
    persist_brew_path
    if cmd_exists brew; then
      VER_BREW="$(brew -v 2>/dev/null | head -n 1)"
      ST_BREW="✅"
      NOTE_BREW="ติดตั้งแล้ว / installed"
      ok "ติดตั้งแล้ว / installed: $VER_BREW"
    else
      NOTE_BREW="ติดตั้งแล้วแต่ยังหา brew ไม่เจอใน PATH / installed but not on PATH — เปิด Terminal ใหม่แล้วลองอีกครั้ง / open a new Terminal and retry"
      warn "$NOTE_BREW"
    fi
  else
    NOTE_BREW="ติดตั้งไม่สำเร็จ / install failed"
    warn "$NOTE_BREW — ดู https://brew.sh"
  fi
fi

# ============================================================
# 2. Node.js >= 22.19
# ============================================================
step "2/7 Node.js (ต้อง / need v${MIN_NODE}+)"

node_current() {
  if cmd_exists node; then
    node -v 2>/dev/null
  fi
}

node_is_ok() {
  local v
  v="$(node_current)"
  [ -n "$v" ] && ver_ge "$v" "$MIN_NODE"
}

if node_is_ok; then
  VER_NODE="$(node_current)"
  ST_NODE="✅"
  NOTE_NODE="มีอยู่แล้ว / already installed"
  ok "มีอยู่แล้ว / already installed: $VER_NODE"
else
  if ! cmd_exists brew; then
    NOTE_NODE="ข้าม เพราะยังไม่มี Homebrew / skipped — Homebrew is required first"
    warn "$NOTE_NODE"
  else
    cur="$(node_current)"
    if [ -n "$cur" ]; then
      note "เวอร์ชันปัจจุบันต่ำเกินไป / current version is too old: $cur (ต้องการ / need v${MIN_NODE}+)"
    else
      note "ยังไม่มี — กำลังติดตั้งด้วย Homebrew / not found — installing with Homebrew"
    fi
    if brew list node >/dev/null 2>&1; then
      brew upgrade node
    else
      brew install node
    fi
    ensure_brew_in_session
    hash -r 2>/dev/null

    if ! node_is_ok; then
      note "สูตร node ยังต่ำกว่า ${MIN_NODE} — ลอง node@22 / default formula is too old, trying node@22"
      brew install node@22
      brew link --overwrite --force node@22
      node22_prefix="$(brew --prefix node@22 2>/dev/null)"
      if [ -n "$node22_prefix" ] && [ -d "$node22_prefix/bin" ]; then
        PATH="$node22_prefix/bin:$PATH"
        export PATH
      fi
      ensure_brew_in_session
      hash -r 2>/dev/null
    fi

    if node_is_ok; then
      VER_NODE="$(node_current)"
      ST_NODE="✅"
      NOTE_NODE="ติดตั้ง/อัปเดตแล้ว / installed or upgraded"
      ok "พร้อมใช้ / ready: $VER_NODE"
    else
      VER_NODE="$(node_current)"
      [ -n "$VER_NODE" ] || VER_NODE="—"
      NOTE_NODE="ยังไม่ถึง v${MIN_NODE} / still below v${MIN_NODE}"
      warn "$NOTE_NODE (ตอนนี้ / now: $VER_NODE)"
    fi
  fi
fi

# ============================================================
# 3. FFmpeg
# ============================================================
step "3/7 FFmpeg"
if cmd_exists ffmpeg; then
  VER_FFMPEG="$(ffmpeg -version 2>/dev/null | head -n 1)"
  ST_FFMPEG="✅"
  NOTE_FFMPEG="มีอยู่แล้ว / already installed"
  ok "มีอยู่แล้ว / already installed: $VER_FFMPEG"
else
  if ! cmd_exists brew; then
    NOTE_FFMPEG="ข้าม เพราะยังไม่มี Homebrew / skipped — Homebrew is required first"
    warn "$NOTE_FFMPEG"
  else
    note "ยังไม่มี — กำลังติดตั้ง / not found — installing with brew install ffmpeg"
    if brew install ffmpeg; then
      ensure_brew_in_session
      hash -r 2>/dev/null
      if cmd_exists ffmpeg; then
        VER_FFMPEG="$(ffmpeg -version 2>/dev/null | head -n 1)"
        ST_FFMPEG="✅"
        NOTE_FFMPEG="ติดตั้งแล้ว / installed"
        ok "ติดตั้งแล้ว / installed: $VER_FFMPEG"
      else
        NOTE_FFMPEG="ติดตั้งแล้วแต่ยังหา ffmpeg ไม่เจอใน PATH / installed but not on PATH"
        warn "$NOTE_FFMPEG"
      fi
    else
      NOTE_FFMPEG="ติดตั้งไม่สำเร็จ / install failed"
      warn "$NOTE_FFMPEG"
    fi
  fi
fi

# ============================================================
# 4. whisper-cpp (recommended for subtitles)
# ============================================================
step "4/7 whisper-cpp"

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
else
  if ! cmd_exists brew; then
    NOTE_WHISPER="ข้าม เพราะยังไม่มี Homebrew / skipped — Homebrew is required first"
    warn "$NOTE_WHISPER"
  else
    note "ยังไม่มี — กำลังติดตั้ง / not found — installing with brew install whisper-cpp"
    note "ไฟล์โมเดลจะดาวน์โหลดแยก หรือตอนใช้ครั้งแรก / model files download separately or on first use"
    if brew install whisper-cpp; then
      ensure_brew_in_session
      hash -r 2>/dev/null
      wcmd="$(whisper_cmd)"
      if [ -n "$wcmd" ]; then
        VER_WHISPER="$("$wcmd" --version 2>&1 | head -n 1)"
        [ -n "$VER_WHISPER" ] || VER_WHISPER="$wcmd"
        ST_WHISPER="✅"
        NOTE_WHISPER="ติดตั้งแล้ว / installed"
        ok "ติดตั้งแล้ว / installed: $VER_WHISPER"
      else
        NOTE_WHISPER="ติดตั้งแล้วแต่ยังหาคำสั่งไม่เจอใน PATH / installed but command not on PATH"
        warn "$NOTE_WHISPER"
      fi
    else
      NOTE_WHISPER="ติดตั้งไม่สำเร็จ / install failed"
      warn "$NOTE_WHISPER"
    fi
  fi
fi

# ============================================================
# 5. Claude Desktop (Code tab) — CLI is optional
# Official docs:
#   https://code.claude.com/docs/en/desktop-quickstart
#     "The desktop app includes Claude Code, so you don't need
#      to install Node.js or the CLI to use the Code tab."
#     "Want `claude` in your terminal: install the CLI separately"
#   https://code.claude.com/docs/en/desktop
#     "In the Claude Desktop app, Claude Code is the Code tab."
#     "Local sessions load your personal skills from ~/.claude/skills/."
# ============================================================
step "5/7 Claude Desktop (แท็บ Code / Code tab)"

desktop_app=""
if [ -d "/Applications/Claude.app" ]; then
  desktop_app="/Applications/Claude.app"
elif [ -d "$HOME/Applications/Claude.app" ]; then
  desktop_app="$HOME/Applications/Claude.app"
fi

if [ -n "$desktop_app" ]; then
  VER_CLAUDE="$(defaults read "$desktop_app/Contents/Info" CFBundleShortVersionString 2>/dev/null)"
  [ -n "$VER_CLAUDE" ] || VER_CLAUDE="Claude.app"
  VER_CLAUDE="Claude Desktop $VER_CLAUDE"
  ST_CLAUDE="✅"
  NOTE_CLAUDE="พบแอปแล้ว / app found — ใช้แท็บ Code ไม่ต้องลง CLI / use the Code tab, CLI not required"
  ok "$NOTE_CLAUDE ($VER_CLAUDE)"
else
  ST_CLAUDE="❌"
  VER_CLAUDE="ไม่พบแอป / app not found"
  NOTE_CLAUDE="ยังไม่พบ Claude.app — ติดตั้งแอป Desktop จาก https://code.claude.com/docs/en/desktop-quickstart ไม่ต้องลงคำสั่ง claude ใน Terminal"
  warn "$NOTE_CLAUDE"
fi

# Optional terminal CLI. Off by default for Desktop-app students.
# Enable only with:  SETUP_INSTALL_CLI=1 bash setup.sh
if [ "${SETUP_INSTALL_CLI:-0}" = "1" ]; then
  persist_local_bin
  if cmd_exists claude; then
    note "CLI มีอยู่แล้ว / CLI already present: $(claude --version 2>/dev/null | head -n 1)"
  else
    note "SETUP_INSTALL_CLI=1 — กำลังติดตั้ง CLI ทางการ / installing official CLI"
    if curl -fsSL "$CLAUDE_INSTALL" | bash; then
      persist_local_bin
      hash -r 2>/dev/null
      if cmd_exists claude; then
        ok "ติดตั้ง CLI แล้ว / CLI installed: $(claude --version 2>/dev/null | head -n 1)"
      else
        warn "ติดตั้ง CLI แล้วแต่ยังหาคำสั่ง claude ไม่เจอใน PATH / CLI installed but not on PATH"
      fi
    else
      warn "ติดตั้ง CLI ไม่สำเร็จ / CLI install failed — ดู https://code.claude.com/docs"
    fi
  fi
elif cmd_exists claude; then
  note "พบคำสั่ง claude ใน Terminal ด้วย (ทางเลือก) / optional CLI also present: $(claude --version 2>/dev/null | head -n 1)"
else
  note "ข้าม CLI ใน Terminal / skipping terminal CLI — ไม่จำเป็นถ้าใช้แอป Claude Desktop แท็บ Code / not required for the Desktop Code tab"
fi


# ============================================================
# 5. HyperFrames skills
# ============================================================
step "6/7 HyperFrames skills"
if ! cmd_exists npx; then
  NOTE_SKILLS="ข้าม เพราะยังไม่มี npx (ต้องมี Node.js ก่อน) / skipped — npx needs Node.js first"
  warn "$NOTE_SKILLS"
else
  note "ติดตั้งชุดหลัก / installing core skills: npx hyperframes skills update"
  # --yes กันคำถาม "Ok to proceed? (y)" ของ npx ไม่ให้ค้าง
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

# ============================================================
# 7. hyperframes doctor
# ============================================================
step "7/7 npx hyperframes doctor"
if ! cmd_exists npx; then
  NOTE_DOCTOR="ข้าม เพราะยังไม่มี npx (ต้องมี Node.js ก่อน) / skipped — npx needs Node.js first"
  warn "$NOTE_DOCTOR"
else
  note "กำลังรัน / running: npx hyperframes doctor"
  note "ตัวที่ต้องผ่าน / required: Node.js 22.19+, FFmpeg/FFprobe, Chrome headless"
  doctor_log="$(mktemp -t hf-doctor.XXXXXX)"
  if npx --yes hyperframes doctor 2>&1 | tee "$doctor_log"; then
    doctor_ok=0
  else
    doctor_ok=1
  fi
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
  rm -f "$doctor_log"
  : "$doctor_ok"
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
printf '%-4s %-18s %s\n' "$ST_BREW" "Homebrew" "$VER_BREW"
printf '%-4s %-18s %s\n' "$ST_NODE" "Node.js" "$VER_NODE"
printf '%-4s %-18s %s\n' "$ST_FFMPEG" "FFmpeg" "$VER_FFMPEG"
printf '%-4s %-18s %s\n' "$ST_CLAUDE" "Claude Desktop" "$VER_CLAUDE"
printf '%-4s %-18s %s\n' "$ST_SKILLS" "HyperFrames skills" "$VER_SKILLS"
printf '%-4s %-18s %s\n' "$ST_WHISPER" "whisper-cpp" "$VER_WHISPER"
printf '%-4s %-18s %s\n' "$ST_DOCTOR" "hyperframes doctor" "$VER_DOCTOR"
printf '%s\n' "--------------------------------------------------"

if [ -n "$NOTE_BREW" ]; then note "Homebrew: $NOTE_BREW"; fi
if [ -n "$NOTE_NODE" ]; then note "Node.js: $NOTE_NODE"; fi
if [ -n "$NOTE_FFMPEG" ]; then note "FFmpeg: $NOTE_FFMPEG"; fi
if [ -n "$NOTE_CLAUDE" ]; then note "Claude Desktop: $NOTE_CLAUDE"; fi
if [ -n "$NOTE_SKILLS" ]; then note "HyperFrames skills: $NOTE_SKILLS"; fi
if [ -n "$NOTE_WHISPER" ]; then note "whisper-cpp: $NOTE_WHISPER"; fi
if [ -n "$NOTE_DOCTOR" ]; then note "doctor: $NOTE_DOCTOR"; fi

info ""
info "ขั้นถัดไป / Next:"
info "  1. ออกจากแอป Claude ให้หมด แล้วเปิดใหม่ (Cmd+Q แล้วเปิดอีกครั้ง)"
info "     Quit Claude Desktop completely, then reopen it."
info "  2. เปิดแท็บ Code เลือกโฟลเดอร์งาน แล้วพิมพ์ / ดูว่ามี /hyperframes"
info "     Open the Code tab, pick your folder, type / and look for /hyperframes."
info "  3. ลองส่ง / Try:"
info "       /hyperframes ช่วยบอกหน่อยว่าตอนนี้มี skill ของ HyperFrames อะไรบ้าง"
info ""

if [ "$ST_BREW" = "✅" ] && [ "$ST_NODE" = "✅" ] && [ "$ST_FFMPEG" = "✅" ] && [ "$ST_WHISPER" = "✅" ] && [ "$ST_CLAUDE" = "✅" ] && [ "$ST_SKILLS" = "✅" ] && [ "$ST_DOCTOR" = "✅" ]; then
  ok "ครบทุกตัวแล้ว / All tools are ready."
  exit 0
fi

warn "ยังมีบางตัวที่ไม่พร้อม — ดูตารางด้านบน หรือลงเองทีละตัวในหน้าบทเรียน"
warn "Some tools are not ready — see the table above, or follow the manual steps:"
info "  https://schwatkho.github.io/edit-vdo-with-ai/#setup"
exit 1
