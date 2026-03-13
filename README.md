# Howdy Easy Scan

Apple-style guided multi-angle face enrollment for [Howdy](https://github.com/boltgolt/howdy) — the Windows Hello-compatible face authentication system for Linux.

Howdy's built-in `howdy add` command captures a single face snapshot from one angle. This means recognition can fail if your head position, lighting, or glasses differ from the original scan.

**Howdy Easy Scan** walks you through 11 guided poses (5 angles + with/without glasses), capturing each one using Howdy's own camera driver. More models = more reliable face unlock from any angle.

## Quick Start

```bash
# Clear existing models (optional)
sudo howdy clear

# Run guided enrollment
sudo bash howdy-easy-scan.sh
```

The script guides you through:

1. **Straight** — look directly at the camera
2. **Left** — turn head slightly left
3. **Right** — turn head slightly right
4. **Up** — tilt head slightly up
5. **Down** — tilt head slightly down
6. **No glasses straight** — remove glasses, look straight
7. **No glasses left** — without glasses, look left
8. **No glasses right** — without glasses, look right
9. **Glasses straight** — put glasses back, look straight
10. **Glasses left** — with glasses, look left
11. **Glasses right** — with glasses, look right

Each step auto-retries up to 3 times if face detection fails.

## Options

```
sudo bash howdy-easy-scan.sh [OPTIONS]

  -u USER       Enroll a specific user (default: current sudo user)
  -n            No glasses mode — skip glasses steps (5 steps instead of 11)
  -l LOCATION   Location tag for this scan session (e.g. desk, bed, office)
                Labels become: straight@desk, left@office, etc.
                Run separately from each location.
  -h            Show help
```

### Examples

```bash
# Standard enrollment (11 steps)
sudo bash howdy-easy-scan.sh

# Don't wear glasses? Skip those steps
sudo bash howdy-easy-scan.sh -n

# Enroll from your desk
sudo bash howdy-easy-scan.sh -l desk

# Then later from the couch
sudo bash howdy-easy-scan.sh -l couch

# And from bed
sudo bash howdy-easy-scan.sh -l bed

# No glasses, from office
sudo bash howdy-easy-scan.sh -n -l office

# Enroll a different user
sudo bash howdy-easy-scan.sh -u alice
```

## Prerequisites

### 1. Install Howdy

**Arch / CachyOS:**
```bash
sudo pacman -S howdy-git    # from chaotic-aur
```

**Ubuntu / Debian:**
```bash
sudo add-apt-repository ppa:boltgolt/howdy
sudo apt install howdy
```

**Fedora:**
```bash
sudo dnf install howdy
```

See the [Howdy installation guide](https://github.com/boltgolt/howdy#installation) for other distros.

### 2. Find Your IR Camera

```bash
v4l2-ctl --list-devices
```

Look for "Integrated IR" or "Integrated I" — that's your IR camera. Note the `/dev/videoX` path.

You can verify which device is the IR camera:
```bash
# Check each device — IR camera usually outputs greyscale
v4l2-ctl -d /dev/video0 --all | head -5
v4l2-ctl -d /dev/video2 --all | head -5
```

The IR camera typically shows `Card type: ... Integrated I` (not `Integrated C` which is the regular RGB camera).

### 3. Configure Howdy

```bash
sudo howdy config
```

Set `device_path` to your IR camera:
```ini
[video]
device_path = /dev/video2
```

### 4. Test the Camera

```bash
sudo howdy add
```

If the IR emitter lights up and it says "Scan complete", you're good to go.

## Enable Face Auth

After enrollment, enable Howdy for the services you want:

### sudo
```bash
sudo sed -i '1a auth    sufficient    pam_howdy.so' /etc/pam.d/sudo
```

### Lock Screen (Hyprlock)
```bash
sudo sed -i '1a auth    sufficient    pam_howdy.so' /etc/pam.d/hyprlock
```

### Login Manager (SDDM)
```bash
sudo sed -i '1a auth    sufficient    pam_howdy.so' /etc/pam.d/sddm
```

### Login Manager (GDM)
```bash
sudo sed -i '1a auth    sufficient    pam_howdy.so' /etc/pam.d/gdm-password
```

### Login Manager (LightDM)
```bash
sudo sed -i '1a auth    sufficient    pam_howdy.so' /etc/pam.d/lightdm
```

Face auth is tried first — if it fails, you fall back to password.

## Managing Models

```bash
# List all enrolled face models
sudo howdy list

# Remove a specific model by ID
sudo howdy remove <ID>

# Clear all models and start fresh
sudo howdy clear

# Re-enroll
sudo bash howdy-easy-scan.sh
```

## Troubleshooting

### IR emitter doesn't light up
- Check `device_path` in `sudo howdy config` — it must point to the IR camera, not the RGB camera.
- Run `sudo howdy add` to verify the IR works with Howdy's own command.

### "No face detected" on every step
- Make sure you're within arm's length of the camera.
- Check lighting — IR works in the dark, but the emitter must be functional.
- Try increasing `dark_threshold` in `sudo howdy config` (default: 60).

### Multiple faces detected
- Only you should be visible to the camera during enrollment.

### Authentication is slow with many models
- Each model adds slight overhead. 11 models is fine. If you have 20+, consider clearing and re-enrolling.
- Set `certainty` in `sudo howdy config` — lower = stricter (default: 3.5).

### Camera permission errors
- The script must be run with `sudo`.
- Ensure your user is in the `video` group: `sudo usermod -aG video $USER`

## How It Works

This script is a thin wrapper around `howdy add`. For each pose:

1. Displays the prompt in the terminal
2. Waits for you to press Enter
3. Runs `howdy -U <user> -y add <label>`
4. Checks the output for "Scan complete"
5. Retries up to 3 times on failure

By using Howdy's own `add` command, the script inherits all of Howdy's camera handling — IR emitter activation, frame capture, face encoding, and model storage. No reimplementation, no compatibility issues.

## License

MIT
