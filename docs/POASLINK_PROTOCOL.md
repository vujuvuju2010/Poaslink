# POASLink Protocol Specification

## Overview
POASLink is a lightweight binary protocol for communication between the ROV and ground control station.

## Packet Structure
```
[START1] [START2] [LEN] [MSG_ID] [PAYLOAD...] [CRC16_H] [CRC16_L]
```

- START1: 0xAA (sync byte 1)
- START2: 0x55 (sync byte 2)
- LEN: Payload length in bytes (0-255)
- MSG_ID: Message type identifier
- PAYLOAD: Variable length data
- CRC16: 16-bit checksum (big-endian)

## Message Types

### Vehicle → Ground Control (Telemetry)

#### 0x01 - HEARTBEAT
Payload (8 bytes):
- byte 0: Vehicle mode
- byte 1: Armed status (0/1)
- bytes 2-5: Counter (uint32)

#### 0x02 - ATTITUDE
Payload (12 bytes):
- bytes 0-3: Roll (float, radians)
- bytes 4-7: Pitch (float, radians)
- bytes 8-11: Yaw (float, radians)

#### 0x03 - DEPTH
Payload (4 bytes):
- bytes 0-3: Depth (float, meters)

#### 0x04 - VELOCITY
Payload (12 bytes):
- bytes 0-3: Velocity X (float, m/s)
- bytes 4-7: Velocity Y (float, m/s)
- bytes 8-11: Velocity Z (float, m/s)

#### 0x05 - MOTOR_STATUS
Payload (32 bytes):
- 8 x uint16: PWM values for motors 0-7 (1000-2000)

#### 0x06 - SENSOR_RAW
Payload (24 bytes):
- bytes 0-11: Accel XYZ (3 floats, g)
- bytes 12-23: Gyro XYZ (3 floats, deg/s)

#### 0x07 - SYSTEM_STATUS
Payload (variable):
- System health, errors, warnings

### Ground Control → Vehicle (Commands)

#### 0x10 - CMD_ARM
Payload (0 bytes): Arm the vehicle

#### 0x11 - CMD_DISARM
Payload (0 bytes): Disarm the vehicle

#### 0x12 - CMD_MANUAL_CONTROL
Payload (24 bytes):
- bytes 0-3: Forward thrust (float, -1.0 to 1.0)
- bytes 4-7: Lateral thrust (float, -1.0 to 1.0)
- bytes 8-11: Vertical thrust (float, -1.0 to 1.0)
- bytes 12-15: Roll (float, -1.0 to 1.0)
- bytes 16-19: Pitch (float, -1.0 to 1.0)
- bytes 20-23: Yaw (float, -1.0 to 1.0)

#### 0x13 - CMD_SET_MODE
Payload (1 byte):
- byte 0: Mode (0=Disarmed, 1=Manual, 2=Stabilize, 3=Depth Hold, 4=Auto)

#### 0x14 - CMD_SET_DEPTH
Payload (4 bytes):
- bytes 0-3: Target depth (float, meters)

#### 0x15 - CMD_CALIBRATE
Payload (1 byte):
- byte 0: Sensor to calibrate (0=IMU, 1=Compass, 2=Depth)

#### 0x16 - CMD_MOTOR_DIRECT
Payload (16 bytes):
- 8 x uint16: PWM values for motors 0-7 (1000-2000)
- Bypasses thruster mixing, sets motors directly
- Use for testing individual motors

## Vehicle Modes

- 0x00: DISARMED - Motors disabled
- 0x01: MANUAL - Direct control from pilot
- 0x02: STABILIZE - Attitude stabilization enabled
- 0x03: DEPTH_HOLD - Automatic depth control
- 0x04: AUTO - Autonomous mission mode

## CRC Calculation
CRC-16-CCITT (polynomial 0x1021, initial value 0xFFFF)
Calculated over LEN + MSG_ID + PAYLOAD

## Example Packets

### Arm Command
```
AA 55 00 10 XX XX
```

### Manual Control (all neutral)
```
AA 55 18 12 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 XX XX
```

### Attitude Telemetry
```
AA 55 0C 02 [roll] [pitch] [yaw] XX XX
```
