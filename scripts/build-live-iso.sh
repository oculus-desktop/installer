#!/bin/bash
# Build the Oculus Desktop network-install ISO.
#
#   IMAGE=ghcr.io/oculus-desktop/os-image:latest scripts/build-live-iso.sh [outdir]
#
# Needs podman (root or rootless) and ~10 GB of free disk. Output: <outdir>/oculus-desktop-<VERSION_ID>-x86_64.iso
#
# The ISO holds only a small live system (a squashfs of live/Containerfile: the installer and what it needs).
# The operating system is downloaded from the registry during installation. IMAGE is used to read VERSION_ID;
# the ISO installs, and installed systems track, IMGREF (default os-image:<VERSION_ID>, the matching release stream).
set -euo pipefail

IMAGE=${IMAGE:-ghcr.io/oculus-desktop/os-image:latest}
PANTHEON_REPO_IMAGE=${PANTHEON_REPO_IMAGE:-ghcr.io/oculus-desktop/pantheon-repo:latest}
OUT=${1:-$PWD/output/iso}
HERE=$(cd "$(dirname "$0")/.." && pwd)
LIVE_TAG=localhost/oculus-live:build
PODMAN=${PODMAN:-podman}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)

if [ "${PULL:-1}" = 1 ]; then $PODMAN pull -q "$IMAGE" >/dev/null; fi

# Name the ISO after the VERSION_ID inside the image unless ISO_NAME is given
ISO_NAME=${ISO_NAME:-$(PODMAN=$PODMAN "$HERE/scripts/image-version.sh" "$IMAGE").iso}
VERSION=${VERSION:-$(PODMAN=$PODMAN "$HERE/scripts/image-version.sh" --version "$IMAGE")}
IMGREF=${IMGREF:-ghcr.io/oculus-desktop/os-image:$VERSION}

echo ">> Building the installer live system (installs $IMGREF)"
$PODMAN build -f "$HERE/live/Containerfile" --build-arg "IMGREF=$IMGREF" \
    --build-arg "PANTHEON_REPO_IMAGE=$PANTHEON_REPO_IMAGE" --build-arg "OS_IMAGE=$IMAGE" -t "$LIVE_TAG" "$HERE"

WORK=${WORK:-$(mktemp -d "$OUT/work.XXXXXX")}; mkdir -p "$WORK"
trap '[ "${KEEP_WORK:-0}" = 1 ] || $PODMAN unshare rm -rf "$WORK" 2>/dev/null || rm -rf "$WORK"' EXIT

echo ">> Exporting the live image"
$PODMAN save --format oci-archive -o "$WORK/live.tar" "$LIVE_TAG"

echo ">> Assembling the ISO (squashfs, UEFI boot)"
$PODMAN run --rm --privileged --security-opt label=disable \
    -v "$WORK":/work \
    -v "$OUT":/out \
    -v "$HERE/scripts/assemble-iso.sh":/assemble-iso.sh:ro \
    -e LIVE_TAG="$LIVE_TAG" -e ISO_NAME="$ISO_NAME" \
    quay.io/fedora/fedora:45 /assemble-iso.sh

echo ">> $OUT/$ISO_NAME"
ls -lh "$OUT/$ISO_NAME"
