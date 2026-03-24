# Firmware Architecture

## Overview
Assembly-based firmware for Pixhawk 2.4.8 targeting underwater vehicle control (ArduSub-like functionality).

## Core Components

### 1. Startup & System Init (`startup.s`, `system.s`)
- Vector table setup
- Clock configuration (168MHz from HSE+PLL)
- Memory initialization (data/bss)
- FPU enablement

### 2. GPIO Control (`gpio.s`)
- Pin configuration
- LED indicators
- Digital I/O

### 3. PWM Generation (`pwm.s`)
- Timer-based PWM for ESC control
- 50Hz update rate (standard for ESCs)
- 1000-2000μs pulse width range

### 4. UART Communication (`uart.s`)
- Telemetry link (115200 baud)
- MAVLink protocol support (to be implemented)
- Ground control station communication

### 5. Sensor Interface (`sensors.s`)
- IMU reading (SPI)
- Barometer/depth sensor (I2C)
- Sensor fusion (to be implemented)

### 6. Control Loop (`control.s`)
- PID controllers for depth, attitude
- Thruster mixing
- Stabilization algorithms

## Memory Map
- Flash: 0x08000000 (2MB)
- RAM: 0x20000000 (192KB)
- CCRAM: 0x10000000 (64KB) - for time-critical data

## 8-Motor Thruster Configuration

### Motor Layout
- Motors 0-3: Vertical thrusters (at four corners)
  - Motor 0: Front-Left Vertical
  - Motor 1: Front-Right Vertical
  - Motor 2: Rear-Left Vertical
  - Motor 3: Rear-Right Vertical

- Motors 4-7: Horizontal thrusters
  - Motor 4: Front-Left Horizontal
  - Motor 5: Front-Right Horizontal
  - Motor 6: Rear-Left Horizontal
  - Motor 7: Rear-Right Horizontal

### PWM Specifications
- Range: 1000-2000μs
- Neutral: 1500μs (stopped)
- Frequency: 50Hz
- Timer allocation:
  - TIM1 CH1-4: Motors 0-3 (PE9, PE11, PE13, PE14)
  - TIM2 CH1-4: Motors 4-7 (PA0, PA1, PA2, PA3)

### Thruster Mixing Matrix
Control inputs (forward, lateral, vertical, roll, pitch, yaw) are mixed to individual motor commands:
- Vertical motors: handle depth + attitude (roll/pitch)
- Horizontal motors: handle translation (forward/lateral) + yaw

## Next Steps
1. Implement I2C/SPI drivers
2. Add IMU sensor fusion
3. Implement PID controllers
4. Add MAVLink protocol
5. Implement safety features (failsafe, arming)
