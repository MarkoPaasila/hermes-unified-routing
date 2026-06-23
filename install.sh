#!/usr/bin/env bash
# Apply the Hermes core patch for Unified Routing hooks.
#
# Usage:
#   ./install.sh
#   ./install.sh --hermes-src /path/to/hermes-agent
#   ~/.hermes/plugins/unified-routing/install.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

HERMES_HOME="${HERMES_HOME:-$HOME/.hermes}"
PLUGIN_DIR="${PLUGIN_DIR:-}"
HERMES_SRC="${HERMES_SRC:-}"
PATCH_FILE=""
REPAIR=0

usage() {
    cat <<EOF
Usage: install.sh [OPTIONS]

Apply the Hermes unified routing core patch.

Options:
  --plugin-dir PATH   Installed plugin directory (default: script dir)
  --hermes-src PATH   Hermes git checkout to patch (default: auto-detect)
  --repair            Reset conflicted core files to git HEAD, then re-apply patch
  --help              Show this help

Environment:
  HERMES_HOME         Hermes data directory (default: ~/.hermes)
  HERMES_SRC          Hermes git checkout (overrides auto-detect)
  PLUGIN_DIR          Installed plugin directory (overrides default)
EOF
}

log_info() { printf '==> %s\n' "$*"; }
log_warn() { printf 'warning: %s\n' "$*" >&2; }
log_error() { printf 'error: %s\n' "$*" >&2; }

while [[ $# -gt 0 ]]; do
    case "$1" in
        --plugin-dir)
            PLUGIN_DIR="$2"
            PATCH_FILE="$PLUGIN_DIR/patches/hermes-unified-routing.patch"
            shift 2
            ;;
        --hermes-src)
            HERMES_SRC="$2"
            shift 2
            ;;
        --repair)
            REPAIR=1
            shift
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            log_error "unknown option: $1"
            usage >&2
            exit 1
            ;;
    esac
done

resolve_plugin_dir() {
    if [[ -n "$PLUGIN_DIR" ]]; then
        printf '%s' "$PLUGIN_DIR"
        return
    fi
    local candidate
    for candidate in \
        "$SCRIPT_DIR" \
        "$HERMES_HOME/hermes-agent/plugins/unified-routing" \
        "$HERMES_HOME/plugins/unified-routing"; do
        if [[ -f "$candidate/patches/hermes-unified-routing.patch" ]]; then
            printf '%s' "$candidate"
            return
        fi
    done
    printf '%s' "$SCRIPT_DIR"
}

PLUGIN_DIR="$(resolve_plugin_dir)"
PATCH_FILE="$PLUGIN_DIR/patches/hermes-unified-routing.patch"

if [[ ! -f "$PATCH_FILE" ]]; then
    log_error "patch not found: $PATCH_FILE"
    exit 1
fi

resolve_hermes_src() {
    if [[ -n "$HERMES_SRC" ]]; then
        printf '%s' "$HERMES_SRC"
        return
    fi
    local candidate hermes_bin venv_root
    if hermes_bin="$(command -v hermes 2>/dev/null)"; then
        venv_root="$(readlink -f "$hermes_bin" 2>/dev/null || printf '%s' "$hermes_bin")"
        venv_root="$(dirname "$(dirname "$venv_root")")"
        candidate="$venv_root"
        if [[ -d "$candidate/.git" ]]; then
            printf '%s' "$candidate"
            return
        fi
    fi
    for candidate in \
        "$HERMES_HOME/hermes-agent" \
        "/usr/local/lib/hermes-agent" \
        "$(dirname "$SCRIPT_DIR")/hermes-agent"; do
        if [[ -d "$candidate/.git" ]]; then
            printf '%s' "$candidate"
            return
        fi
    done
}

HERMES_SRC="$(resolve_hermes_src)"

if [[ -z "$HERMES_SRC" || ! -d "$HERMES_SRC/.git" ]]; then
    log_error "could not find a Hermes git checkout to patch"
    exit 1
fi

CORE_PATCH_PATHS=(
    cli.py
    gateway/run.py
    hermes_cli/cli_agent_setup_mixin.py
    hermes_cli/plugins.py
    hermes_cli/route_resolution.py
    agent/auxiliary_client.py
    tools/delegate_tool.py
    hermes_cli/oneshot.py
    tui_gateway/server.py
)

core_include_args() {
    CORE_INCLUDE_ARGS=()
    local path
    for path in "${CORE_PATCH_PATHS[@]}"; do
        CORE_INCLUDE_ARGS+=(--include="$path")
    done
}

core_has_conflict_markers() {
    local src="$1"
    local path
    for path in "${CORE_PATCH_PATHS[@]}"; do
        if [[ -f "$src/$path" ]] && grep -q '^<<<<<<< ' "$src/$path"; then
            return 0
        fi
    done
    return 1
}

core_conflict_files() {
    local src="$1"
    local path
    for path in "${CORE_PATCH_PATHS[@]}"; do
        if [[ -f "$src/$path" ]] && grep -q '^<<<<<<< ' "$src/$path"; then
            printf '%s\n' "$path"
        fi
    done
}

reset_core_patch_files() {
    local src="$1"
    local path
    local failed=0
    git -C "$src" reset HEAD -- "${CORE_PATCH_PATHS[@]}" 2>/dev/null || true
    for path in "${CORE_PATCH_PATHS[@]}"; do
        if git -C "$src" checkout HEAD -- "$path" 2>/dev/null; then
            continue
        fi
        if git -C "$src" restore --source=HEAD --staged --worktree "$path" 2>/dev/null; then
            continue
        fi
        if [[ "$path" == "hermes_cli/route_resolution.py" ]]; then
            rm -f "$src/$path"
            continue
        fi
        if git -C "$src" show "HEAD:$path" >"$src/$path" 2>/dev/null; then
            continue
        fi
        log_error "could not reset $path to git HEAD"
        failed=1
    done
    [[ "$failed" -eq 0 ]] && ! core_has_conflict_markers "$src"
}

verify_middleware_compat() {
    local src="$1"
    local plugins="$src/hermes_cli/plugins.py"
    local middleware="$src/hermes_cli/middleware.py"
    [[ -f "$plugins" ]] || return 0
    [[ -f "$middleware" ]] || return 0
    grep -q 'self._middleware:' "$plugins"
}

patch_is_applied() {
    local src="$1"
    local plugins="$src/hermes_cli/plugins.py"
    local resolution="$src/hermes_cli/route_resolution.py"
    local aux="$src/agent/auxiliary_client.py"

    [[ -f "$plugins" && -f "$resolution" && -f "$aux" ]] || return 1
    core_has_conflict_markers "$src" && return 1
    grep -q 'def resolve_effective_route' "$resolution" \
        && grep -q 'def register_route_selector' "$plugins" \
        && grep -q 'def apply_plugin_route_selector' "$plugins" \
        && grep -q '_apply_plugin_route_for_auxiliary' "$aux" \
        && grep -q 'apply_plugin_route_selector' "$src/hermes_cli/cli_agent_setup_mixin.py" \
        && grep -q 'apply_plugin_route_selector' "$src/gateway/run.py"
}

apply_patch() {
    local patch="$1"
    local src="$2"
    core_include_args

    if [[ "$REPAIR" -eq 1 ]] || core_has_conflict_markers "$src"; then
        log_info "resetting core files to git HEAD before re-applying patch"
        reset_core_patch_files "$src" || return 1
    fi

    if patch_is_applied "$src"; then
        PATCH_STATUS="already present"
        log_info "Hermes unified routing extension already present — skipping patch"
        return 0
    fi

    if git -C "$src" apply --check "${CORE_INCLUDE_ARGS[@]}" "$patch" 2>/dev/null; then
        git -C "$src" apply "${CORE_INCLUDE_ARGS[@]}" "$patch"
        verify_core_patch "$src" && return 0
        reset_core_patch_files "$src"
        return 1
    fi

    if git -C "$src" apply -R --check "${CORE_INCLUDE_ARGS[@]}" "$patch" 2>/dev/null; then
        PATCH_STATUS="already present"
        return 0
    fi

    log_warn "trying 3-way merge"
    if git -C "$src" apply --3way "${CORE_INCLUDE_ARGS[@]}" "$patch" && verify_core_patch "$src"; then
        PATCH_STATUS="applied"
        return 0
    fi
    reset_core_patch_files "$src" || true
    return 1
}

verify_core_patch() {
    local src="$1"
    if core_has_conflict_markers "$src"; then
        log_error "merge conflict markers remain"
        return 1
    fi
    patch_is_applied "$src" || return 1
    verify_middleware_compat "$src" || return 1
}

log_info "plugin directory: $PLUGIN_DIR"
log_info "patch file: $PATCH_FILE"
log_info "hermes source: $HERMES_SRC"

PATCH_STATUS="applied"
apply_patch "$PATCH_FILE" "$HERMES_SRC"

cat <<EOF

Hermes unified routing extension $PATCH_STATUS in: $HERMES_SRC

Next steps:
  hermes plugins enable unified-routing
  hermes restart

Routing plugins (e.g. model-balancer) can register ctx.register_route_selector().
EOF
