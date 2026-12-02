# Netduma R2: USB WAN (Android/iPhone tethering, LTE/5G modems)

Kernel for the **Netduma R2** (MT7621, DumaOS / OpenWrt `r0+11696`, Linux 4.14.156)
with USB host and USB networking built in, plus scripts that use a USB modem as
a backup or primary WAN. The stock DumaOS rootfs is kept as is; only the
`kernel` partition is replaced.

Ядро для **Netduma R2** с USB-хостом и USB-сетью, и скрипты, которые используют
телефон / USB-модем как резервный или основной WAN. Rootfs DumaOS не трогается,
меняется только раздел `kernel`.

## Hardware

![Netduma R2 board internals (MT7621)](docs/images/netduma-r2-board-internals.jpg)

Opened Netduma R2 case: main PCB, antenna pigtails, and wires to an external board.

## Почему нужно новое ядро

Разбор стоковой прошивки:

| | |
|---|---|
| DTS | `xhci@1E1C0000` (`mediatek,mt8173-xhci`) уже `okay` — менять не нужно |
| USB в ядре | нет (ни usbcore, ни xhci) |
| USB-модули в rootfs | нет |
| Экспорт символов | урезан (`TRIM_UNUSED_KSYMS`, 1878 символов): нет `dma_pool_*`, `clk_*`, `pm_runtime_*` — внешние `kmod-usb-*` к стоковому ядру не загрузятся |

## Что в ядре

- Сборка: OpenWrt `a9b9592196` (последний коммит с 4.14.156), GCC 8.3.0 как у стока.
- Built-in: usbcore, xhci-mtk, usbnet, `rndis_host`, `cdc_ether`, `cdc_eem`, `cdc_ncm`,
  `huawei_cdc_ncm`, `cdc_mbim`, `qmi_wwan`, `cdc-wdm`, `ipheth`.
- Как в стоке (восстановлено по kallsyms): built-in netfilter core (conntrack, nat,
  x_tables, ip_tables, nfnetlink*, ряд xt_*), crc32c, FPU emulator, `PROC_PAGE_MONITOR`,
  `STACKTRACE`, pstore+lz4. Экспорт символов не урезан.
- Портирован патч Netduma: атрибут swconfig `flow_ctl` (его использует `/sbin/r2_fixes_script`);
  машинный код совпадает со стоком.
- DTB — стоковый R2 (`dts/netduma-r2.dts`, компилируется побайтно в оригинал).

### Совместимость со стоковой прошивкой

- все экспорты стокового ядра присутствуют, все импорты стоковых `.ko` резолвятся;
- 128 стоковых модулей совпадают по коду с пересобранными (layout структур совпадает);
- код NAND/MTD/mtdsplit (319 функций) и UBI/UBIFS (373) идентичен стоку;
- отличаются только `nf_flow_table`, `xt_FLOWOFFLOAD`, `nf_conntrack_rtcache` (правки Netduma
  внутри модулей; offload в DumaOS выключен);
- не перенесён внутренний патч Netduma `nf_conntrack_data_*` (внешних пользователей нет);
- `nls_base.ko` из rootfs не грузится (NLS теперь built-in) — безвредно.

Проверено на железе: DumaOS, Wi-Fi (mt76), iptables/QoS, Xiaomi (RNDIS), ZTE MU5001 (RNDIS).

## Файлы

| Путь | Что |
|---|---|
| `bin/r2-usb-uImage.bin` | uImage (load/entry `0x80001000`), для TFTP-загрузки в RAM |
| `bin/r2-usb-kernel-4M.bin` | то же, дополнено нулями до 4 MiB — для записи в `kernel` |
| `kernel/r2-usb-kernel.patch` | изменения дерева OpenWrt (config + `flow_ctl`) |
| `kernel/openwrt.config` | `.config` OpenWrt |
| `kernel/build.sh`, `chroot.sh`, `pack.sh` | полная пересборка (Ubuntu 18.04 chroot) |
| `dts/netduma-r2.dts` | DTS стокового R2 |
| `usbwan/files/` | скрипты USB-WAN для роутера |
| `mu5001/usb-rndis.sh` | RNDIS по умолчанию для ZTE MU5001 (нужен soft-root) |
| `tools/` | разбор дампов: UBI, ksymtab, kallsyms, сравнение модулей/функций |

## Перед прошивкой

Нужны UART (57600 8N1) и **свой дамп** всех mtd (особенно `kernel`/mtd4).
Раздел `kernel` — 4 MiB перед UBI (`0x400000` от начала `firmware`); пишется только он.

### 1. Тест без записи во флеш

U-Boot (MediaTek 1.1.3) → пункт **4** (командная строка):

```
setenv ipaddr 192.168.77.10
setenv serverip 192.168.77.2
tftpboot 0x80a00000 r2-usb-uImage.bin
bootm 0x80a00000
```

Пункт **1** (TFTP в RAM) тоже работает, но поля ввода не стирают значение по
умолчанию — сначала удалить его Backspace'ом.

Проверить: `dmesg | grep -i xhci`, `ls /sys/bus/usb/devices`, `lsmod`, Wi-Fi, UI.

### 2. Запись

```sh
mtd write /tmp/r2-usb-kernel-4M.bin kernel
sha256sum /dev/mtd4ro    # должен совпасть с bin/SHA256SUMS.txt
```

### Откат

- есть шелл: `mtd write stock-kernel-mtd4.bin kernel` (свой дамп mtd4);
- ядро не грузится: U-Boot → TFTP в RAM стокового uImage → затем `mtd write`.

## USB-WAN (`usbwan`)

```sh
tar -C usbwan/files -cf - . | ssh root@router 'tar -xf - -C / && /etc/init.d/usbwan enable && usbwan backup'
```

- `usbwan backup` (по умолчанию) — основной кабельный WAN; если через него нет интернета
  (пинг каждые 10 с), маршрут уходит на USB, при восстановлении — обратно;
- `usbwan primary` — всегда через USB, если подключён; `usbwan off`; `usbwan status`;
- интерфейс `usbwan` (DHCP) в firewall-зоне `wan` (NAT), `network.wan.metric=10`;
- hotplug привязывает `usbwan` к любому RNDIS/ECM/NCM/EEM/MBIM/ipheth-интерфейсу;
- Android выключает USB-модем при пропадании питания USB (перезагрузка роутера) —
  включить заново на телефоне.

QoS и гео-фильтр DumaOS привязаны к `eth0.2`; трафик через USB идёт мимо них.

## ZTE MU5001

Прошивка стартует как CD-ROM (`19d2:1225`) и включает RNDIS (`19d2:1403`) только по
запросу Windows. `mu5001/usb-rndis.sh` (кладётся в `/etc_rw/`, запуск из soft-root-хука):

- если хост ~15 с держит CD-ROM (Linux) — делает то же переключение, что прошивка для Windows;
- кабель A→C в некоторых портах определяется как Type-C «Debug Accessory» (питание есть,
  данных нет) — принудительно включает peripheral-режим DWC3;
- зависшая энумерация (`error -71`) — переподключает контроллер;
- добавляет `rndis0` в `bridge0` (хост получает DHCP от MU5001).

## Лицензии

Ядро и патчи — GPLv2 (Linux/OpenWrt). Скрипты — MIT. Проприетарные части прошивки
DumaOS/Netduma и дампы в репозиторий не входят.
