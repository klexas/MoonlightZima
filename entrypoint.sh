#!/bin/bash
# Container entrypoint: Moonlight Qt full screen on the ZimaBoard's display.
#
# 1. Picks the GPU (MOONLIGHT_GPU_PCI, default: the first GPU with a connected display).
# 2. Picks the audio output (MOONLIGHT_AUDIO_DEVICE, default: the HDMI/DP output with a
#    monitor that has audio, on that GPU's sound card if possible).
# 3. Runs Moonlight inside cage (Wayland kiosk compositor) through seatd, and starts it
#    again when it exits, so "Quit" in Moonlight just brings the UI back.
set -uo pipefail

log() { echo "[moonlight-docker] $*" >&2; }

# --- 1. GPU ---------------------------------------------------------------------
gpu_pci="${MOONLIGHT_GPU_PCI:-}"
if [ -z "$gpu_pci" ]; then
	for status in /sys/class/drm/card*-*/status; do
		if [ "$(cat "$status")" = "connected" ]; then
			connector=$(basename "$(dirname "$status")")   # e.g. card1-HDMI-A-3
			gpu_pci=$(basename "$(readlink -f "/sys/class/drm/${connector%%-*}/device")")
			log "Display found: $connector on GPU $gpu_pci."
			break
		fi
	done
fi
if [ -z "$gpu_pci" ]; then
	log "ERROR: no connected display found. Plug in a monitor/TV (or set MOONLIGHT_GPU_PCI)."
	log "Retrying in 30 s..."
	sleep 30
	exit 1
fi

card=$(readlink -f "/dev/dri/by-path/pci-$gpu_pci-card" 2>/dev/null || true)
render=$(readlink -f "/dev/dri/by-path/pci-$gpu_pci-render" 2>/dev/null || true)
if [ ! -e "$card" ]; then
	log "ERROR: no DRM card for GPU $gpu_pci. Available:"
	ls -l /dev/dri/by-path >&2
	sleep 30
	exit 1
fi
vendor=$(sed 's/^0x//' "/sys/bus/pci/devices/$gpu_pci/vendor")
device=$(sed 's/^0x//' "/sys/bus/pci/devices/$gpu_pci/device")
log "Using GPU $gpu_pci ($vendor:$device): $card, $render"

# cage (wlroots) drives only this card; Vulkan and VA-API use the same GPU.
export WLR_DRM_DEVICES="$card"
export MESA_VK_DEVICE_SELECT="$vendor:$device"
export MESA_VK_DEVICE_SELECT_FORCE_DEFAULT_DEVICE=1
export LIBVA_DRM_DEVICE="$render"

# --- 2. Audio -------------------------------------------------------------------
audio="${MOONLIGHT_AUDIO_DEVICE:-}"
if [ -z "$audio" ]; then
	# A jack control "HDMI/DP,pcm=N Jack" that is on = a monitor with audio on PCM N.
	# (Look it up by numid: amixer cannot parse the comma in the name.)
	for ctl in /dev/snd/controlC*; do
		c=${ctl##*controlC}
		while IFS= read -r line; do
			# line: numid=1,iface=CARD,name='HDMI/DP,pcm=3 Jack'
			[[ "$line" =~ ^numid=([0-9]+),iface=CARD,name=\'HDMI/DP,pcm=([0-9]+)\ Jack\'$ ]] || continue
			numid=${BASH_REMATCH[1]}
			pcm=${BASH_REMATCH[2]}
			if amixer -c "$c" cget "numid=$numid" 2>/dev/null | grep -q ': values=on'; then
				audio="plughw:$c,$pcm"
				log "Audio: monitor on card $c ($(cat /proc/asound/card$c/id)), PCM $pcm."
				break 2
			fi
		done < <(amixer -c "$c" controls 2>/dev/null)
	done
fi
if [ -n "$audio" ]; then
	log "Audio device: $audio"
	echo "pcm.!default { type plug; slave.pcm \"$audio\"; }" >/etc/asound.conf
	export AUDIODEV="$audio"
else
	log "WARNING: no HDMI/DP audio output found; using ALSA's default."
fi
export SDL_AUDIODRIVER="${SDL_AUDIODRIVER:-alsa}"

# --- 3. Run ---------------------------------------------------------------------
mkdir -p "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
chmod 0700 "$XDG_RUNTIME_DIR"

# The AppImage ships only the xcb (X11) Qt plugin: Moonlight runs on cage's Xwayland.
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-xcb}"
export LIBSEAT_BACKEND="${LIBSEAT_BACKEND:-seatd}"

log "Starting Moonlight (Ctrl+Alt+Shift+Q or Select+Start+L1+R1 ends a stream)."
while true; do
	seatd-launch -- cage -d -- /opt/moonlight/AppRun "$@"
	code=$?
	log "Moonlight/cage exited with code $code; restarting in 3 s."
	sleep 3
done
