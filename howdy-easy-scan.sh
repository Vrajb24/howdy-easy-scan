#!/usr/bin/env bash
# howdy-easy-scan — Apple-style guided multi-angle face enrollment for Howdy.
#
# Uses howdy's own `add` command for each capture, ensuring correct IR emitter
# activation and camera handling across all devices.
#
# Usage: sudo bash howdy-easy-scan.sh [OPTIONS]
#
# Options:
#   -u USER     Enroll for a specific user (default: $SUDO_USER or $USER)
#   -n          No glasses mode — skip all glasses-related steps
#   -l LOCATION Location name tag (e.g. desk, bed, office, couch)
#   -h          Show help

set -euo pipefail

# ── Defaults ──────────────────────────────────────────────────────────────────

TARGET_USER="${SUDO_USER:-$USER}"
SKIP_GLASSES=false
LOCATION=""

# ── Parse arguments ───────────────────────────────────────────────────────────

usage() {
    echo "Usage: sudo bash $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -u USER       Enroll for a specific user (default: \$SUDO_USER)"
    echo "  -n            No glasses mode — skip glasses steps"
    echo "  -l LOCATION   Location tag for this scan session"
    echo "                e.g. -l desk, -l bed, -l office, -l couch"
    echo "                Labels become: straight@desk, left@office, etc."
    echo "                Run separately from each location."
    echo "  -h            Show this help"
    exit 0
}

while getopts "u:nl:h" opt; do
    case "$opt" in
        u) TARGET_USER="$OPTARG" ;;
        n) SKIP_GLASSES=true ;;
        l) LOCATION="$OPTARG" ;;
        h) usage ;;
        *) usage ;;
    esac
done

# ── Preflight checks ─────────────────────────────────────────────────────────

if ! command -v howdy &>/dev/null; then
    echo "Error: howdy is not installed."
    echo ""
    echo "Install it first:"
    echo "  Arch/CachyOS:  sudo pacman -S howdy-git   (from chaotic-aur)"
    echo "  Ubuntu/Debian:  see https://github.com/boltgolt/howdy#installation"
    echo "  Fedora:         sudo dnf install howdy"
    exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "Error: This script must be run as root."
    echo "Usage: sudo bash $0"
    exit 1
fi

if ! id "$TARGET_USER" &>/dev/null; then
    echo "Error: User '$TARGET_USER' does not exist."
    exit 1
fi

# Verify camera is configured
CONFIG_FILE="/etc/howdy/config.ini"
if [ ! -f "$CONFIG_FILE" ]; then
    echo "Error: Howdy config not found at $CONFIG_FILE"
    echo "Run 'sudo howdy config' to create it."
    exit 1
fi

DEVICE_PATH=$(grep -oP '(?<=device_path\s=\s).*' "$CONFIG_FILE" 2>/dev/null | tr -d '[:space:]' || echo "")
if [ -z "$DEVICE_PATH" ]; then
    echo "Error: No device_path set in $CONFIG_FILE"
    echo "Run 'sudo howdy config' and set device_path to your IR camera."
    echo ""
    echo "Find your IR camera with:"
    echo "  v4l2-ctl --list-devices"
    exit 1
fi

if [ ! -e "$DEVICE_PATH" ]; then
    echo "Error: Camera device '$DEVICE_PATH' not found."
    echo ""
    echo "Find your IR camera with:"
    echo "  v4l2-ctl --list-devices"
    echo ""
    echo "Then set it in howdy config:"
    echo "  sudo howdy config"
    exit 1
fi

# ── Build step list ───────────────────────────────────────────────────────────

STEPS=()
LABELS=()

# Core poses
STEPS+=("Look STRAIGHT at the camera")          ; LABELS+=("straight")
STEPS+=("Turn head slightly LEFT")              ; LABELS+=("left")
STEPS+=("Turn head slightly RIGHT")             ; LABELS+=("right")
STEPS+=("Tilt head slightly UP")                ; LABELS+=("up")
STEPS+=("Tilt head slightly DOWN")              ; LABELS+=("down")

if [ "$SKIP_GLASSES" = false ]; then
    STEPS+=("REMOVE glasses — look STRAIGHT")   ; LABELS+=("no-glasses")
    STEPS+=("Without glasses — look LEFT")      ; LABELS+=("no-glasses-left")
    STEPS+=("Without glasses — look RIGHT")     ; LABELS+=("no-glasses-right")
    STEPS+=("PUT glasses back — look STRAIGHT") ; LABELS+=("glasses")
    STEPS+=("With glasses — look LEFT")         ; LABELS+=("glasses-left")
    STEPS+=("With glasses — look RIGHT")        ; LABELS+=("glasses-right")
fi

# ── Enrollment ────────────────────────────────────────────────────────────────

TOTAL_STEPS=${#STEPS[@]}
EXISTING=$(howdy -U "$TARGET_USER" list 2>&1 | grep -c "^[0-9]" || true)

# Build label suffix from location
if [ -n "$LOCATION" ]; then
    LABEL_SUFFIX="@${LOCATION}"
else
    LABEL_SUFFIX=""
fi

echo ""
echo "=================================================="
echo "  Howdy Easy Scan — Face Enrollment"
echo "=================================================="
echo ""
echo "  User:     $TARGET_USER"
echo "  Camera:   $DEVICE_PATH"
echo "  Models:   $EXISTING existing"
echo "  Steps:    $TOTAL_STEPS"
if [ -n "$LOCATION" ]; then
echo "  Location: $LOCATION"
fi
if [ "$SKIP_GLASSES" = true ]; then
echo "  Mode:     No glasses (skipping glasses steps)"
fi
echo ""
echo "  Each step opens the IR camera and captures"
echo "  your face. Hold the pose until 'Scan complete'."
echo ""
echo "  Controls: Enter = capture, s = skip, q = quit"
echo ""
read -rp "Press Enter to start..."
echo ""

added=0
skipped=0
failed=0

for i in "${!STEPS[@]}"; do
    step_num=$((i + 1))
    prompt="${STEPS[$i]}"
    label="${LABELS[$i]}${LABEL_SUFFIX}"

    echo "[$step_num/$TOTAL_STEPS] $prompt"
    read -rp "      Ready? (Enter=go, s=skip, q=quit): " resp

    case "$resp" in
        q|Q)
            echo "      Quitting early."
            break
            ;;
        s|S)
            echo "      Skipped."
            echo ""
            skipped=$((skipped + 1))
            continue
            ;;
    esac

    MAX_RETRIES=3
    success=false

    for attempt in $(seq 1 $MAX_RETRIES); do
        if [ "$attempt" -gt 1 ]; then
            echo "      Retrying ($attempt/$MAX_RETRIES)..."
        fi

        # Run howdy add with -y (auto-confirm label)
        output=$(howdy -U "$TARGET_USER" -y add "$label" 2>&1) || true

        if echo "$output" | grep -q "Scan complete"; then
            echo "      Captured! ($label)"
            added=$((added + 1))
            success=true
            break
        else
            if echo "$output" | grep -q "black frames"; then
                echo "      IR emitter issue — camera saw only black."
            elif echo "$output" | grep -q "too dark"; then
                echo "      Too dark — move closer to the camera."
            elif echo "$output" | grep -q "No face"; then
                echo "      No face detected."
            elif echo "$output" | grep -q "Multiple faces"; then
                echo "      Multiple faces — only you should be visible."
            else
                echo "      Failed: $(echo "$output" | tail -1)"
            fi

            if [ "$attempt" -lt "$MAX_RETRIES" ]; then
                read -rp "      Adjust position. (Enter=retry, s=skip, q=quit): " resp
                case "$resp" in
                    q|Q)
                        echo ""
                        echo "  Added: $added | Skipped: $skipped | Failed: $failed"
                        exit 0
                        ;;
                    s|S) break ;;
                esac
            fi
        fi
    done

    if [ "$success" = false ]; then
        failed=$((failed + 1))
    fi
    echo ""
done

TOTAL=$(howdy -U "$TARGET_USER" list 2>&1 | grep -c "^[0-9]" || true)

echo "=================================================="
echo "  Enrollment complete!"
echo ""
echo "  Added:   $added"
echo "  Skipped: $skipped"
echo "  Failed:  $failed"
echo "  Total:   $TOTAL models for $TARGET_USER"
echo ""
echo "  Verify:  sudo howdy list"
echo "  Test:    sudo howdy test"
echo "=================================================="
