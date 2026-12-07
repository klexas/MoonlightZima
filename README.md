# Moonlight for ZimaBoard 2 / ZimaOS

A Docker image and ZimaOS app that run [Moonlight Qt](https://github.com/moonlight-stream/moonlight-qt)
full screen on the monitor or TV plugged into the ZimaBoard. With it, the ZimaBoard works as a
living-room client for games streamed from a PC running
[Sunshine](https://github.com/LizardByte/Sunshine), or from any GameStream-compatible host such
as Moonshine.

How it works:

- **Display.** [cage](https://github.com/cage-kiosk/cage), a single-application Wayland kiosk
  compositor, drives the screen directly through KMS/DRM, so no desktop is needed.
  [seatd](https://sr.ht/~kennylevinsen/seatd/) gives it access to the GPU and input devices.
  The official Moonlight AppImage (v6.2.0, checksum-verified) runs on cage's Xwayland, because
  its Qt build only includes the X11 platform plugin.
- **Video.** Decoded on the Intel GPU with VA-API, using Intel's full `iHD` driver from Debian
  non-free.
- **Audio.** Goes to the HDMI/DP output of the connected screen, which is detected automatically.
- **Input.** Keyboard, mouse and controllers plugged into the ZimaBoard work, including ones
  plugged in later.

## Verified on the ZimaBoard 2

Tested with ZimaOS 1.8.0, a Sparkle Intel Arc A380, and an LG 4K TV on the Arc's HDMI port:

| | Result |
| --- | --- |
| Display | Arc A380 (`0000:05:00.0`), connector HDMI-A-3, detected automatically |
| Decoder | `Using VAAPI accelerated renderer`, iHD 25.2.3 |
| Hardware codecs | H.264, HEVC Main/Main10 (HDR content), **AV1** Profile 0 |
| Audio | ALSA card 1 (`PCH_1`, the Arc's HDMI audio), PCM 3 (the LG TV), detected automatically |
| Host discovery | Found the PC running Sunshine and the ZimaBoard's own Moonshine through mDNS |

Moonlight does not use HDR output in this setup: Mesa's Vulkan driver reports no HDR10 support
on this path. HDR streams still decode in hardware and are shown in SDR.

## Install

ZimaOS dashboard → **App Store** → **+** → **Install a customized app** → **Import** → paste
`docker-compose.yml`.

Or from the command line:

```sh
sudo docker compose -f docker-compose.yml up -d
```

The image is built by GitHub Actions and published as `ghcr.io/klexas/zima-moonlight:latest`.

## Use

1. Moonlight's host list appears on the TV. PCs running Sunshine on your LAN show up
   automatically. To add one by IP, use the **+** button.
2. Select the PC. Moonlight shows a PIN. On the PC, open Sunshine's web UI
   (`https://localhost:47990`), go to **PIN**, and enter it.
3. Pick an app such as Desktop or Steam Big Picture. Moonlight's settings, behind the gear icon,
   control resolution (up to 4K), frame rate, bitrate and codec. AV1 and HEVC work in hardware.
4. To end a stream, press **Ctrl+Alt+Shift+Q**, or **Select+Start+L1+R1** on a controller.

Settings and pairing keys are stored in `/DATA/AppData/moonlight/data`. When Moonlight exits,
the container starts it again.

## Configuration

| Variable | Default | Meaning |
| --- | --- | --- |
| `MOONLIGHT_GPU_PCI` | empty (auto) | PCI address of the GPU to display and decode on. Auto picks the GPU with a connected monitor. |
| `MOONLIGHT_AUDIO_DEVICE` | empty (auto) | ALSA device, e.g. `plughw:1,3`. Auto picks the HDMI/DP output whose jack reports a monitor. |

The container log shows what was picked:

```sh
sudo docker logs moonlight 2>&1 | grep moonlight-docker
```

## Notes

- Moonlight takes over the screen while the app runs. Stop the app to get the ZimaOS console
  back.
- Moonlight and the Moonshine app can run on the same ZimaBoard. Moonshine renders headless
  and doesn't use the screen.
- The container is privileged and uses host networking. That is needed for KMS/DRM, input
  devices, HDMI audio, and mDNS discovery.
