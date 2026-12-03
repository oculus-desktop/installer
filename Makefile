IMAGE  ?= ghcr.io/oculus-desktop/os-image:latest
BIB    ?= quay.io/centos-bootc/bootc-image-builder:latest
OUT    ?= $(CURDIR)/output
ROOTFS ?= btrfs
KVM    := $(shell test -w /dev/kvm && echo "-enable-kvm -cpu host")

define bib
	mkdir -p $(OUT)
	# BIB reads the root container storage and never pulls the target image itself,
	# so refresh it first (set PULL=0 to build from a local image, e.g. localhost/os-image).
	$(if $(filter 0,$(PULL)),,sudo podman pull $(IMAGE))
	sudo podman run --rm --privileged --pull=newer --security-opt label=type:unconfined_t \
	  -v $(CURDIR)/config.toml:/config.toml:ro \
	  -v $(OUT):/output \
	  -v /var/lib/containers/storage:/var/lib/containers/storage \
	  $(BIB) --type $(1) --rootfs $(ROOTFS) --config /config.toml $(IMAGE)
endef

.PHONY: qcow2 iso raw run-vm

qcow2:
	$(call bib,qcow2)

iso:
	$(call bib,anaconda-iso)

raw:
	$(call bib,raw)

run-vm: output/qcow2/disk.qcow2
	qemu-system-x86_64 -m 4G -smp 4 -machine q35 $(KVM) \
	  -bios /usr/share/edk2/ovmf/OVMF_CODE.fd \
	  -drive file=output/qcow2/disk.qcow2,format=qcow2 \
	  -device virtio-vga -nic user,model=virtio

output/qcow2/disk.qcow2:
	@echo "Run 'make qcow2' first" && exit 1
