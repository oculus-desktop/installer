IMAGE  ?= ghcr.io/oculus-desktop/os-image:latest
BIB    ?= quay.io/centos-bootc/bootc-image-builder:latest
OUT    ?= $(CURDIR)/output
ROOTFS ?= btrfs
# Derived from VERSION_ID in the image (scripts/image-version.sh) once it has been pulled; override with ISO_NAME=
ISO_NAME   ?= $(shell scripts/image-version.sh $(IMAGE)).iso
KVM    := $(shell test -w /dev/kvm && echo "-enable-kvm -cpu host")
OVMF   ?= /usr/share/edk2/ovmf/OVMF_CODE.fd

# bootc-image-builder reads the root container storage and never pulls the image itself, so refresh it
# first (PULL=0 builds from a local image, e.g. IMAGE=localhost/os-image:dev).
define bib
	mkdir -p $(OUT)
	$(if $(filter 0,$(PULL)),,sudo podman pull $(IMAGE))
	sudo podman run --rm --privileged --pull=newer --security-opt label=type:unconfined_t \
	  -v $(CURDIR)/$(2):/config.toml:ro \
	  -v $(OUT):/output \
	  -v /var/lib/containers/storage:/var/lib/containers/storage \
	  $(BIB) --type $(1) --rootfs $(ROOTFS) --config /config.toml $(IMAGE)
endef

.PHONY: iso qcow2 dev-qcow2 raw sums run-vm run-iso

# Live installer ISO (Try / Install, offline os-image embedded)
iso:
	IMAGE=$(IMAGE) OUT=$(OUT)/iso $(if $(filter command line environment,$(origin ISO_NAME)),ISO_NAME=$(ISO_NAME)) scripts/build-live-iso.sh $(OUT)/iso

# Release VM disk image: no user, first boot runs initial setup
qcow2:
	$(call bib,qcow2,config.toml)

# Local test VM disk with a known oculus/oculus login. NEVER publish this.
dev-qcow2:
	$(call bib,qcow2,config.dev.toml)

raw:
	$(call bib,raw,config.toml)

sums:
	cd $(OUT) && sha256sum *.iso *.qcow2.xz > SHA256SUMS

run-vm: $(OUT)/qcow2/disk.qcow2
	qemu-system-x86_64 -m 4G -smp 4 -machine q35 $(KVM) \
	  -drive if=pflash,format=raw,readonly=on,file=$(OVMF) \
	  -drive file=$(OUT)/qcow2/disk.qcow2,format=qcow2 \
	  -device virtio-vga -nic user,model=virtio

# Boot the Live ISO with a blank 32 GiB target disk
run-iso: $(OUT)/iso/$(ISO_NAME)
	test -f $(OUT)/target.qcow2 || qemu-img create -f qcow2 $(OUT)/target.qcow2 32G
	qemu-system-x86_64 -m 8G -smp 4 -machine q35 $(KVM) \
	  -drive if=pflash,format=raw,readonly=on,file=$(OVMF) \
	  -drive file=$(OUT)/iso/$(ISO_NAME),media=cdrom,format=raw \
	  -drive file=$(OUT)/target.qcow2,format=qcow2,if=virtio \
	  -device virtio-vga -nic user,model=virtio
