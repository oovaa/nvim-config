#!/usr/bin/env bash
# Bootstrap this Neovim config on a fresh machine.
#
#   ./setup.sh           # full setup (may sudo for system packages)
#   ./setup.sh --check   # report what's missing, change nothing
#
# Env overrides: REPO_URL, NVIM_CONFIG_DIR, NO_SUDO=1
set -euo pipefail

REPO_URL="${REPO_URL:-https://github.com/oovaa/nvim-config.git}"
NVIM_CONFIG_DIR="${NVIM_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/nvim}"
CHECK_ONLY=0
[[ "${1:-}" == "--check" ]] && CHECK_ONLY=1

# --- colors ---------------------------------------------------------------
if [[ -t 1 ]] && command -v tput &>/dev/null; then
  BOLD="$(tput bold)"; DIM="$(tput dim 2>/dev/null || true)"
  GREEN="$(tput setaf 2)"; YELLOW="$(tput setaf 3)"
  RED="$(tput setaf 1)"; CYAN="$(tput setaf 6)"; RESET="$(tput sgr0)"
else
  BOLD=""; DIM=""; GREEN=""; YELLOW=""; RED=""; CYAN=""; RESET=""
fi

step() { echo -e "\n${BOLD}${CYAN}==>${RESET}${BOLD} $*${RESET}"; }
info() { echo -e "${DIM}-->${RESET} $*"; }
ok()   { echo -e "${GREEN}  [ok]${RESET} $*"; }
warn() { echo -e "${YELLOW}  [warn]${RESET} $*"; }
fail() { echo -e "${RED}  [missing]${RESET} $*"; MISSING+=("$*"); }

have() { command -v "$1" &>/dev/null; }
MISSING=()

need() { # need <binary> <label> [install-hint]
  if have "$1"; then ok "$2 ($1 $(command -v "$1"))"; else fail "$2${3:+ — $3}"; fi
}

# --- detect package manager -----------------------------------------------
PM=""; SUDO=""
[[ "${NO_SUDO:-}" != "1" ]] && { have sudo && SUDO="sudo" || SUDO=""; }
if have brew; then PM="brew"
elif have apt-get; then PM="apt"
elif have dnf; then PM="dnf"
elif have pacman; then PM="pacman"
fi

pm_install() { # pm_install <packages...>
  (( CHECK_ONLY )) && { info "would install: $* (check mode, skipping)"; return; }
  case "$PM" in
    brew)   brew install "$@" ;;
    apt)    $SUDO apt-get update -qq && $SUDO apt-get install -y "$@" ;;
    dnf)    $SUDO dnf install -y "$@" ;;
    pacman) $SUDO pacman -S --noconfirm --needed "$@" ;;
    *)      warn "no package manager found — install manually: $*"; return 1 ;;
  esac
}

echo -e "${BOLD}Neovim config bootstrap${RESET}  ${DIM}(--check to audit only)${RESET}"
info "target dir : $NVIM_CONFIG_DIR"
info "repo       : $REPO_URL"
info "pkg manager: ${PM:-none}"

# --- 1. system tools -------------------------------------------------------
step "1/7  System tools"
need git "git" "required to clone + update plugins"
need rg "ripgrep" "snacks grep, grug-far"
need fd "fd" "snacks picker speed"
need make "make" "LuaSnip jsregexp build"
need gcc "C compiler" "tree-sitter CLI builds parsers"
need curl "curl" "downloads"
need unzip "unzip" "Mason packages"
need node "node" "jsonls/vtsls LSPs, biome/prettier"
need nvim "neovim >= 0.12" "see README install recipes"
need tree-sitter "tree-sitter CLI" "builds every nvim-treesitter parser (brew install tree-sitter)"

if (( ! CHECK_ONLY )) && (( ${#MISSING[@]} > 0 )); then
  # Install ONLY what's missing (binary -> package name mapping).
  pkgs=()
  for b in "${MISSING[@]}"; do
    case "$b" in
      fd) if [[ "$PM" == apt || "$PM" == dnf ]]; then pkgs+=(fd-find); else pkgs+=(fd); fi ;;
      rg) if [[ "$PM" == apt || "$PM" == dnf ]]; then pkgs+=(ripgrep); else pkgs+=(ripgrep); fi ;;
      node) if [[ "$PM" == apt ]]; then pkgs+=(nodejs); elif [[ "$PM" == dnf ]]; then pkgs+=(nodejs); else pkgs+=(node); fi ;;
      nvim) pkgs+=(neovim) ;;
      # binary is `tree-sitter`; apt/dnf/pacman ship it as tree-sitter-cli.
      tree-sitter) if [[ "$PM" == apt || "$PM" == dnf || "$PM" == pacman ]]; then pkgs+=(tree-sitter-cli); else pkgs+=(tree-sitter); fi ;;
      *) pkgs+=("$b") ;;
    esac
  done
  if [[ " ${pkgs[*]} " == *" python3 "* && "$PM" != brew ]]; then pkgs+=(python3-pip); fi
  case "$PM" in
    brew|apt|dnf|pacman) pm_install "${pkgs[@]}" || true ;;
    *) warn "install the missing tools by hand, then re-run" ;;
  esac
fi

# nvim 0.12-only options in lua/config/options.lua error on older versions,
# so refuse to sync plugins / claim success on an unsupported nvim.
nvim_version_ok() {
  local v major minor
  v=$(nvim --version 2>/dev/null | head -1 | sed -n 's/.*NVIM v\([0-9][0-9.]*\).*/\1/p')
  [[ -n "$v" ]] || return 1
  IFS=. read -r major minor _ <<<"$v"
  (( major > 0 || (major == 0 && minor >= 12) ))
}
if have nvim && ! nvim_version_ok; then
  warn "nvim $(nvim --version | head -1) is older than 0.12 — see README install recipes"
  if (( CHECK_ONLY )); then MISSING+=("nvim>=0.12"); fi
  if (( ! CHECK_ONLY )); then
    echo -e "${RED}Setup aborted: Neovim >= 0.12 is required (see README).${RESET}"
    exit 1
  fi
fi

# --- 2. runtimes -----------------------------------------------------------
step "2/7  Runtimes (bun, node, python)"
if have bun; then ok "bun $(bun --version)"; else
  fail "bun — JS/TS tooling (mason bun-backed installs, runner)"
  if (( ! CHECK_ONLY )); then
    info "installing bun…"
    curl -fsSL https://bun.sh/install | bash
    export PATH="$HOME/.bun/bin:$PATH"
    have bun && ok "bun $(bun --version)" || warn "bun install needs new shell (PATH); re-run script after"
  fi
fi
need python3 "python3" "molten, neotest-python"

if have python3 && ! python3 -c "import pynvim" &>/dev/null; then
  fail "pynvim python module"
  if (( ! CHECK_ONLY )); then
    # uv replaces `pip install --user` (PEP 668 blocks that on externally-managed
    # pythons); --user keeps the old no-sudo semantics, --break-system-packages
    # is uv's PEP 668 bypass.
    if ! have uv; then
      info "installing uv…"
      curl -LsSf https://astral.sh/uv/install.sh | sh
      export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
    fi
    info "uv pip install pynvim jupyter ipykernel…"
    uv pip install --user --break-system-packages pynvim jupyter ipykernel
    python3 -c "import pynvim" &>/dev/null && ok "pynvim installed" || warn "pynvim install failed"
  fi
else
  have python3 && ok "pynvim python module"
fi

# pip bootstrap for python tooling (debugpy is NOT Mason-built — the DAP
# adapter is installed manually, see lua/plugins/lsp.lua trap 4).
if have python3 && ! python3 -m pip --version &>/dev/null; then
  fail "python3 pip — uv/pynvim tooling (debugpy adapter is manual, not Mason)"
  if (( ! CHECK_ONLY )); then
    case "$PM" in
      apt) pm_install python3-pip python3-venv || true ;;
      dnf) pm_install python3-pip || true ;;
      brew) brew install python3 && ok "python3 (brew, ships pip)" || true ;;
      pacman) pm_install python-pip || true ;;
      *) warn "install pip for python3 by hand, then re-run" ;;
    esac
    python3 -m pip --version &>/dev/null && ok "pip available" || warn "still no pip — uv python installs will fail (DAP uses the manually installed debugpy-adapter)"
  fi
else
  have python3 && ok "pip python module"
fi

# --- 3. language servers outside Mason -------------------------------------
step "3/7  Manual LSPs (python LSP ladder)"
info "vtsls is Mason-managed (vtsls in ensure_installed) — installed by Mason on first interactive launch"
if have ty || have pyrefly || have pyright-langserver; then ok "python LSP on PATH (ty/pyrefly/pyright-langserver ladder)"
else
  fail "python LSP — none of ty/pyrefly/pyright-langserver (ladder, Mason does not manage)"
  if (( ! CHECK_ONLY )); then
    if [[ "$PM" == "brew" ]]; then brew install pyrefly && ok "pyrefly installed" || true
    else warn "install via Homebrew: brew install pyrefly"; fi
  fi
fi
# Go, Rust, Java, C/C++: mostly mason-managed (gopls, jdtls, clangd, codelldb) —
# see lazy.nvim deferred ensure_installed. The bits mason cannot/should not do:
if have rustup; then
  if rustup component list --installed 2>/dev/null | grep -q 'rust-analyzer'; then ok "rust-analyzer (rustup)"; else warn "rust-analyzer missing — rustup component add rust-analyzer clippy rustfmt"; fi
else
  warn "rustup missing — Rust needs it: https://rustup.rs"
fi
if have go; then ok "go $(go version 2>/dev/null | awk '{print $3}')"; else warn "go missing — https://go.dev/dl (gopls/delve are mason-managed once go is installed)"; fi
if have java; then ok "java $(java -version 2>&1 | awk -F'"' 'NR==1{print $2}') (jdtls wants JDK 21+)"; else warn "java missing — jdtls needs JDK 21+"; fi
if have cmake; then ok "cmake $(cmake --version | awk 'NR==1{print $3}')"; else warn "cmake missing — useful for compile_commands.json (C/C++ clangd)"; fi

# XML formatter (used by conform for .xml files)
if have xmlformat; then ok "xmlformat (XML formatter)"
else
  fail "xmlformat — XML formatter for conform (xmlformatter; manual <leader>ff only, autoformat off for xml)"
  if (( ! CHECK_ONLY )); then
    if have uv; then
      uv tool install xmlformatter && ok "xmlformat installed" || warn "xmlformatter install failed"
      export PATH="$HOME/.local/bin:$PATH"
    else
      warn "install uv, then: uv tool install xmlformatter"
    fi
  fi
fi

# --- 4. config repo --------------------------------------------------------
step "4/7  Config repo"
if [[ -f "$NVIM_CONFIG_DIR/init.lua" && "$NVIM_CONFIG_DIR" -ef "$(pwd)" ]]; then
  ok "running from the config dir itself — nothing to clone"
elif [[ -d "$NVIM_CONFIG_DIR/.git" ]]; then
  info "updating existing checkout…"
  (( CHECK_ONLY )) || git -C "$NVIM_CONFIG_DIR" pull --ff-only
  ok "config up to date"
elif [[ -e "$NVIM_CONFIG_DIR" ]]; then
  warn "$NVIM_CONFIG_DIR exists but is not this repo — backing up to ${NVIM_CONFIG_DIR}.bak"
  (( CHECK_ONLY )) || mv "$NVIM_CONFIG_DIR" "${NVIM_CONFIG_DIR}.bak"
  (( CHECK_ONLY )) || git clone "$REPO_URL" "$NVIM_CONFIG_DIR"
else
  (( CHECK_ONLY )) || git clone "$REPO_URL" "$NVIM_CONFIG_DIR"
  ok "cloned to $NVIM_CONFIG_DIR"
fi

# --- 5. plugins ------------------------------------------------------------
step "5/7  Plugins (lazy.nvim sync)"
if have nvim; then
  if (( CHECK_ONLY )); then info "would run: nvim --headless '+Lazy! sync' +qa"
  else
    info "installing/updating plugins (watch progress below)…"
    nvim --headless "+Lazy! sync" +qa
    ok "plugins synced"
  fi
else
  warn "skipping — nvim not installed"
fi

# --- 6. verify -------------------------------------------------------------
step "6/7  Verify"
if have nvim && (( ! CHECK_ONLY )); then
  info "health check:"
  nvim --headless -c 'checkhealth config' -c 'qa!' 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -E '^(OK|WARNING|ERROR)|- (OK|WARNING|ERROR)' | head -12 || true
  info "test suites:"
  verify_failed=0
  for f in tests/test_*.lua; do
    t=${f#tests/}; t=${t%.lua}
    log=$(mktemp)
    status=0
    nvim --headless -c "lua require(\"plenary.busted\").run(\"tests/$t.lua\")" -c 'qa!' >"$log" 2>&1 || status=$?
    clean=$(sed 's/\x1b\[[0-9;]*m//g' "$log")
    res=$(printf '%s\n' "$clean" | grep -E '^(Success|Failed)' | tr '\n' ' ' || true)
    echo "  $t: $res"
    # Mirror CI's strict gate: exit status, a real Success summary, no Failed/
    # Errors count and no runtime traceback. "Setup complete" must be honest.
    if (( status != 0 )) || ! printf '%s' "$res" | grep -qE 'Success:[[:space:]]*[0-9]'; then
      warn "$t failed to load or produced no results (exit $status)"; cat "$log"; verify_failed=1
    elif printf '%s\n' "$clean" | grep -qE 'Failed *:.*[1-9]|Errors *:.*[1-9]|vim\.schedule callback:|stack traceback:|Error in command line:'; then
      warn "$t failed or produced a traceback"; cat "$log"; verify_failed=1
    fi
    rm -f "$log"
  done
  if (( verify_failed )); then
    echo -e "${RED}Verification failed — setup incomplete.${RESET}"
    exit 1
  fi
else
  info "skipped (check mode or no nvim)"
fi

# --- 7. fonts --------------------------------------------------------------
step "7/7  Manual reminders"
warn "Nerd Font required (vim.g.have_nerd_font = true) — https://www.nerdfonts.com"
warn "kitty terminal for image rendering (image.nvim kitty backend)"
warn "jupytext needed for molten notebooks: pip install jupytext (or uv pip install --user jupytext)"
warn "clipboard: install xclip (X11) or wl-clipboard (Wayland) for system clipboard sync"
warn "rust: rustup component add rust-analyzer clippy rustfmt (mason RA mismatches your toolchain)"
warn "java: jdtls wants JDK 21+ (brew install temurin@21 or apt install openjdk-21-jdk)"
warn "c/cpp: generate compile_commands.json (cmake -DCMAKE_EXPORT_COMPILE_COMMANDS=ON, or bear -- make) and symlink to project root"
warn "go: golangci-lint is Mason-managed (no go install needed); .golangci.yml optional — lint runs defaults without one"
warn "sql: sqruff config lives at ~/.config/nvim/sqruff.toml and is passed with --config — no per-project .sqruff needed; DB-aware completion needs .sqls.yml (see sqls docs)"
warn "jdtls: mason downloads often 403 — install manually from https://open-vsx.org/api/redhat/java/latest (extract server/ into mason/packages/jdtls, equinox launcher), see README Language tooling"

echo
if (( ${#MISSING[@]} > 0 )) && (( CHECK_ONLY )); then
  echo -e "${YELLOW}Missing tools: ${MISSING[*]}${RESET} — run without --check to install."
elif (( CHECK_ONLY )); then
  echo -e "${GREEN}All checks passed.${RESET}"
else
  echo -e "${GREEN}Setup complete.${RESET} Open ${DIM}nvim${RESET}, run ${DIM}:checkhealth config${RESET} and ${DIM}:Lazy${RESET}."
fi
