#!/bin/sh
# Adds Tenda AX12L Pro (RX12L/TX12L/JD12L Pro) support to an OpenWrt 25.12 tree.
# Usage: apply-board.sh <openwrt-dir> <file.dts>
set -eu
T="$1/target/linux/mediatek"; B="$T/filogic/base-files"
once() { # file, exact line to anchor on: must occur exactly once in range
	n=$(grep -cF "$2" "$1" || true); [ "$n" -ge 1 ] || { echo "anchor missing: $2 in $1" >&2; exit 1; }; }
grep -q 'tenda_ax12l-pro' "$T/image/filogic.mk" && { echo "already applied"; exit 0; }
cp "$2" "$T/dts/mt7981b-tenda-ax12l-pro.dts"
cp "$(dirname "$2")/999-mtd-spi-nor-en25qx128a-unlock.patch" "$T/patches-6.12/"

# 1. ports: lan1-lan3 + wan
once "$B/etc/board.d/02_network" 'teralink,tl3020-256mb)'
sed -i '0,/^\tteralink,tl3020-256mb)/s//\ttenda,ax12l-pro|\\\n\tteralink,tl3020-256mb)/' "$B/etc/board.d/02_network"
# 2. MAC addresses
once "$B/etc/board.d/02_network" 'airpi,ap3000m)'
awk '/^mediatek_setup_macs\(\)/{m=1} {print} m && /^\tcase \$board in/ {
 print "\ttenda,ax12l-pro)"; print "\t\tlabel_mac=$(cat /sys/class/net/eth0/address)";
 print "\t\twan_mac=$label_mac"; print "\t\tlan_mac=$(macaddr_add \"$label_mac\" 1)"; print "\t\t;;"; m=0 }' \
 "$B/etc/board.d/02_network" > /tmp/n.$$ && cat /tmp/n.$$ > "$B/etc/board.d/02_network"
W="$B/etc/hotplug.d/ieee80211/11_fix_wifi_mac"
once "$W" 'tplink,fr365-v1)'
awk '/^\ttplink,fr365-v1\)/ { print "\ttenda,ax12l-pro)"; print "\t\taddr=$(cat /sys/class/net/eth0/address)";
 print "\t\t[ \"$PHYNBR\" = \"0\" ] && macaddr_add $addr 2 > /sys${DEVPATH}/macaddress";
 print "\t\t[ \"$PHYNBR\" = \"1\" ] && macaddr_add $addr 3 > /sys${DEVPATH}/macaddress"; print "\t\t;;" } {print}' \
 "$W" > /tmp/n.$$ && cat /tmp/n.$$ > "$W"
# 2a. factory MAC: the kernel has no source for it, so read it from CFG early in boot
M="$B/lib/preinit/10_fix_eth_mac.sh"
once "$M" 'acer,vero-w6m)'
awk '/^\tacer,vero-w6m\)/ { print "\ttenda,ax12l-pro)"; print "\t\taddr=$(mtd_get_mac_ascii CFG TENDA.lan_mac)";
 print "\t\t[ -n \"$addr\" ] && { ip link set dev eth0 down; ip link set dev eth0 address \"$addr\"; ip link set dev eth0 up; }"; print "\t\t;;" } {print}' \
 "$M" > /tmp/n.$$ && cat /tmp/n.$$ > "$M"
grep -q 'tenda,ax12l-pro' "$M"
# 3. sysupgrade: SPI-NOR, not NAND
P="$B/lib/upgrade/platform.sh"
awk '/^platform_do_upgrade\(\)/{u=1} {print}
 u && /^\tcase "\$board" in/ { print "\ttenda,ax12l-pro)"; print "\t\tdefault_do_upgrade \"$1\""; print "\t\t;;"; u=0 }' \
 "$P" > /tmp/n.$$ && cat /tmp/n.$$ > "$P"
rm -f /tmp/n.$$
# 4. image recipe
cat >> "$T/image/filogic.mk" <<'EOF'

define Device/tenda_ax12l-pro
  DEVICE_VENDOR := Tenda
  DEVICE_MODEL := AX12L Pro
  DEVICE_ALT0_VENDOR := Tenda
  DEVICE_ALT0_MODEL := JD12L Pro
  DEVICE_ALT1_VENDOR := Tenda
  DEVICE_ALT1_MODEL := RX12L Pro
  DEVICE_ALT2_VENDOR := Tenda
  DEVICE_ALT2_MODEL := TX12L Pro
  DEVICE_DTS := mt7981b-tenda-ax12l-pro
  DEVICE_DTS_DIR := ../dts
  DEVICE_PACKAGES := kmod-mt7915e kmod-mt7981-firmware mt7981-wo-firmware
  KERNEL_LOADADDR := 0x40000000
  KERNEL_INITRAMFS := kernel-bin | lzma | \
	fit lzma $$(KDIR)/image-$$(firstword $$(DEVICE_DTS)).dtb with-initrd | pad-to 64k
  IMAGE_SIZE := 14656k
  IMAGE/sysupgrade.bin := append-kernel | pad-to 128k | append-rootfs | pad-rootfs | check-size | append-metadata
endef
TARGET_DEVICES += tenda_ax12l-pro
EOF
[ "$(grep -l 'tenda,ax12l-pro' "$P" "$W" "$B/etc/board.d/02_network" | wc -l)" = 3 ]
[ "$(grep -c 'tenda,ax12l-pro' "$P")" = 1 ] && [ "$(grep -c 'tenda,ax12l-pro' "$B/etc/board.d/02_network")" = 2 ]
echo "board support applied"
