# installer

Release images for **Oculus Desktop**: a Live ISO with a Try / Install choice, and a QCOW2 VM disk image.

| Artifact | Built with | Contents |
|---|---|---|
| `oculus-desktop-<VERSION_ID>-x86_64.iso` | `scripts/build-live-iso.sh` | Live system (os-image + [oculus-installer](https://github.com/oculus-desktop/oculus-installer) + a passwordless `liveuser`), with the os-image itself embedded as an offline container image store |
| `oculus-desktop-<VERSION_ID>-x86_64.qcow2.xz` | [`bootc-image-builder`](https://github.com/osbuild/bootc-image-builder) | The os-image as a bootable VM disk, **no user account**: the first boot runs [oculus-initial-setup](https://github.com/oculus-desktop/oculus-initial-setup) |

## How the ISO works
`live/Containerfile` derives from `ghcr.io/oculus-desktop/os-image`, adds `oculus-installer` and `liveuser`, and builds a dracut initramfs that can boot from the medium (`dmsquash-live`). `scripts/build-live-iso.sh` turns that into a hybrid UEFI ISO: a squashfs of the live system plus the os-image as a read-only containers-storage store (`/oculus-os-image`). The installer deploys it with `bootc install to-filesystem` **without network access**, and the installed system tracks `ghcr.io/oculus-desktop/os-image:latest` for updates. `liveuser`, the autologin and the installer exist only in the live derivative, never in os-image or on the installed system.

The live session logs `liveuser` in through greetd and starts the installer; *Try Demo Mode* continues into the Pantheon desktop, and *Install* returns to the installer.

## Build locally
Needs podman and ~30 GB free disk. QEMU + OVMF to try the result.
```bash
make iso                      # output/iso/oculus-desktop-<VERSION_ID>-x86_64.iso
make qcow2                    # release VM image, no user
make dev-qcow2                # TEST ONLY: VM image with a known oculus/oculus login (config.dev.toml). Never publish.
make run-iso                  # boots the ISO with a blank 32 GiB target disk
make run-vm                   # boots the QCOW2
```
Use a local image with `make iso IMAGE=localhost/os-image:dev PULL=0`.

## Partitioning (erase-disk install)
GPT: 512 MiB ESP (FAT32, `/boot/efi`), 1 GiB `/boot` (ext4), root (Btrfs, optionally LUKS2), and a 6 GiB trailing partition that is scratch space while the image is unpacked and swap afterwards. See [ADR 0004](https://github.com/oculus-desktop/docs/blob/main/adr/0004-modern-system-primitives.md) and `oculus-installer`'s `daemon/BootcBackend.vala`.

## CI and release pipeline
`.github/workflows/build-images.yml` runs when `os-image` publishes (`repository_dispatch` `os-image-release`) or manually. It builds the ISO and QCOW2 from the same image digest, splits files above GitHub's 2 GiB asset limit, writes `SHA256SUMS`, signs every file with keyless cosign, creates a GitHub Release and notifies `website` (`installer-release`). The full chain is described in [docs/release-pipeline.md](https://github.com/oculus-desktop/docs/blob/main/release-pipeline.md).
