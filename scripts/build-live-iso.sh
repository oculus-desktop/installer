#!/bin/bash
# Build the Oculus Desktop Live ISO from the published os-image.
#
#   IMAGE=ghcr.io/oculus-desktop/os-image:latest scripts/build-live-iso.sh [outdir]
#
# Needs podman (root or rootless) and ~30 GB of free disk. Output: <outdir>/oculus-desktop-<VERSION_ID>-x86_64.iso
#
# The ISO holds (1) the live system, a squashfs of live/Containerfile (os-image + installer + liveuser),
# and (2) the os-image itself as a read-only containers-storage image store in /oculus-os-image. The
# installer deploys that store offline with `bootc install to-filesystem`, so installing needs no network.
set -euo pipefail

IMAGE=${IMAGE:-ghcr.io/oculus-desktop/os-image:latest}
PANTHEON_REPO_IMAGE=${PANTHEON_REPO_IMAGE:-ghcr.io/oculus-desktop/pantheon-repo:latest}
OUT=${1:-$PWD/output/iso}
# Name the embedded image is stored under: the installer deploys exactly this reference (and the installed system tracks it)
TARGET_IMGREF=${TARGET_IMGREF:-ghcr.io/oculus-desktop/os-image:latest}
HERE=$(cd "$(dirname "$0")/.." && pwd)
LIVE_TAG=localhost/oculus-live:build
PODMAN=${PODMAN:-podman}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)

if [ "${PULL:-1}" = 1 ]; then $PODMAN pull -q "$IMAGE" >/dev/null; fi

# Name the ISO after the VERSION_ID inside the image unless ISO_NAME is given
ISO_NAME=${ISO_NAME:-$(PODMAN=$PODMAN "$HERE/scripts/image-version.sh" "$IMAGE").iso}

echo ">> Building the live system image from $IMAGE"
$PODMAN build -f "$HERE/live/Containerfile" --build-arg "BASE=$IMAGE" \
    --build-arg "PANTHEON_REPO_IMAGE=$PANTHEON_REPO_IMAGE" -t "$LIVE_TAG" "$HERE"

WORK=${WORK:-$(mktemp -d "$OUT/work.XXXXXX")}; mkdir -p "$WORK"
trap '[ "${KEEP_WORK:-0}" = 1 ] || $PODMAN unshare rm -rf "$WORK" 2>/dev/null || rm -rf "$WORK"' EXIT

echo ">> Exporting images"
$PODMAN save --format oci-archive -o "$WORK/live.tar" "$LIVE_TAG"
$PODMAN save --format oci-archive -o "$WORK/os-image.tar" "$IMAGE"

echo ">> Assembling the ISO (squashfs, offline image store, UEFI boot)"
$PODMAN run --rm --privileged --security-opt label=disable \
    -v "$WORK":/work \
    -v "$OUT":/out \
    -v "$HERE/scripts/assemble-iso.sh":/assemble-iso.sh:ro \
    -e IMAGE="$IMAGE" -e TARGET_IMGREF="$TARGET_IMGREF" -e LIVE_TAG="$LIVE_TAG" -e ISO_NAME="$ISO_NAME" \
    quay.io/fedora/fedora:45 /assemble-iso.sh

echo ">> $OUT/$ISO_NAME"
ls -lh "$OUT/$ISO_NAME"
