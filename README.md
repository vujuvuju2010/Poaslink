# ArduSub-like Firmware for Pixhawk 2.4.8

Assembly-based firmware for underwater vehicle control on Pixhawk 2.4.8 (STM32F427VIT6).

## Hardware Specifications
- MCU: STM32F427VIT6 (ARM Cortex-M4F)
- Flash: 2MB
- RAM: 256KB
- Clock: 168MHz max

## Project Structure
- `src/` - Assembly source files
- `include/` - Header files and definitions
- `linker/` - Linker scripts
- `build/` - Build output (generated)

## Build Requirements
- ARM GNU Toolchain (arm-none-eabi-as, arm-none-eabi-ld)
- Make

## Features
- Basic initialization (clocks, GPIO, interrupts)
- PWM output for thrusters
- Sensor interfaces (I2C, SPI)
- UART communication
- Main control loop

## Build
```bash
make
```

## Flash
```bash
make flash
```
