
# POASLink Flight Controller Firmware

Bare-metal firmware for the Pixhawk 2.4.8 (STM32F427) built for underwater ROV control. Implements a custom binary protocol called POASLink for talking to a ground control station, and handles the full sensor-to-thruster pipeline on-board.

This is a alternative to ardupilot bot for rovs spesiffically instead of a makeshift firmware that was intended for drones

## Hardware

Runs on the **Pixhawk 2.4.8** with an STM32F427VIT6 — Cortex-M4F at 168MHz, hardware FPU, 2MB flash (16KB goes to the PX4 bootloader at `0x08000000`), 192KB RAM + 64KB CCRAM.

Peripherals:
- **IMU**: MPU6000 over SPI
- **Barometer**: MS5611 over I2C (used for depth)
- **8x PWM outputs** for thrusters — 50Hz, 1000–2000µs pulse width
- **USB CDC-ACM** for telemetry
- **UART** at 115200 for debug/telemetry
- **Hardware watchdog** with a 15s timeout

## What it does

- Controls 8 thrusters with a configurable mixing matrix for 6-DOF movement
- Sensor fusion via the Madgwick filter for attitude estimation
- PID loops for depth hold and attitude stabilization
- POASLink protocol for all GCS communication (arm/disarm, mode changes, telemetry)
- Graceful degradation — if a peripheral fails to initialize, the system logs it and keeps running with reduced functionality rather than hard-faulting
- Watchdog management so a hung peripheral doesn't brick the vehicle

## Code structure

The codebase is split deliberately: performance-sensitive stuff (sensor drivers, SPI/I2C, the Madgwick filter) lives in assembly, while anything that doesn't need to be fast is in C for readability and easier maintenance. We've been gradually moving things out of assembly as part of an ongoing cleanup.

**C modules** (`src/*.c`, `include/*.h`):
- `main.c` — init sequence and the main control loop
- `control.c` / `pid.c` — attitude and depth control
- `safety.c` — arming logic and safety checks
- `poaslink.c` — POASLink protocol handler
- `calibration.c` — sensor calibration
- `peripheral_status.c` — tracks which peripherals are alive
- `watchdog.c` — watchdog kick management
- `gpio.c`, `uart.c`, `timer.c`, `pwm.c` — hardware abstractions
- `debug_log.c`, `crc16.c` — utilities

**Assembly modules** (`src/*.s`):
- `startup.s` — vector table and reset handler
- `system.s` — clock setup (168MHz via HSE + PLL)
- `usb.s` / `usb_descriptors.s` — USB CDC-ACM driver
- `spi.s` / `i2c.s` — bus drivers
- `mpu6000.s` / `ms5611.s` — IMU and barometer drivers
- `sensors.s` / `sensor_fusion.s` / `madgwick.s` — sensor pipeline

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for a deeper walkthrough.

## POASLink Protocol

A simple binary framing format:

```
[0xAA] [0x55] [LEN] [MSG_ID] [PAYLOAD...] [CRC16_H] [CRC16_L]
```

**Telemetry (vehicle → GCS):**
| ID | Message |
|----|---------|
| 0x01 | Heartbeat (mode, armed, counter) |
| 0x02 | Attitude (roll, pitch, yaw) |
| 0x03 | Depth (meters) |
| 0x05 | Motor status (PWM values) |
| 0x06 | Raw sensor data |

**Commands (GCS → vehicle):**
| ID | Command |
|----|---------|
| 0x10 | Arm |
| 0x11 | Disarm |
| 0x12 | Manual control (6-DOF thrust) |
| 0x13 | Set mode (Manual / Stabilize / Depth Hold / Auto) |
| 0x16 | Direct motor override (for testing) |

Full spec in [docs/POASLINK_PROTOCOL.md](docs/POASLINK_PROTOCOL.md).

## Building

You'll need the ARM GCC toolchain:

```bash
sudo apt-get install gcc-arm-none-eabi
sudo apt-get install python3  # optional, for APJ packaging
```

```bash
make          # build
make size     # check flash/RAM usage
make clean    # clean build artifacts
```

Outputs land in `build/`:
- `firmware.elf` — ELF with debug symbols
- `firmware.bin` — raw binary for flashing
- `firmware.hex` — Intel HEX
- `firmware.lst` — disassembly listing
- `firmware.map` — linker map

To package for QGroundControl / PX4 uploader:
```bash
python3 create_apj.py build/firmware.bin
```

## Flashing

**With st-flash:**
```bash
st-flash write build/firmware.bin 0x08004000
```

**Via PX4 bootloader:**
```bash
python3 create_apj.py build/firmware.bin
python3 uploader.py --port /dev/ttyACM0 build/firmware.apj
```

Note the flash address — we're loading after the PX4 bootloader, not at the start of flash.

## Testing

Host-side unit tests for the modules that don't need hardware:

```bash
make test-core            # CRC, peripheral status
make test-peripheral-init # peripheral init sequences
make test-poaslink        # protocol encode/decode
make test-control         # PID, safety logic
```

There's also a Renode simulation setup in `renode_test/` that exercises the full boot sequence including bootloader handoff:

```bash
cd renode_test
renode test_full_boot.resc
```

## A few things worth knowing

**Adding new code:** If it doesn't need to be fast, write it in C. Add a header under `include/`, add the `.c` file to `C_SOURCES` in the Makefile. Assembly interfaces are declared in `include/assembly_interfaces.h`.

**Assembly calling convention:** Standard ARM AAPCS — parameters in r0–r3, return in r0, r4–r11 are callee-saved. One important quirk: our assembly sensor functions return **non-zero on success**, which is the opposite of the C errno convention. Don't get bitten by this.

**Watchdog:** The 15s timeout is intentionally generous to survive slow peripheral init. Kick the watchdog before and after each peripheral initialization, in long loops, and in any interrupt handler that might block:
```c
watchdog_kick();
```

**Peripheral failures:** The firmware doesn't panic when something fails to initialize — it marks that peripheral as failed and carries on. Always check before using:
```c
if (is_peripheral_available(g_peripheral_status.imu)) {
    read_sensors();
}
```
And in initialization:
```c
if (ret != 0) {
    g_peripheral_status.imu = PERIPH_STATUS_FAILED;
    g_peripheral_status.imu_error_count++;
    log_error("IMU initialization failed");
    // continues
}
```

## Motor layout

8 thrusters for 6-DOF. Verticals on TIM1, horizontals on TIM2.

**Vertical (TIM1 CH1–4):**
- Motor 0: Front-left (PE9)
- Motor 1: Front-right (PE11)
- Motor 2: Rear-left (PE13)
- Motor 3: Rear-right (PE14)

**Horizontal (TIM2 CH1–4):**
- Motor 4: Front-left (PA0)
- Motor 5: Front-right (PA1)
- Motor 6: Rear-left (PA2)
- Motor 7: Rear-right (PA3)

PWM: 50Hz, 1000–2000µs. 1500µs is neutral (stopped).

## Status LEDs

- **Red** — boot in progress, or error condition
- **Green** — system ready; toggles as a heartbeat
- **Blue** — not yet used

## Project status

Active development. Recent changes have focused on moving non-critical code from assembly to C, making peripheral failures non-fatal, tightening up USB enumeration reliability, and adding better logging throughout. The firmware is functional but expect rough edges.

---

**References**
- [STM32F427 Reference Manual](https://www.st.com/resource/en/reference_manual/dm00031020.pdf)
- [Pixhawk hardware docs](https://docs.px4.io/main/en/flight_controller/pixhawk.html)
- [PX4 Bootloader](https://github.com/PX4/Bootloader)
- [ARM Cortex-M4 Programming Guide](https://developer.arm.com/documentation/ddi0439/b/)