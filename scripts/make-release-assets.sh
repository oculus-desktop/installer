#!/bin/bash
# Turn build outputs into release assets: xz the QCOW2, split anything above GitHub's 2 GiB asset limit,
# and write SHA256SUMS (whole files and parts).
#   scripts/make-release-assets.sh <outdir> <iso> <qcow2>
set -euo pipefail
OUT=${1:?outdir}; ISO=${2:?iso}; QCOW2=${3:?qcow2}
LIMIT=${LIMIT:-1900M}          # parts stay below 2 GiB
mkdir -p "$OUT"
cp "$ISO" "$OUT/oculus-desktop-27.0-x86_64.iso"
xz -T0 -6 -c "$QCOW2" > "$OUT/oculus-desktop-27.0-x86_64.qcow2.xz"
cd "$OUT"

: > SHA256SUMS
for f in oculus-desktop-27.0-x86_64.iso oculus-desktop-27.0-x86_64.qcow2.xz; do
  sha256sum "$f" >> SHA256SUMS                       # checksum of the whole file
  if [ "$(stat -c %s "$f")" -gt $((2000*1024*1024)) ]; then
    split -b "$LIMIT" -d -a 2 "$f" "$f.part"          # reassemble with: cat $f.part* > $f
    sha256sum "$f".part* >> SHA256SUMS
    rm "$f"                                          # only the parts are uploaded
  fi
done
ls -lh
