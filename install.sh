#!/bin/sh
# FreeInference Quota — universal installer.
#
# Probes the running session (processes first, then session env,
# then installed binaries) and installs the shared core helper
# plus the adapter for your shell/compositor:
#   KDE Plasma   -> plasmoid package (kpackagetool6)
#   Quickshell   -> named profile ~/.config/quickshell/frinquwi
#   Waybar       -> custom module (covers Hyprland, Niri, wlroots bars)
#   GNOME Shell  -> extension ~/.local/share/gnome-shell/extensions/...
#   Noctalia     -> plugin ~/.local/share/noctalia/plugins/kirijin/...
#
# Nothing here overwrites your whole shell config: Waybar gets an
# example snippet file, merged automatically only with
# --apply-waybar (strict-JSON configs only, with backup).
set -eu

SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
CORE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/frinquwi"
QS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/frinquwi"
WB_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
DRY_RUN=0
ONLY=""
APPLY_WAYBAR=0

usage() {
    cat <<EOF
Usage: ./install.sh [--dry-run] [--only kde,quickshell,waybar] [--apply-waybar]

  --dry-run       probe and print planned actions, write nothing
  --only LIST     install only these targets (comma-separated)
  --apply-waybar  also merge the Waybar module into config.json
                  when it parses as strict JSON (backup first)
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --only) shift; ONLY="${1:-}" ;;
        --apply-waybar) APPLY_WAYBAR=1 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

say() { printf '%s\n' "$*"; }

run() {
    if [ "$DRY_RUN" = 1 ]; then
        say "dry-run: $*"
    else
        say "+ $*"
        "$@"
    fi
}

has() { command -v "$1" >/dev/null 2>&1; }

is_running() {
    if has pgrep; then
        pgrep -x "$1" >/dev/null 2>&1
    else
        return 1
    fi
}

want() {
    # $1 = detected flag (0/1), $2 = target name
    if [ -z "$ONLY" ]; then
        [ "$1" = 1 ]
        return
    fi
    case ",$ONLY," in
        *",$2,"*) return 0 ;;
        *) return 1 ;;
    esac
}

# --- bootstrap (curl | sh) ---------------------------------------------
# When piped from https://frinquwi.cache-node.online the script has no
# repo around it. Fetch the tarball (codeload serves main live, unlike
# the raw CDN) and point SCRIPT_DIR at the extraction.
if [ ! -f "$SCRIPT_DIR/contents/code/fetch_quota.py" ]; then
    has curl || { echo "error: curl is required to bootstrap frinquwi" >&2; exit 1; }
    has tar || { echo "error: tar is required to bootstrap frinquwi" >&2; exit 1; }
    BOOTSTRAP_TMP=$(mktemp -d)
    trap 'rm -rf "$BOOTSTRAP_TMP"' 0 INT TERM
    FQ_TARBALL="${FRINQWI_TARBALL:-https://github.com/kirijin/frinquwi/archive/refs/heads/main.tar.gz}"
    say "downloading frinquwi from $FQ_TARBALL"
    curl -fsSL "$FQ_TARBALL" -o "$BOOTSTRAP_TMP/repo.tar.gz"
    tar -xzf "$BOOTSTRAP_TMP/repo.tar.gz" -C "$BOOTSTRAP_TMP"
    SCRIPT_DIR="$BOOTSTRAP_TMP/frinquwi-main"
fi

# --- probe -------------------------------------------------------------
DET_KDE=0; DET_GNOME=0; DET_QS=0; DET_WAYBAR=0; DET_NOCTALIA=0
case "${XDG_CURRENT_DESKTOP:-}" in
    *KDE*) DET_KDE=1 ;;
    *GNOME*) DET_GNOME=1 ;;
esac
[ -n "${KDE_FULL_SESSION:-}" ] && DET_KDE=1
is_running plasmashell && DET_KDE=1
is_running gnome-shell && DET_GNOME=1
{ is_running quickshell || is_running qs; } && DET_QS=1
has quickshell && DET_QS=1
has qs && DET_QS=1
is_running noctalia && DET_NOCTALIA=1
has noctalia && DET_NOCTALIA=1
is_running waybar && DET_WAYBAR=1
has waybar && DET_WAYBAR=1
[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && DET_WAYBAR=1
[ -n "${NIRI_SOCKET:-}" ] && DET_WAYBAR=1

say "== probe =="
say "XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-<unset>}"
[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && say "Hyprland session detected (HYPRLAND_INSTANCE_SIGNATURE set)"
[ -n "${NIRI_SOCKET:-}" ] && say "Niri session detected (NIRI_SOCKET set)"
[ "$DET_KDE" = 1 ] && say "detected: KDE Plasma"
[ "$DET_GNOME" = 1 ] && say "detected: GNOME Shell"
[ "$DET_QS" = 1 ] && say "detected: Quickshell"
[ "$DET_WAYBAR" = 1 ] && say "detected: Waybar target (Hyprland/Niri/wlroots bar)"
[ "$DET_NOCTALIA" = 1 ] && say "detected: Noctalia"
if [ "$DET_KDE" = 0 ] && [ "$DET_GNOME" = 0 ] && [ "$DET_QS" = 0 ] && [ "$DET_WAYBAR" = 0 ] && [ "$DET_NOCTALIA" = 0 ] && [ -z "$ONLY" ]; then
    say "no supported shell detected; core only (use --only <target> to force)"
fi

if ! has python3; then
    echo "error: python3 is required" >&2
    exit 1
fi

# --- shared core -------------------------------------------------------
install_core() {
    run mkdir -p "$CORE_DIR" "${XDG_CONFIG_HOME:-$HOME/.config}/frinquwi" "$HOME/.local/share/icons/hicolor/scalable/apps"
    run cp "$SCRIPT_DIR/contents/code/fetch_quota.py" "$CORE_DIR/fetch_quota.py"
    run cp "$SCRIPT_DIR/assets/frinquwi.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/frinquwi.svg"
    run chmod +x "$CORE_DIR/fetch_quota.py"
    say "core target: $CORE_DIR/fetch_quota.py"
    say "put your key at ~/.config/frinquwi/.env (see README)"
}

# --- KDE Plasma ----------------------------------------------------------
install_kde() {
    if ! has kpackagetool6; then
        say "kpackagetool6 not found; skipping KDE plasmoid"
        return 0
    fi
    if [ "$DRY_RUN" = 1 ]; then
        say "dry-run: kpackagetool6 -t Plasma/Applet --upgrade $SCRIPT_DIR (fallback --install)"
        return 0
    fi
    if ! kpackagetool6 -t Plasma/Applet -u "$SCRIPT_DIR" >/dev/null 2>&1; then
        kpackagetool6 -t Plasma/Applet -i "$SCRIPT_DIR"
    fi
    say "KDE plasmoid installed/updated; restart plasmashell or re-add the widget"
}

# --- Quickshell ----------------------------------------------------------
install_quickshell() {
    run mkdir -p "$QS_DIR"
    run cp "$SCRIPT_DIR/adapters/quickshell/shell.qml" "$SCRIPT_DIR/adapters/quickshell/QuotaWidget.qml" "$QS_DIR/"
    say "Quickshell profile target: $QS_DIR"
    if is_running quickshell || is_running qs; then
        say "Quickshell is already running as a shell: import QuotaWidget.qml"
        say "into your own bar instead of starting a second profile."
    else
        say "run it with: quickshell -c frinquwi"
    fi
}

# --- GNOME Shell -----------------------------------------------------------
install_gnome() {
    dest="$HOME/.local/share/gnome-shell/extensions/frinquwi@kirijin"
    run mkdir -p "$dest"
    run cp "$SCRIPT_DIR/adapters/gnome/ext-metadata.json" "$SCRIPT_DIR/adapters/gnome/extension.js" "$SCRIPT_DIR/adapters/gnome/stylesheet.css" "$dest/"
    run mv "$dest/ext-metadata.json" "$dest/metadata.json"
    say "GNOME extension target: $dest"
    say "enable after restarting GNOME Shell (logout on Wayland):"
    say "  gnome-extensions enable frinquwi@kirijin"
}

install_noctalia() {
    dest="$HOME/.local/share/noctalia/plugins/kirijin/frinquwi"
    run mkdir -p "$dest"
    run cp "$SCRIPT_DIR/adapters/noctalia/plugin.toml" "$SCRIPT_DIR/adapters/noctalia/widget.luau" "$dest/"
    say "Noctalia plugin target: $dest"
    say "enable with: noctalia msg plugins enable kirijin/frinquwi"
    say "then add widget type kirijin/frinquwi:quota to a bar"
}

# --- Waybar --------------------------------------------------------------
apply_waybar_config() {
    cfg="$WB_DIR/config.json"
    if [ ! -f "$cfg" ]; then
        say "waybar config not found: $cfg (skipped)"
        return 0
    fi
    if [ "$DRY_RUN" = 1 ]; then
        say "dry-run: merge custom/freeinference into $cfg"
        return 0
    fi
    python3 - "$cfg" "$SCRIPT_DIR/adapters/waybar/module.jsonc" <<'PY'
import json, shutil, sys, time
cfg, snippet_path = sys.argv[1], sys.argv[2]
try:
    data = json.load(open(cfg, encoding="utf-8"))
except Exception as exc:
    print(f"waybar config is not strict JSON ({exc}); merge manually from {snippet_path}")
    sys.exit(0)
text = "\n".join(
    line for line in open(snippet_path, encoding="utf-8")
    if not line.lstrip().startswith("//")
)
module = json.loads("{" + text.strip().rstrip(",") + "}")["custom/freeinference"]
backup = cfg + ".bak-freeinference-" + str(int(time.time()))
shutil.copyfile(cfg, backup)
data["custom/freeinference"] = module
placed = False
for key in ("modules-right", "modules-left", "modules-center"):
    arr = data.get(key)
    if isinstance(arr, list):
        if "custom/freeinference" not in arr:
            arr.append("custom/freeinference")
        placed = True
        break
with open(cfg, "w", encoding="utf-8") as fh:
    json.dump(data, fh, indent=2)
    fh.write("\n")
print(f"merged into {cfg} (backup: {backup})")
if not placed:
    print("module key added; add custom/freeinference to a modules-* list manually")
PY
}

install_waybar() {
    run mkdir -p "$CORE_DIR" "$WB_DIR"
    run cp "$SCRIPT_DIR/adapters/waybar/freeinference_bar.py" "$CORE_DIR/waybar.py"
    if [ -e "$WB_DIR/frinquwi-module.jsonc" ]; then
        say "waybar snippet already exists: $WB_DIR/frinquwi-module.jsonc"
    else
        run cp "$SCRIPT_DIR/adapters/waybar/module.jsonc" "$WB_DIR/frinquwi-module.jsonc"
    fi
    if [ "$APPLY_WAYBAR" = 1 ]; then
        apply_waybar_config
    else
        say "waybar: merge $WB_DIR/frinquwi-module.jsonc into your config,"
        say "add custom/freeinference to modules-right (or rerun with --apply-waybar)"
    fi
}

# --- main ----------------------------------------------------------------
install_core

if want "$DET_KDE" kde; then
    install_kde
fi

if want "$DET_QS" quickshell; then
    install_quickshell
fi

if want "$DET_WAYBAR" waybar; then
    install_waybar
fi

if want "$DET_GNOME" gnome; then
    install_gnome
fi

if want "$DET_NOCTALIA" noctalia; then
    install_noctalia
fi

say "done. Import your key via the popup key button or ~/.config/frinquwi/.env"
