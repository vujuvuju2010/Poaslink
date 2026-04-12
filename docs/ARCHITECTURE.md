# Firmware Architecture

## Overview

This document describes the architecture of the POASLink flight controller firmware for the STM32F427 (Pixhawk 2.4.8). The firmware implements a hybrid C/Assembly approach optimized for both maintainability and performance in underwater ROV control applications.

## Design Philosophy

The architecture follows these core principles:

1. **Stability First**: Graceful degradation on peripheral failures with comprehensive error handling
2. **Performance Preservation**: Keep time-critical sensor and driver code in assembly
3. **Maintainability**: Implement control logic, protocols, and initialization in C
4. **Bootloader Compatibility**: Maintain compatibility with PX4 bootloader at 0x08000000-0x08004000

## System Architecture

### Layered Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    Application Layer (C)                     │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │  Main Loop   │  │   Control    │  │   Safety     │      │
│  │   (main.c)   │  │  (control.c) │  │  (safety.c)  │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │     PID      │  │  POASLink    │  │ Calibration  │      │
│  │   (pid.c)    │  │ (poaslink.c) │  │(calibration.c)│     │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                  Hardware Abstraction (C)                    │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │   Watchdog   │  │     GPIO     │  │     UART     │      │
│  │ (watchdog.c) │  │   (gpio.c)   │  │   (uart.c)   │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │     PWM      │  │    Timer     │  │  Debug Log   │      │
│  │   (pwm.c)    │  │  (timer.c)   │  │(debug_log.c) │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐                        │
│  │ Periph Status│  │    CRC16     │                        │
│  │(periph_stat.c)│ │  (crc16.c)   │                        │
│  └──────────────┘  └──────────────┘                        │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│            Performance-Critical Drivers (Assembly)           │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │     USB      │  │     SPI      │  │     I2C      │      │
│  │   (usb.s)    │  │   (spi.s)    │  │   (i2c.s)    │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │   MPU6000    │  │   MS5611     │  │   Sensors    │      │
│  │ (mpu6000.s)  │  │  (ms5611.s)  │  │ (sensors.s)  │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐                        │
│  │ Sensor Fusion│  │   Madgwick   │                        │
│  │(sensor_fusion.s)│ (madgwick.s) │                        │
│  └──────────────┘  └──────────────┘                        │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                System Layer (Assembly)                       │
│  ┌──────────────┐  ┌──────────────┐                        │
│  │   Startup    │  │    System    │                        │
│  │  (startup.s) │  │  (system.s)  │                        │
│  └──────────────┘  └──────────────┘                        │
└─────────────────────────────────────────────────────────────┘
```

## Memory Map

### Flash Layout
```
0x08000000 ┌─────────────────────┐
           │  PX4 Bootloader     │  16KB
0x08004000 ├─────────────────────┤
           │  Vector Table       │
           │  Firmware Code      │
           │  .text section      │
           ├─────────────────────┤
           │  .rodata section    │
           │  (constants)        │
           ├─────────────────────┤
0x0819C    │  Firmware Descriptor│  (APDesc00 magic)
           ├─────────────────────┤
           │  Remaining Flash    │
0x081FFFFF └─────────────────────┘  2MB total
```

### RAM Layout
```
0x20000000 ┌─────────────────────┐
           │  .data section      │  Initialized data
           ├─────────────────────┤
           │  .bss section       │  Zero-initialized
           ├─────────────────────┤
           │  Heap               │
           ├─────────────────────┤
           │  Stack              │  (grows down)
0x2002FFFF └─────────────────────┘  192KB SRAM

0x10000000 ┌─────────────────────┐
           │  CCRAM              │  64KB (DMA-inaccessible)
0x1000FFFF └─────────────────────┘  For time-critical data
```

## Boot Sequence

### Initialization Flow

```
PX4 Bootloader
      │
      ├─ Check for firmware update
      ├─ Verify firmware descriptor
      ├─ Start IWDG watchdog (~5s timeout)
      │
      └─> Jump to 0x08004000
            │
            ▼
      startup.s
            │
            ├─ Setup vector table (VTOR = 0x08004000)
            ├─ Configure clocks (168MHz from HSE+PLL)
            ├─ Enable FPU
            ├─ Initialize .data and .bss sections
            │
            └─> Call main()
                  │
                  ▼
            main.c: system_initialize()
                  │
                  ├─ 1. Kick watchdog (inherited from bootloader)
                  ├─ 2. GPIO init → Kick watchdog
                  ├─ 3. UART init → Kick watchdog
                  ├─ 4. USB init + wait enumeration (500ms) → Kick watchdog
                  ├─ 5. SPI init → Kick watchdog
                  ├─ 6. I2C init → Kick watchdog
                  ├─ 7. PWM init → Kick watchdog
                  ├─ 8. IMU init (MPU6000) → Kick watchdog
                  ├─ 9. Barometer init (MS5611) → Kick watchdog
                  ├─ 10. Sensor calibration → Kick watchdog
                  ├─ 11. Control + Safety init
                  ├─ 12. POASLink protocol init
                  ├─ 13. Timer init (100Hz control tick)
                  ├─ 14. Watchdog init (15s timeout)
                  │
                  └─> Enter main loop (100Hz)
```

### Watchdog Strategy

The firmware implements a two-phase watchdog approach:

1. **Boot Phase**: PX4 bootloader starts IWDG with ~5s timeout
   - Firmware must kick watchdog immediately on entry
   - Strategic kicks after each peripheral initialization

2. **Runtime Phase**: Firmware reconfigures IWDG to 15s timeout
   - Allows for slower operations (USB enumeration, calibration)
   - Main loop kicks watchdog every 10ms (100Hz)
   - Interrupt handlers kick if execution time > 1s

## Core Components

### 1. Peripheral Status Tracking

**Purpose**: Track initialization state and health of all peripherals for graceful degradation.

**Implementation**: `src/peripheral_status.c`, `include/peripheral_status.h`

**Status States**:
- `PERIPH_STATUS_UNINITIALIZED` (0): Not yet initialized
- `PERIPH_STATUS_INITIALIZING` (1): Currently initializing
- `PERIPH_STATUS_OK` (2): Fully functional
- `PERIPH_STATUS_FAILED` (3): Initialization failed, unavailable
- `PERIPH_STATUS_DEGRADED` (4): Partially functional (e.g., USB timeout)

**Global Structure**:
```c
typedef struct {
    peripheral_status_enum_t gpio;
    peripheral_status_enum_t uart;
    peripheral_status_enum_t usb;
    peripheral_status_enum_t spi;
    peripheral_status_enum_t i2c;
    peripheral_status_enum_t pwm;
    peripheral_status_enum_t imu;
    peripheral_status_enum_t barometer;
    peripheral_status_enum_t timer;
    
    uint32_t gpio_error_count;
    uint32_t uart_error_count;
    // ... error counters for diagnostics
    
    uint32_t gpio_last_ok;
    uint32_t uart_last_ok;
    // ... timestamps of last successful operation
} peripheral_status_t;

extern peripheral_status_t g_peripheral_status;
```

**Usage Pattern**:
```c
// During initialization
ret = gpio_init();
if (ret != 0) {
    g_peripheral_status.gpio = PERIPH_STATUS_FAILED;
    g_peripheral_status.gpio_error_count++;
    log_error("GPIO initialization failed");
    // Continue with other peripherals
}

// Before using peripheral
if (is_peripheral_available(g_peripheral_status.imu)) {
    read_sensors();
}
```

### 2. Main Control Loop

**Implementation**: `src/main.c`

**Loop Frequency**: 100Hz (10ms period)

**Loop Structure**:
```c
while (1) {
    watchdog_kick();                    // Always first
    loop_counter++;
    
    poaslink_update();                  // 100Hz: Process commands
    
    if (is_peripheral_available(g_peripheral_status.imu)) {
        read_sensors();                 // 100Hz: Read IMU + baro
    }
    
    control_loop();                     // 100Hz: PID control
    safety_check();                     // 100Hz: Safety checks
    update_thrusters();                 // 100Hz: Motor outputs
    
    if ((loop_counter % 10) == 0) {     // 10Hz: Telemetry
        poaslink_send_attitude();
        poaslink_send_depth();
    }
    
    if ((loop_counter % 100) == 0) {    // 1Hz: Heartbeat
        poaslink_send_heartbeat();
        gpio_toggle_led(LED_GREEN);
    }
    
    if ((loop_counter % 20) == 0) {     // 5Hz: Debug logging
        log_sensors();
        log_motors();
    }
    
    wait_control_tick();                // Block until next 10ms tick
}
```

### 3. C/Assembly Interface

**Interface Definition**: `include/assembly_interfaces.h`

**Calling Convention**: ARM AAPCS (standard C ABI)
- Parameters: r0-r3 (additional on stack)
- Return value: r0
- Preserved: r4-r11, sp, lr
- Scratch: r0-r3, r12

**Important Note**: Assembly sensor functions return **non-zero on SUCCESS** (opposite of C errno convention). All call sites are tagged with `[ASM_CONV]` comment.

**Example Interface**:
```c
// USB driver (usb.s)
extern int usb_init(void);
extern int usb_send_data(const uint8_t* data, uint32_t length);
extern int usb_is_ready(void);

// Sensor drivers (mpu6000.s, ms5611.s)
extern int mpu6000_init(void);  // Returns non-zero on SUCCESS
extern void mpu6000_read_all(void);

// Sensor data accessors (sensors.s)
extern void get_attitude(float* roll, float* pitch, float* yaw);
extern void get_velocity(float* vx, float* vy, float* vz);
extern float get_depth(void);
```

### 4. Clock Configuration

**Implementation**: `src/system.s`

**Configuration**:
- External crystal: 8MHz HSE
- PLL configuration: 8MHz × 336 ÷ 2 = 168MHz
- AHB prescaler: /1 → 168MHz
- APB1 prescaler: /4 → 42MHz (timers: 84MHz)
- APB2 prescaler: /2 → 84MHz (timers: 168MHz)
- Flash latency: 5 wait states @ 168MHz

**Clock Tree**:
```
HSE (8MHz)
    │
    └─> PLL ×336 ÷2 = 168MHz (SYSCLK)
            │
            ├─> AHB (/1) = 168MHz
            │       │
            │       ├─> Cortex-M4 core
            │       ├─> DMA
            │       └─> Memory
            │
            ├─> APB1 (/4) = 42MHz
            │       │
            │       ├─> TIM2-7, TIM12-14 (×2 = 84MHz)
            │       ├─> USART2-3, UART4-5
            │       └─> I2C1-3, SPI2-3
            │
            └─> APB2 (/2) = 84MHz
                    │
                    ├─> TIM1, TIM8-11 (×2 = 168MHz)
                    ├─> USART1, USART6
                    ├─> SPI1, SPI4-6
                    └─> ADC1-3
```

## 8-Motor Thruster Configuration

### Motor Layout

**Vertical Thrusters** (TIM1 CH1-4):
- Motor 0: Front-Left Vertical (PE9)
- Motor 1: Front-Right Vertical (PE11)
- Motor 2: Rear-Left Vertical (PE13)
- Motor 3: Rear-Right Vertical (PE14)

**Horizontal Thrusters** (TIM2 CH1-4):
- Motor 4: Front-Left Horizontal (PA0)
- Motor 5: Front-Right Horizontal (PA1)
- Motor 6: Rear-Left Horizontal (PA2)
- Motor 7: Rear-Right Horizontal (PA3)

### PWM Specifications

- **Frequency**: 50Hz (20ms period)
- **Pulse Width**: 1000-2000μs
- **Neutral**: 1500μs (motor stopped)
- **Timer Configuration**:
  - TIM1: 168MHz / 84 / 40000 = 50Hz
  - TIM2: 84MHz / 42 / 40000 = 50Hz

### Thruster Mixing Matrix

Control inputs are mixed to individual motor commands:

```
Vertical Motors (0-3):
  - Depth control (collective)
  - Roll control (differential left/right)
  - Pitch control (differential front/rear)

Horizontal Motors (4-7):
  - Forward/backward (collective front/rear)
  - Lateral left/right (collective left/right)
  - Yaw rotation (differential diagonal)
```

**Implementation**: `src/control.c` - `thruster_mix()` function

## Communication Protocols

### POASLink Protocol

**Implementation**: `src/poaslink.c`, `docs/POASLINK_PROTOCOL.md`

**Packet Format**:
```
[0xAA] [0x55] [LEN] [MSG_ID] [PAYLOAD...] [CRC16_H] [CRC16_L]
```

**Key Features**:
- Binary protocol for efficiency
- CRC-16-CCITT checksum
- Bidirectional (telemetry + commands)
- Variable-length payloads (0-255 bytes)

**Message Categories**:
- Telemetry: Heartbeat, Attitude, Depth, Velocity, Motor Status, Sensor Raw
- Commands: Arm/Disarm, Manual Control, Set Mode, Direct Motor Control

### Debug Logging

**Implementation**: `src/debug_log.c`

**Output Channels**:
1. UART (115200 baud, always available after init)
2. USB CDC-ACM (if enumerated)

**Log Levels**: DEBUG, INFO, WARN, ERROR

**Graceful Degradation**: Automatically skips unavailable channels

## Error Handling Strategy

### Initialization Failures

1. **Log the error** via available channels (UART/USB)
2. **Set peripheral status flag** to FAILED or DEGRADED
3. **Increment error counter** for diagnostics
4. **Continue initialization** of remaining peripherals
5. **Skip dependent operations** in main loop

### Runtime Errors

1. **Increment error counter** in peripheral_status
2. **Log error** with context
3. **Attempt recovery** if possible (e.g., reinitialize peripheral)
4. **Degrade gracefully** (e.g., skip sensor fusion if IMU fails)

### Critical Failures

**HardFault Handler** (`src/main.c`):
```c
void HardFault_Handler(void) {
    emergency_stop();           // Disarm + motors neutral
    
    while (1) {
        watchdog_kick();        // Prevent secondary reset
        gpio_toggle_led(LED_RED);
        delay_ms(200);
    }
}
```

## Performance Considerations

### Why Assembly for Drivers?

1. **USB**: Tight timing requirements for USB 2.0 Full Speed (12 Mbps)
2. **SPI**: High-speed sensor reading (MPU6000 @ 20MHz SPI clock)
3. **I2C**: Precise timing for clock stretching and multi-master
4. **Sensor Fusion**: Madgwick filter with heavy floating-point math
5. **Interrupt Latency**: Minimal overhead for time-critical ISRs

### Why C for Control Logic?

1. **Maintainability**: Easier to understand and modify PID tuning
2. **Portability**: Easier to port to different hardware platforms
3. **Debugging**: Better tooling support (GDB, printf debugging)
4. **Safety**: Type checking and compiler optimizations
5. **Development Speed**: Faster iteration on control algorithms

## Build System

**Makefile**: Mixed C/Assembly compilation

**C Compilation**:
```makefile
CFLAGS = -mcpu=cortex-m4 -mthumb -mfpu=fpv4-sp-d16 -mfloat-abi=hard \
         -O2 -Wall -Wextra -ffunction-sections -fdata-sections
```

**Assembly**:
```makefile
ASFLAGS = -mcpu=cortex-m4 -mfpu=fpv4-sp-d16 -mthumb
```

**Linking**:
```makefile
LDFLAGS = -Tlinker/stm32f427.ld -Wl,--gc-sections \
          --specs=nosys.specs -nostartfiles
```

**Size Constraint**: Firmware must fit in 2MB - 16KB = 2031616 bytes

## Testing Strategy

### Host-Side Unit Tests

Compile C modules with `-DHOST_TEST` for x86 execution:

```bash
make test-core           # CRC, peripheral status
make test-peripheral-init # Peripheral initialization
make test-poaslink       # Protocol parsing
make test-control        # PID, safety, control
```

### Renode Hardware Simulation

Full boot sequence testing with PX4 bootloader:

```bash
cd renode_test
renode test_full_boot.resc
```

Tests:
- Bootloader handoff
- Watchdog timing
- Peripheral initialization sequence
- USB enumeration

## Future Enhancements

1. **MAVLink Protocol**: Add MAVLink support alongside POASLink
2. **Flash Logging**: Implement black box logging to onboard flash
3. **Parameter Storage**: EEPROM/flash-based parameter persistence
4. **Failsafe Modes**: Advanced failsafe behaviors (surface, hold position)
5. **Sensor Redundancy**: Support for backup IMU/barometer
6. **CAN Bus**: Support for UAVCAN peripherals
7. **Telemetry Compression**: Reduce bandwidth for low-speed links

## References

- [STM32F427 Reference Manual (RM0090)](https://www.st.com/resource/en/reference_manual/dm00031020.pdf)
- [ARM Cortex-M4 Technical Reference](https://developer.arm.com/documentation/ddi0439/b/)
- [PX4 Bootloader Protocol](https://github.com/PX4/Bootloader)
- [POASLink Protocol Specification](POASLINK_PROTOCOL.md)
