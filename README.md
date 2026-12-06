# installer

Release images for **Oculus Desktop**: a small network-install ISO, and a QCOW2 VM disk image.

| Artifact | Built with | Contents |
|---|---|---|
| `oculus-desktop-<VERSION_ID>-x86_64.iso` | `scripts/build-live-iso.sh` | A small live system that only runs [oculus-installer](https://github.com/oculus-desktop/oculus-installer) (passwordless `liveuser`). Oculus Desktop itself is downloaded while installing, so an internet connection is required |
| `oculus-desktop-<VERSION_ID>-x86_64.qcow2.xz` | [`bootc-image-builder`](https://github.com/osbuild/bootc-image-builder) | The os-image as a bootable VM disk, **no user account**: the first boot runs [oculus-initial-setup](https://github.com/oculus-desktop/oculus-initial-setup) |

## How the ISO works
`live/Containerfile` builds a small Fedora system (kernel, NetworkManager, greetd, `oculus-installer` and its compositor) with `liveuser`, and a dracut initramfs that can boot from the medium (`dmsquash-live`). `scripts/build-live-iso.sh` turns that into a hybrid UEFI ISO (a squashfs, about 1 GB). It contains no copy of Oculus Desktop: the installer pulls `ghcr.io/oculus-desktop/os-image:<VERSION_ID>` onto the target disk's scratch partition and deploys it with `bootc install to-filesystem`. The stream tag is written to `/usr/lib/oculus-installer/imgref` in the ISO, so an ISO only installs the release stream it was built for, and the installed system keeps tracking that same tag. `liveuser` and the autologin exist only in the live image.

There is no "Try" mode: the live system has no desktop. The session logs `liveuser` in through greetd and starts the installer.

## Build locally
Needs podman and ~10 GB free disk (the os-image is only read for its VERSION_ID). QEMU + OVMF to try the result.
```bash
make iso                      # output/iso/oculus-desktop-<VERSION_ID>-x86_64.iso
make qcow2                    # release VM image, no user
make dev-qcow2                # TEST ONLY: VM image with a known oculus/oculus login (config.dev.toml). Never publish.
make run-iso                  # boots the ISO with a blank 32 GiB target disk
make run-vm                   # boots the QCOW2
```
Use a local image with `make iso IMAGE=localhost/os-image:dev PULL=0`.

## Partitioning (erase-disk install)
GPT: 512 MiB ESP (FAT32, `/boot/efi`), 1 GiB `/boot` (ext4), root (Btrfs, optionally LUKS2), and a 24 GiB trailing scratch partition that holds the downloaded image while it is deployed. After a successful install the scratch partition is deleted and root (and its LUKS container) grows into the space. There is no swap partition; swap is zram (`zram-generator-defaults`), as on Fedora Workstation. The installer needs a disk of at least ~42 GiB. See [ADR 0004](https://github.com/oculus-desktop/docs/blob/main/adr/0004-modern-system-primitives.md) and `oculus-installer`'s `daemon/BootcBackend.vala`.

## CI and release pipeline
`.github/workflows/build-images.yml` runs when `os-image` publishes (`repository_dispatch` `os-image-release`) or manually. It builds the ISO and QCOW2 from the same image digest, splits files above GitHub's 2 GiB asset limit, writes `SHA256SUMS`, signs every file with keyless cosign, creates a GitHub Release and notifies `website` (`installer-release`). The full chain is described in [docs/release-pipeline.md](https://github.com/oculus-desktop/docs/blob/main/release-pipeline.md).
