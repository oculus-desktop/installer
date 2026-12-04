#!/bin/bash
# Runs inside a privileged Fedora 45 container (see build-live-iso.sh). /work holds live.tar and
# os-image.tar (OCI archives) and scratch space; the finished ISO goes to /out.
set -euo pipefail
dnf -y -q install skopeo umoci squashfs-tools xorriso mtools dosfstools shim-x64 grub2-efi-x64 grub2-tools-minimal >/dev/null

ISO=/work/iso
mkdir -p "$ISO"/{LiveOS,images/pxeboot,EFI/BOOT,oculus-os-image} /work/run /work/tmp
export TMPDIR=/work/tmp

echo "== live rootfs"
skopeo copy "oci-archive:/work/live.tar" "oci:/work/live-oci:live"; rm -f /work/live.tar
umoci unpack --image /work/live-oci:live /work/bundle
ROOTFS=/work/bundle/rootfs
KVER=$(cd "$ROOTFS/usr/lib/modules" && echo *)
cp "$ROOTFS/usr/lib/modules/$KVER/vmlinuz" "$ISO/images/pxeboot/vmlinuz"
cp "$ROOTFS/usr/lib/modules/$KVER/initramfs-live.img" "$ISO/images/pxeboot/initrd.img"
mksquashfs "$ROOTFS" "$ISO/LiveOS/squashfs.img" -comp zstd -Xcompression-level 19 -b 1M -noappend -no-xattrs \
    -e "$ROOTFS/var/cache" -e "$ROOTFS/var/log"
rm -rf /work/bundle /work/live-oci

echo "== offline os-image store"
# Read-only additional image store: the installer points podman/bootc at it (no loading into RAM)
skopeo copy "oci-archive:/work/os-image.tar" "containers-storage:[overlay@$ISO/oculus-os-image+/work/run]${TARGET_IMGREF}"; rm -f /work/os-image.tar

echo "== UEFI boot files"
cat > /work/grub.cfg <<'GRUB'
set default=0
set timeout=5
search --no-floppy --set=root --label OCULUS-LIVE
menuentry 'Start Oculus Desktop' {
    linux /images/pxeboot/vmlinuz root=live:LABEL=OCULUS-LIVE rd.live.image rd.live.overlay.overlayfs=1 selinux=0 quiet rhgb
    initrd /images/pxeboot/initrd.img
}
menuentry 'Start Oculus Desktop (basic graphics)' {
    linux /images/pxeboot/vmlinuz root=live:LABEL=OCULUS-LIVE rd.live.image rd.live.overlay.overlayfs=1 selinux=0 nomodeset
    initrd /images/pxeboot/initrd.img
}
GRUB
EFI_SRC=/boot/efi/EFI/fedora
cp "$EFI_SRC/shimx64.efi" "$ISO/EFI/BOOT/BOOTX64.EFI"
cp "$EFI_SRC/grubx64.efi" "$ISO/EFI/BOOT/grubx64.efi"
cp "$EFI_SRC/mmx64.efi" "$ISO/EFI/BOOT/mmx64.efi" 2>/dev/null || true
cp /work/grub.cfg "$ISO/EFI/BOOT/grub.cfg"
mkdir -p "$ISO/EFI/fedora" && cp /work/grub.cfg "$ISO/EFI/fedora/grub.cfg"
# El Torito / ESP image carrying the same files
truncate -s 48M /work/efiboot.img
mkfs.fat -F 12 -n OCULUSEFI /work/efiboot.img >/dev/null
mmd -i /work/efiboot.img ::/EFI ::/EFI/BOOT ::/EFI/fedora
mcopy -i /work/efiboot.img "$ISO"/EFI/BOOT/* ::/EFI/BOOT/
mcopy -i /work/efiboot.img /work/grub.cfg ::/EFI/fedora/grub.cfg
cp /work/efiboot.img "$ISO/images/efiboot.img"

echo "== ISO"
xorriso -as mkisofs -o "/out/$ISO_NAME" -V OCULUS-LIVE -J -R -joliet-long -iso-level 3 -rational-rock \
    -eltorito-alt-boot -e images/efiboot.img -no-emul-boot \
    -append_partition 2 0xef /work/efiboot.img -appended_part_as_gpt \
    "$ISO"
