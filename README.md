# installer

Bootable ISO, live installer and raw/QCOW2 disk images for **Oculus Desktop**, generated with [`bootc-image-builder`](https://github.com/osbuild/bootc-image-builder) (BIB).

## Why this repo exists
A `bootc` OCI image cannot be booted from a USB stick on bare metal by itself. This repo turns the published [`os-image`](https://github.com/oculus-desktop/os-image) container into installation ISOs, QCOW2 VM images and raw disk images.

## How it works
BIB runs in a privileged podman container, pulls `ghcr.io/oculus-desktop/os-image:latest`, and uses osbuild to lay out a disk (or Anaconda ISO) containing that image. `config.toml` provides the blueprint: users, kernel arguments, filesystem layout and installer settings.

## Build locally
Needs podman (rootful) and, for the VM, QEMU.
```bash
make qcow2     # output/qcow2/disk.qcow2
make iso       # output/bootiso/install.iso
make run-vm    # boots the QCOW2 in QEMU (UEFI, KVM if available)
```
Override the image with `make qcow2 IMAGE=localhost/oculus-os:dev`.

## Partitioning decisions
- ESP + `/boot` + root, with root on the composefs-backed bootc layout.
- Root filesystem: **Btrfs** by default (snapshots, compression). **Stratis** is available for data pools after install. See [ADR 0004](https://github.com/oculus-desktop/docs/blob/main/adr/0004-modern-system-primitives.md).
- `/var` is persistent and holds user data and flatpaks.

> Layout in `config.toml` is a starting point. Verify against the current BIB customization schema.

## CI
`.github/workflows/build-images.yml` runs when `os-image` publishes a release (via `repository_dispatch` event `os-image-release`, or manually) and uploads ISO/QCOW2 artifacts. Large ISO builds may need more disk than a standard runner offers.
