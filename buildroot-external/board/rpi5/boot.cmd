# modify bootargs, load kernel and boot it
# fallback defaults
setenv load_addr ${ramdisk_addr_r}
setenv console "tty2"
setenv loglevel "0"
setenv bootfs 1
setenv rootfs 2
setenv userfs 3
setenv gpio_button "GPIO12"
setenv kernel_img /Image
setenv kernel_bootcmd booti
setenv recoveryfs_initrd "recoveryfs-initrd"
setenv usbstoragequirks "174c:55aa:u,2109:0715:u,152d:0578:u,152d:0579:u,152d:1561:u,174c:0829:u,14b0:0206:u,174c:225c:u,7825:a2a4:u,152d:0562:u,125f:a88a:u,152d:a583:u,152d:a578:u,152d:0583:u"
setenv bootdev_type ${devtype}
setenv bootdev_num ${devnum}
setenv bootdev_found 0
setenv usb_started 0
setenv nvme_scanned 0

# fallback defaults if bootdev context is not provided by U-Boot
if test -z "${bootdev_type}"; then
  setenv bootdev_type mmc
fi
if test -z "${bootdev_num}"; then
  setenv bootdev_num 0
fi

# initialize boot media that needs an explicit scan/start
if test "${bootdev_type}" = "usb"; then
  usb start
  setenv usb_started 1
fi
if test "${bootdev_type}" = "nvme"; then
  nvme scan
  setenv nvme_scanned 1
fi

# if boot device is unknown/not ready, locate boot media explicitly
if test -e ${bootdev_type} ${bootdev_num}:${bootfs} boot.scr; then
  setenv bootdev_found 1
fi
if test ${bootdev_found} -eq 0; then
  if test -e mmc 0:${bootfs} boot.scr; then
    setenv bootdev_type mmc
    setenv bootdev_num 0
    setenv bootdev_found 1
  fi
fi
if test ${bootdev_found} -eq 0; then
  if test -e mmc 1:${bootfs} boot.scr; then
    setenv bootdev_type mmc
    setenv bootdev_num 1
    setenv bootdev_found 1
  fi
fi
if test ${bootdev_found} -eq 0; then
  if test ${nvme_scanned} -eq 0; then
    nvme scan
    setenv nvme_scanned 1
  fi
  if test -e nvme 0:${bootfs} boot.scr; then
    setenv bootdev_type nvme
    setenv bootdev_num 0
    setenv bootdev_found 1
  fi
fi
if test ${bootdev_found} -eq 0; then
  if test ${usb_started} -eq 0; then
    usb start
    setenv usb_started 1
  fi
  if test -e usb 0:${bootfs} boot.scr; then
    setenv bootdev_type usb
    setenv bootdev_num 0
    setenv bootdev_found 1
  fi
fi
if test ${bootdev_found} -eq 0; then
  if test -e usb 1:${bootfs} boot.scr; then
    setenv bootdev_type usb
    setenv bootdev_num 1
    setenv bootdev_found 1
  fi
fi
if test ${bootdev_found} -eq 0; then
  echo "No boot media found"
  reset
fi

# output where we are booting from
if test "${bootdev_type}" = "mmc"; then
  itest.b ${bootdev_num} == 0 && echo "U-boot boot media: SD"
  itest.b ${bootdev_num} == 1 && echo "U-boot boot media: eMMC"
else
  echo "U-boot boot media: ${bootdev_type} ${bootdev_num}"
fi

# import environment from /boot/bootEnv.txt
if test -e ${bootdev_type} ${bootdev_num}:${bootfs} bootEnv.txt; then
  load ${bootdev_type} ${bootdev_num}:${bootfs} ${load_addr} bootEnv.txt
  env import -t ${load_addr} ${filesize}
fi

# test if the gpio button is 0 (pressed) or if .recoveryMode exists in userfs
# or if Image doesn't exist in the root partition
gpio input ${gpio_button}
if test $? -eq 0 -o -e ${bootdev_type} ${bootdev_num}:${userfs} /.recoveryMode -o ! -e ${bootdev_type} ${bootdev_num}:${rootfs} ${kernel_img}; then
  echo "==== STARTING RECOVERY SYSTEM ===="
  # load the initrd file
  load ${bootdev_type} ${bootdev_num}:${bootfs} ${load_addr} ${recoveryfs_initrd}
  setenv rootfs_str "/dev/ram0"
  setenv initrd_addr_r ${load_addr}
  setenv kernel_img "/recoveryfs-Image"
  setenv kernel_bootcmd booti
  setenv kernelfs ${bootfs}
else
  echo "==== NORMAL BOOT ===="
  # get partuuid of root_num
  part uuid ${bootdev_type} ${bootdev_num}:${rootfs} partuuid
  setenv rootfs_str "PARTUUID=${partuuid}"
  setenv initrd_addr_r "-"
  setenv kernelfs ${rootfs}
fi

# load devicetree
fdt addr ${fdt_addr}
fdt get value bootargs /chosen bootargs

# set bootargs
setenv bootargs "dwc_otg.lpm_enable=0 sdhci_bcm2708.enable_llm=0 console=${console} root=${rootfs_str} ro rootfstype=ext4 fsck.repair=yes rootwait rootdelay=5 consoleblank=120 logo.nologo quiet loglevel=${loglevel} init_on_alloc=1 init_on_free=1 slab_nomerge iomem=relaxed net.ifnames=0 usb-storage.quirks=${usbstoragequirks} ${extraargs} ${bootargs}"

# load kernel
load ${bootdev_type} ${bootdev_num}:${kernelfs} ${kernel_addr_r} ${kernel_img}

# boot kernel
${kernel_bootcmd} ${kernel_addr_r} ${initrd_addr_r} ${fdt_addr}

echo "Boot failed, resetting..."
reset
