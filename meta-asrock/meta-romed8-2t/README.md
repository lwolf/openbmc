# ASRock Rack ROMED8-2T

AST2500 BMC, single-socket SP3 (EPYC 7002/7003). Layer derived from
`meta-romed8hm3`.

## Build

Tested so far: the full `obmc-phosphor-image` builds clean, and `image-bmc`
boots to a login prompt in QEMU (`ast2500-evb,fmc-model=mx66l51235f`).
Not yet tested on hardware.

### Host requirements

- Linux x86_64. Ubuntu 22.04/24.04 or Debian 12 work. Native, a VM, or a
  container with a bind-mounted build dir all work.
- Disk: about 100 GB free for `build/`, downloads and sstate (rm_work keeps
  the peak lower). It ran out at about 30 GB.
- RAM: 16 GB minimum, 32 GB+ is better (Rust/LLVM links are heavy).
- Time: about 3-5 h on 16 cores from cold, 10+ h on 4 cores.
- Run as a normal user. bitbake refuses to run as root.

### Host packages (Ubuntu/Debian)

```sh
sudo apt-get install -y gawk wget git diffstat unzip texinfo gcc \
  build-essential chrpath socat cpio python3 python3-pip python3-pexpect \
  xz-utils debianutils iputils-ping python3-git python3-jinja2 \
  python3-subunit zstd liblz4-tool file locales libacl1
sudo locale-gen en_US.UTF-8
```

### Build

```sh
git clone -b claude/project-thread-ia37kk https://github.com/lwolf/openbmc
cd openbmc
export LANG=en_US.UTF-8
. setup romed8-2t build/romed8-2t

# optional, recommended: lower peak disk, keep caches outside build/
cat >> conf/local.conf <<'CONF'
INHERIT += "rm_work"
DL_DIR = "${TOPDIR}/../../downloads"
SSTATE_DIR = "${TOPDIR}/../../sstate"
CONF

# required: sign with your own key. The in-repo key is public, so the build
# refuses to use it. Keep the key: it signs every later update too.
openssl genrsa -out ~/ROMED8-2T.priv 4096
echo "SIGNING_KEY = \"$HOME/ROMED8-2T.priv\"" >> conf/local.conf

bitbake obmc-phosphor-image
```

To resume after an interruption, re-run the same `bitbake` line. Finished
tasks are reused.

### Output

`build/romed8-2t/tmp/deploy/images/romed8-2t/`:

| File | Use |
|---|---|
| `image-bmc` | full 64 MiB flash image (u-boot + kernel + rootfs + rwfs) |
| `image-u-boot`, `image-kernel`, `image-rofs` | individual partitions |
| `obmc-phosphor-image-romed8-2t.static.mtd.tar` | update tarball for a running OpenBMC |

Check that `image-bmc` is exactly 67108864 bytes before flashing.

### Flashing

Dump the vendor flash first. It is the way back, and it keeps the settings:

```sh
sudo ./socflash_x64 of=vendor.bin       # on the host, over PCIe
sudo ./socflash_x64 if=image-bmc
```

The AMI web UI will not take an OpenBMC image. `socflash` works from the
vendor firmware only: U-Boot in this image closes the bridges it needs, so
going back takes an external SPI programmer. The first 67108864 bytes of the
vendor `.ima` are a raw flash image too (the last 264 bytes are a signature),
but it resets the BMC settings.

IPMI lists no sensors during the first minute after a BMC boot.

## Where the board facts come from

Extracted from the vendor firmware `ROMED8-2T(03.08.00)BMC.zip`
(AMI MegaRAC SP-X, 64 MiB `.ima`): its kernel DTB, `IPMI.conf`,
`libipmipar.so` (sensor/I2C tables) and `libipmipdk.so` (GPIO use).

| Item | Value | Source |
|---|---|---|
| BMC flash | 64 MiB SPI-NOR on FMC CS0 | `.ima` size |
| DRAM | 512 MiB | vendor DTB `memory` |
| Console | UART5, 115200 | vendor DTB |
| eth0 | MAC0, RGMII1 + MDIO1, dedicated PHY | vendor DTB pinctrl |
| eth1 | MAC1, NC-SI to X550-AT2 | `NCSI_DEFAULT_INTERFACE=eth1` |
| MAC addresses | FRU EEPROM 0x3f80 (eth0), 0x3f88 (eth1) | `libasrrcmds.so` |
| FRU EEPROM | i2c7 @ 0x51, 16-bit addressing | `libasrrglobal.so` |
| NCT6779D SIO | i2c1 @ 0x2d (CPU temp via its TSI bank) | `libipmipar.so` |
| Mux | i2c1 PCA9545A @ 0x70: ch1 W83773G @ 0x4c (Onboard LAN temp), ch2/ch3 M.2 NVMe-MI @ 0x6a | `libipmipar.so` |
| Mux | i2c7 PCA9545 @ 0x70: ch0 DIMM A-D, ch1 DIMM E-H temps @ 0x18/1a/1c/1e | `libipmipar.so` |
| PSU PMBus | i2c2 @ 0x58, 0x59 | `libipmipar.so` |
| IPMB | i2c8 | `IPMI.conf` |
| Fans | 7 headers, two tachs each: FAN1 1/9, FAN2 2/10, FAN3 0/8, FAN4 3/11, FAN5 4/12, FAN6 5/13, FAN7 6/14 | `libipmipar.so` symbols |
| ADC | channels 0-14 in use | `libipmipar.so` symbols |
| Power button out | GPIOD1 (D0 = button in, passthrough) | `PDK_PowerOnChassis` |
| Reset out | GPIOD3 | `PDK_ResetChassis` |
| BMC_READY | GPIOJ0 | `bmcready` |
| BIOS SPI mux | GPIOJ1 | `libbiosfw.so` |
| SMI | GPIOAB3 | `TriggerSMI` |
| PROCHOT | GPIOAA2/AA3 | `ASRR_CPUProcHotTask` |
| Host BIOS | 32 MiB, magic `aa55aa55` at 0x20000 | BIOS 4.30 image |
| Power good | GPIOAB1, high = host on | `PDK_GetPSGood`, `PDK_PowerOffChassis` |
| Heartbeat LED | GPIOH6 | `ASRR_HeartBeatLEDTask` |
| System fault LED | GPIOZ2 | `ASRR_SystemLedControlTask` |

These GPIO numbers match the ROMED8HM3 line names exactly, so the rest of
the ROMED8HM3 GPIO map was reused.

## Sensors and fan control

`romed8-2t.json` (entity-manager) matches the FRU board product name
`ROMED8-2T`. ADC scaling, tach order, I2C addresses and limits come from the
vendor firmware; the ADC factors reproduce the vendor readings within 1%.

`phosphor-pid-control` runs one zone and gives all seven PWM outputs the same
duty, so it does not matter which PWM drives which header:

- CPU temperature follows the vendor's default table: 30% below 40 C, 70% at
  65 C, 100% from 90 C. The DIMM and LAN temperatures can only raise the duty.
- The duty is 100% while the CPU temperature is missing or below 10 C (the
  register reads 0 until the CPU is up), while the host is off, and when no
  configuration matches.
- FAN1 to FAN4 must be fitted: a missing or stopped one means 100%. For other
  fan setups change `Inputs` of the `Fan Pwm` entries.
- The fans go to 100% when the daemon stops or crashes.

Not covered: PMBus PSUs (none fitted to test with) and the TEMP_TR1/TR2
thermistor inputs.

## Verify on hardware

Before flashing, capture from the vendor BMC (needed for rollback and to
fill gaps):

- [ ] Full SPI dump of the BMC flash (`flashrom` with a clip, or
      `socflash` backup). This is the way back to the current vendor firmware
      and its settings.
- [x] `ipmitool mc info`: manufacturer 49622, product ID 4096 (0x1000),
      vendor firmware 2.08; product ID set in `dev_id.json`
- [x] `ipmitool fru print`, `ipmitool sdr elist` (see below)

Checked against the vendor BMC (firmware 2.08) over IPMI, read-only:

- I2C (single-byte reads with Master Write-Read, empty addresses NAK):
  i2c1 0x2d (NCT6779D) and 0x70 (mux) answer, 0x4c does not (so the
  W83773G is behind the mux); i2c7 0x51 (EEPROM) and 0x70 (mux) answer;
  i2c2 0x58/0x59 NAK (no PMBus PSU fitted, PSU sensors read "ns").
- SDR: 15 voltage rails (3VSB, 5VSB, VCPU, VSOC, VCCM ABCD/EFGH,
  VPPM ABCD/EFGH, 1.8VSB, 1.8V, LAN_0.83V, BAT, 3V, 5V, 12V), consistent
  with ADC 0-14; FAN1-7 plus FAN1_2-FAN7_2; 8 DIMM temps (DDR4A-H);
  CPU, MB, Card Side, Onboard LAN temps; TEMP_TR1/TR2 thermistor inputs.
- FRU over IPMI is 2048 bytes and does not contain the MACs, so the
  0x3f80/0x3f88 MAC offsets are still unverified.
- LAN: only channels 1 and 8 exist, and only channel 1 returns `lan print`
  (eth0 MAC 9c:6b:00:b6:a2:8a). SOL is enabled at 115200.

After first boot of OpenBMC:

- [ ] Serial console on UART5 (BMC debug header) works
- [ ] eth0 (dedicated port) gets a link and the right MAC
- [ ] eth1 NC-SI: link via X550 port, package/channel 0
- [ ] `i2cdetect` on buses 1, 2, 7, 8 matches the table above
- [ ] CPU, MB, Card Side, Onboard LAN and DIMM temperatures match the vendor's
      (MB Temp is assumed to be AUXTIN1)
- [ ] Fans slow down with the host idle and speed up under load
- [ ] BAT reads about 3 V (`HWM_BAT_EN` polarity)
- [ ] Fan PWM channel per header (PWM0-6 assumed), tach order
- [ ] ADC channel to rail mapping (3VSB, 5VSB, VCPU, VSOC, VCCM, VPPM, 1.8V...)
- [ ] Power on/off/reset via `obmcutil` / Redfish
- [ ] PowerOk (`PWRGD_OUT`, AB1) reads 1 with the host on, as the vendor code
      expects; POST complete (B0) polarity
- [ ] Heartbeat LED (H6), fault LED (Z2)
- [ ] Host console / SOL: vuart at 0x2f8 vs the vendor UART route
- [ ] KCS3 at 0xca2 works with the host `ipmi_si` driver
- [ ] POST codes on port 0x80
- [ ] BIOS update via `bios-update` (BMC_PCH_BIOS_CS_N mux)
- [ ] KVM (video engine) and USB virtual media

## Not done yet

- PMBus PSU sensors
- Upstreaming the device tree to the kernel
