#!/bin/bash
set -euo pipefail

# ============================================================================
# Tools Installer
# Installs Tools (CLI tool skills) to ~/.claude/tools
# ============================================================================

# --- Colors (Rich-inspired palette) ---
readonly CYAN='\033[0;36m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[0;33m'
readonly RED='\033[0;31m'
readonly DIM='\033[2m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'

# --- Configuration ---
readonly REPO_URL="https://github.com/daviguides/tools.git"
readonly TMP_DIR="/tmp/tools-$$"
readonly CLAUDE_DIR="$HOME/.claude"
readonly TARGET_DIR="$CLAUDE_DIR/tools"
readonly SOURCE_SUBDIR="tools"

# --- Marketplace Configuration ---
readonly MARKETPLACE_URL="https://github.com/daviguides/claude-marketplace.git"
readonly PLUGIN_IDENTIFIER="tools@daviguides"

# --- Box width (53 chars between borders) ---
readonly W=53

# --- UI Helpers ---
box_top() {
  printf "${CYAN}╭"
  printf '─%.0s' $(seq 1 $W)
  printf "╮${NC}\n"
}

box_bottom() {
  printf "${CYAN}╰"
  printf '─%.0s' $(seq 1 $W)
  printf "╯${NC}\n"
}

box_empty() {
  printf "${CYAN}│${NC}%${W}s${CYAN}│${NC}\n" ""
}

box_separator() {
  printf "${CYAN}│${DIM}"
  printf '─%.0s' $(seq 1 $W)
  printf "${NC}${CYAN}│${NC}\n"
}

box_text() {
  local text="$1"
  local len=${#text}
  local pad=$((W - 2 - len))
  printf "${CYAN}│${NC}  %s%${pad}s${CYAN}│${NC}\n" "$text" ""
}

status_line() {
  local icon="$1"
  local color="$2"
  local text="$3"
  local len=${#text}
  local pad=$((W - 4 - len))
  printf "${CYAN}│${NC}  ${color}%s${NC} %s%${pad}s${CYAN}│${NC}\n" "$icon" "$text" ""
}

status_ok() { status_line "✓" "$GREEN" "$1"; }
status_warn() { status_line "⚠" "$YELLOW" "$1"; }
status_error() { status_line "✗" "$RED" "$1"; }
status_info() { status_line "→" "$DIM" "$1"; }

spinner() {
  local pid=$1
  local msg="$2"
  local len=${#msg}
  local pad=$((W - 4 - len))
  local spin='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
  local i=0
  while kill -0 "$pid" 2>/dev/null; do
    printf "\r${CYAN}│${NC}  ${CYAN}%s${NC} %s%${pad}s${CYAN}│${NC}" "${spin:i++%10:1}" "$msg" ""
    sleep 0.1
  done
  printf "\r%*s\r" 60 ""
}

# --- Cleanup ---
cleanup() {
  if [ -d "$TMP_DIR" ]; then
    status_info "Cleaning up..."
    rm -rf "$TMP_DIR"
  fi
  box_bottom
  printf "\n"
}
trap cleanup EXIT

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
  printf "\n"
  box_top
  box_empty
  printf "${CYAN}│${NC}   ${BOLD}T O O L S${NC}   CLI tool skills                       ${CYAN}│${NC}\n"
  printf "${CYAN}│${NC}                for Claude Code (v0.3.2)             ${CYAN}│${NC}\n"
  box_empty
  box_separator
}

check_dependencies() {
  if ! command -v git >/dev/null 2>&1; then
    status_error "git is not installed"
    printf "       Install: https://git-scm.com/downloads\n"
    exit 1
  fi
}

clone_repository() {
  git clone --quiet "$REPO_URL" "$TMP_DIR" 2>/dev/null &
  local pid=$!
  spinner $pid "Cloning repository..."
  wait $pid || {
    status_error "Failed to clone repository"
    exit 1
  }
  status_ok "Repository cloned"
}

validate_source_structure() {
  local src_subdir="$TMP_DIR/$SOURCE_SUBDIR"

  if [ ! -d "$src_subdir" ]; then
    status_error "Expected subfolder not found: $src_subdir"
    exit 1
  fi
}

copy_files() {
  local src_subdir="$TMP_DIR/$SOURCE_SUBDIR"

  mkdir -p "$TARGET_DIR"

  if command -v rsync >/dev/null 2>&1; then
    rsync -a "$src_subdir"/ "$TARGET_DIR"/
  else
    ( set -f; cp -R "$src_subdir"/. "$TARGET_DIR"/ )
  fi
}

install() {
  [ -d "$CLAUDE_DIR" ] || mkdir -p "$CLAUDE_DIR"
  [ -d "$TARGET_DIR" ] && rm -rf "$TARGET_DIR"

  copy_files &
  local pid=$!
  spinner $pid "Installing to ~/.claude/tools..."
  wait $pid

  status_ok "Tools installed to ~/.claude/tools"
}

check_claude_cli() {
  if ! command -v claude >/dev/null 2>&1; then
    status_warn "Claude CLI not found, skipping marketplace"
    return 1
  fi
  return 0
}

setup_marketplace() {
  if ! command -v claude >/dev/null 2>&1; then
    status_warn "Claude CLI not found, skipping marketplace"
    return 0
  fi

  local marketplace="${PLUGIN_IDENTIFIER#*@}"
  local pid

  # `marketplace add` is a no-op when the marketplace exists and leaves its
  # clone at the old commit, so always refresh it afterwards.
  claude plugin marketplace add "$MARKETPLACE_URL" >/dev/null 2>&1 || true
  claude plugin marketplace update "$marketplace" >/dev/null 2>&1 &
  pid=$!
  spinner $pid "Refreshing marketplace..."
  if ! wait $pid; then
    status_error "Marketplace refresh failed: $marketplace"
    exit 1
  fi
  status_ok "Marketplace refreshed: $marketplace"

  # `plugin install` is a no-op when the plugin is already installed; only
  # `plugin update` moves the cache to the released version.
  local action="install"
  if claude plugin list 2>/dev/null | grep -qF "$PLUGIN_IDENTIFIER"; then
    action="update"
  fi
  claude plugin "$action" "$PLUGIN_IDENTIFIER" >/dev/null 2>&1 &
  pid=$!
  spinner $pid "Running plugin $action..."
  if ! wait $pid; then
    status_error "Plugin $action failed: $PLUGIN_IDENTIFIER"
    exit 1
  fi

  verify_plugin_cache
}

verify_plugin_cache() {
  # The released source is the fresh clone in $TMP_DIR: the installed
  # version and commit must match it, or the cache is stale.
  local expected_version expected_sha report
  expected_version=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['version'])" "$TMP_DIR/.claude-plugin/plugin.json")
  expected_sha=$(git -C "$TMP_DIR" rev-parse HEAD)
  if ! report=$(python3 - "$CLAUDE_DIR/plugins/installed_plugins.json" "$PLUGIN_IDENTIFIER" "$expected_version" "$expected_sha" <<'PY'
import json, sys
path, plugin_id, version, sha = sys.argv[1:5]
entries = json.load(open(path)).get("plugins", {}).get(plugin_id, [])
if not entries:
    print(f"not installed: {plugin_id}")
    sys.exit(1)
entry = entries[0]
problems = []
if entry.get("version") != version:
    problems.append(f"version {entry.get('version')} != {version}")
if entry.get("gitCommitSha") and entry.get("gitCommitSha") != sha:
    problems.append(f"sha {entry.get('gitCommitSha', '')[:7]} != {sha[:7]}")
print("; ".join(problems) or f"{version} @ {sha[:7]}")
sys.exit(1 if problems else 0)
PY
  ); then
    status_error "Plugin cache is stale: $report"
    exit 1
  fi
  status_ok "Plugin cache verified: $report"
}

box_title() {
  printf "${CYAN}│${NC}  ${GREEN}${BOLD}Installation Complete${NC}                              ${CYAN}│${NC}\n"
}

box_heading() {
  printf "${CYAN}│${NC}  ${BOLD}Next Steps${NC}                                         ${CYAN}│${NC}\n"
}

print_next_steps() {
  box_empty
  box_separator
  box_title "Installation Complete"
  box_separator
  box_empty
  box_heading "Next Steps"
  box_text "/tools:zen-review usage   How zen-review works"
  box_text "/tools:zen-review run     Review + AI lens"
  box_text "/tools:zen-review pr <N>  Colleague PR end to end"
  box_empty
}

# ============================================================================
# Main
# ============================================================================

main() {
  print_header
  check_dependencies
  clone_repository
  validate_source_structure
  install
  setup_marketplace
  print_next_steps
}

# Entry point
main
