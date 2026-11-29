#!/bin/sh
# Hosts without the ZTE/Windows switch request (Linux routers) leave the MU5001
# on its install CD-ROM (19d2:1225). If a host stays on the CD-ROM for ~15 s,
# do the same switch the firmware does for Windows (19d2:1403, rndis_gsi) and
# bridge rndis0 into bridge0 so the host gets DHCP from the MU5001.

G=/sys/kernel/config/usb_gadget/g1
CDROM_PID=0x1225
DWC=/sys/bus/platform/devices/a600000.ssusb
waited=0
detached=0
stuck=0

sleep 15
while true; do
	state="$(cat /sys/class/udc/*/state 2>/dev/null)"

	# USB-A ports via some cables/adapters are detected as a Type-C "Debug
	# Accessory": VBUS is present but the controller never enters device mode.
	if [ "$(cat /sys/class/power_supply/usb/online 2>/dev/null)" = "1" ] && [ "$state" = "not attached" ]; then
		detached=$((detached + 1))
		if [ $detached -ge 2 ] && [ "$(cat $DWC/mode)" != "peripheral" ]; then
			echo peripheral > $DWC/mode
			logger -t usb-rndis "VBUS present but not attached, forced peripheral mode"
		fi
	else
		detached=0
	fi

	# Enumeration that got stuck half way (host gave up with -71) never recovers
	# on its own; re-attach the controller.
	case "$state" in
		default|powered|addressed) stuck=$((stuck + 1)) ;;
		*) stuck=0 ;;
	esac
	if [ $stuck -ge 4 ]; then
		echo none > $DWC/mode
		sleep 2
		echo peripheral > $DWC/mode
		logger -t usb-rndis "USB stuck in '$state', re-attached"
		stuck=0
	fi

	if [ "$(cat $G/idProduct)" = "$CDROM_PID" ] && [ "$state" = "configured" ]; then
		waited=$((waited + 1))
		if [ $waited -ge 3 ]; then
			echo 0x19d2 > $G/idVendor
			echo 0x1403 > $G/idProduct
			/sbin/usb/compositions/usb_switch 0x0001 rndis_gsi "$(cat $G/strings/0x409/serialnumber)" null
			logger -t usb-rndis "host kept CD-ROM, switched USB to RNDIS (19d2:1403)"
			waited=0
		fi
	else
		waited=0
	fi
	for d in rndis0 ecm0; do
		[ -d /sys/class/net/$d ] || continue
		[ -d /sys/class/net/$d/brport ] || brctl addif bridge0 $d 2>/dev/null
		ifconfig $d up 2>/dev/null
	done
	sleep 5
done
