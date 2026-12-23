#!/bin/bash
set -ex
mkdir /output -p
if command -v apt ; then
    apt update
    apt install git grub-pc-bin grub-efi grub-efi-ia32-bin squashfs-tools mtools xorriso rdfind -y
fi
function create_firmware_squashfs(){
    variant=$1
    if [ ! -f /tmp/linux-firmware.tar.gz ] ; then
        wget https://gitlab.com/kernel-firmware/linux-firmware/-/archive/main/linux-firmware-main.tar.gz -O /tmp/linux-firmware.tar.gz
    fi
    fw_work="$(mktemp -d)"
    mkdir -p "$fw_work/src" "$fw_work/root"
    tar -xf /tmp/linux-firmware.tar.gz -C "$fw_work/src"
    (
        cd "$fw_work"/src/linux-firmware-*
        echo > check_whence.py
        make install dedup DESTDIR="$fw_work/root"
    )
    sqfs_opts=(-b 1048576 -noappend)
    if [[ "$COMPRESS" == "gzip" ]] ; then
        sqfs_opts+=(-comp gzip)
    elif [[ "$COMPRESS" != "none" ]] ; then
        sqfs_opts+=(-comp xz -Xdict-size 100%)
    fi
    mksquashfs "$fw_work/root/lib/firmware" isowork/live/firmware.squashfs "${sqfs_opts[@]}"
    rm -rf "$fw_work"
    # create firmware iso with firmware.squashfs in live/
    rm -f "/output/turkmen-$variant-firmware.iso"
    grub-mkrescue -o "/output/turkmen-$variant-firmware.iso" isowork \
        --fonts="" --locales="" --compress=gz \
        --install-modules="linux normal fat all_video"
}
function build(){
    variant=$1
    if [ ! -d $variant ] ; then
        git clone https://codeberg.org/turkmen-linux/mkiso $variant
    fi
    cd $variant
    if [ -f ../profiles/$variant.sh ] ; then
        install  ../profiles/$variant.sh custom
    fi
    if [ -f ../common.sh ] ; then
        cat ../common.sh >> custom
    fi
    bash -ex mkiso.sh
    mv turkmen.iso /output/turkmen-$variant.iso
    mount -t proc proc rootfs/proc
    echo "####" $variant "####" > /output/turkmen-$variant.revdep-rebuild
    chroot rootfs ymp rbd --no-color 2>/dev/null | tee -a /output/turkmen-$variant.revdep-rebuild
    umount -lf rootfs/proc
    create_firmware_squashfs $variant
    cd ..
}
variant="$1"
# for flatpak
export OSTREE_BOOTID="$RANDOM"
#export COMPRESS="xz"
build $variant

