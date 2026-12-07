# Moonlight Qt game-streaming client for ZimaBoard 2 / ZimaOS (x86_64).
#
# Moonlight runs full screen on a monitor/TV attached to the ZimaBoard, without a desktop:
# cage (a single-application Wayland kiosk compositor) drives the display through KMS/DRM,
# and seatd gives it access to the GPU and input devices. The AppImage's Qt only has the
# X11 (xcb) platform plugin, so Moonlight runs on cage's Xwayland. Video is decoded on the Intel GPU
# with VA-API (Arc A380: H.264, HEVC, AV1).

FROM debian:trixie-slim

ARG MOONLIGHT_VERSION=6.2.0
ARG MOONLIGHT_SHA256=787b0dcbd42ae90620e76fb8d77d7c441ba6473a91c2d7fc3a0fc2466f992437
ARG DEBIAN_FRONTEND=noninteractive

LABEL org.opencontainers.image.title="Moonlight for ZimaOS" \
      org.opencontainers.image.description="Moonlight Qt streaming client, full screen on the ZimaBoard's display" \
      org.opencontainers.image.licenses="GPL-3.0" \
      org.opencontainers.image.version="${MOONLIGHT_VERSION}"

# non-free: Intel's full VA-API driver (intel-media-va-driver-non-free). The free build in
# Debian main cannot decode AV1; the non-free one does on the Arc A380.
RUN sed -i 's/^Components: main$/Components: main non-free non-free-firmware/' /etc/apt/sources.list.d/debian.sources \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
        ca-certificates curl tini procps \
        cage seatd xwayland \
        libgl1-mesa-dri libegl1 libgles2 libgbm1 mesa-vulkan-drivers libvulkan1 \
        libva2 libva-drm2 libva-x11-2 libva-wayland2 intel-media-va-driver-non-free vainfo \
        libasound2 alsa-utils libpulse0 \
        libwayland-client0 libwayland-egl1 libwayland-cursor0 libxkbcommon0         libgl1 libglx-mesa0 libx11-6 libx11-xcb1 libxcb1 libxcb-cursor0 libxcb-dri3-0         libxcb-present0 libxshmfence1 libxrandr2 libxi6 libxrender1 libsm6 libice6 \
        libfontconfig1 libfreetype6 libharfbuzz0b libopengl0 libdbus-1-3 \
        fonts-dejavu-core fonts-noto-core xkb-data \
 && rm -rf /var/lib/apt/lists/*

# The official AppImage, checked against the release's SHA-256, unpacked (no FUSE needed).
RUN set -eux; \
    cd /tmp; \
    curl -fsSL -o moonlight.AppImage \
      "https://github.com/moonlight-stream/moonlight-qt/releases/download/v${MOONLIGHT_VERSION}/Moonlight-${MOONLIGHT_VERSION}-x86_64.AppImage"; \
    echo "${MOONLIGHT_SHA256}  moonlight.AppImage" | sha256sum -c -; \
    chmod +x moonlight.AppImage; \
    ./moonlight.AppImage --appimage-extract >/dev/null; \
    mv squashfs-root /opt/moonlight; \
    rm -f moonlight.AppImage; \
    chmod -R a+rX /opt/moonlight

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# /data: persistent home (Moonlight's settings and pairing keys).
ENV HOME=/data \
    XDG_CONFIG_HOME=/data/.config \
    XDG_CACHE_HOME=/data/.cache \
    XDG_RUNTIME_DIR=/run/user/0 \
    LIBVA_DRIVER_NAME=iHD

VOLUME ["/data"]

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
