/* MPU6000 IMU Driver (SPI) - Accelerometer + Gyroscope */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/stm32f427.inc"

/* MPU6000 Registers */
.equ MPU6000_WHO_AM_I,      0x75
.equ MPU6000_PWR_MGMT_1,    0x6B
.equ MPU6000_PWR_MGMT_2,    0x6C
.equ MPU6000_CONFIG,        0x1A
.equ MPU6000_GYRO_CONFIG,   0x1B
.equ MPU6000_ACCEL_CONFIG,  0x1C
.equ MPU6000_ACCEL_XOUT_H,  0x3B
.equ MPU6000_GYRO_XOUT_H,   0x43

/* Sensor data storage */
.section .bss
.align 4
.global accel_x
.global accel_y
.global accel_z
.global gyro_x
.global gyro_y
.global gyro_z
accel_x:    .space 4
accel_y:    .space 4
accel_z:    .space 4
gyro_x:     .space 4
gyro_y:     .space 4
gyro_z:     .space 4

/* Attitude estimates */
.section .data
.align 4
.global roll
.global pitch
.global yaw
.global velocity_x
.global velocity_y
.global velocity_z
roll:       .float 0.0
pitch:      .float 0.0
yaw:        .float 0.0
velocity_x: .float 0.0
velocity_y: .float 0.0
velocity_z: .float 0.0

.section .text.mpu6000_init
.global mpu6000_init
.type mpu6000_init, %function
mpu6000_init:
    push {r4-r5, lr}

    /* Check WHO_AM_I - try both possible values */
    ldr r0, =MPU6000_WHO_AM_I
    bl mpu6000_read_reg
    
    /* MPU6000 = 0x68, MPU6050 = 0x68, MPU9250 = 0x71 */
    cmp r0, #0x68
    beq mpu_id_ok
    cmp r0, #0x71
    beq mpu_id_ok
    
    /* Unknown ID - log and fail */
    push {r0}
    ldr r0, =mpu_id_fail_msg
    bl log_string
    pop {r0}
    mov r0, #0
    b mpu_init_exit
    
mpu_id_ok:
    /* Wake up sensor (clear sleep bit) */
    ldr r0, =MPU6000_PWR_MGMT_1
    mov r1, #0x00
    bl mpu6000_write_reg
    
    /* Wait 100ms for sensor to stabilize */
    ldr r0, =100
    bl delay_ms
    
    /* Configure gyro: ±2000 deg/s */
    ldr r0, =MPU6000_GYRO_CONFIG
    mov r1, #0x18
    bl mpu6000_write_reg
    
    /* Configure accel: ±16g */
    ldr r0, =MPU6000_ACCEL_CONFIG
    mov r1, #0x18
    bl mpu6000_write_reg
    
    /* Set sample rate divider and DLPF */
    ldr r0, =MPU6000_CONFIG
    mov r1, #0x03  /* DLPF 42Hz */
    bl mpu6000_write_reg
    
    mov r0, #1  /* Success */
    b mpu_init_exit
    
mpu_init_exit:
    pop {r4-r5, pc}
.size mpu6000_init, .-mpu6000_init

/* Write MPU6000 register */
.section .text.mpu6000_write_reg
.type mpu6000_write_reg, %function
mpu6000_write_reg:
    /* r0 = register, r1 = value */
    push {r4-r5, lr}
    
    mov r4, r0
    mov r5, r1
    
    bl spi_cs_low
    
    /* Send register address (write bit = 0) */
    mov r0, r4
    bl spi_transfer
    
    /* Send data */
    mov r0, r5
    bl spi_transfer
    
    bl spi_cs_high
    
    pop {r4-r5, pc}
.size mpu6000_write_reg, .-mpu6000_write_reg

/* Read MPU6000 register */
.section .text.mpu6000_read_reg
.type mpu6000_read_reg, %function
mpu6000_read_reg:
    /* r0 = register */
    /* Returns: r0 = value */
    push {r4, lr}
    
    mov r4, r0
    
    bl spi_cs_low
    
    /* Send register address with read bit */
    orr r0, r4, #0x80
    bl spi_transfer
    
    /* Read data */
    mov r0, #0x00
    bl spi_transfer
    
    mov r4, r0
    
    bl spi_cs_high
    
    mov r0, r4
    pop {r4, pc}
.size mpu6000_read_reg, .-mpu6000_read_reg

/* Read all IMU data */
.section .text.mpu6000_read_all
.global mpu6000_read_all
.type mpu6000_read_all, %function
mpu6000_read_all:
    push {r4-r8, lr}
    
    bl spi_cs_low
    
    /* Send burst read address */
    ldr r0, =MPU6000_ACCEL_XOUT_H
    orr r0, r0, #0x80
    bl spi_transfer
    
    /* Read 14 bytes: accel(6) + temp(2) + gyro(6) */
    ldr r4, =accel_x
    mov r5, #0
    
read_imu_loop:
    mov r0, #0x00
    bl spi_transfer
    
    /* Store byte */
    strb r0, [r4, r5]
    add r5, r5, #1
    cmp r5, #14
    blt read_imu_loop
    
    bl spi_cs_high
    
    /* Convert all 6 axes to float and scale */
    ldr r4, =accel_x
    
    /* Accel X */
    ldrsh r0, [r4]
    vmov s0, r0
    vcvt.f32.s32 s0, s0
    ldr r0, =0x46800000  /* 16384.0 for ±16g */
    vmov s1, r0
    vdiv.f32 s0, s0, s1
    vstr.32 s0, [r4]
    
    /* Accel Y */
    ldrsh r0, [r4, #2]
    vmov s0, r0
    vcvt.f32.s32 s0, s0
    vdiv.f32 s0, s0, s1
    vstr.32 s0, [r4, #4]
    
    /* Accel Z */
    ldrsh r0, [r4, #4]
    vmov s0, r0
    vcvt.f32.s32 s0, s0
    vdiv.f32 s0, s0, s1
    vstr.32 s0, [r4, #8]
    
    /* Gyro scale: ±2000 deg/s = 16.4 LSB/(deg/s) */
    ldr r0, =0x41833333  /* 16.4 */
    vmov s2, r0
    
    /* Gyro X */
    ldr r4, =gyro_x
    ldrsh r0, [r4, #12]  /* Offset from accel data */
    vmov s0, r0
    vcvt.f32.s32 s0, s0
    vdiv.f32 s0, s0, s2
    vstr.32 s0, [r4]
    
    /* Gyro Y */
    ldrsh r0, [r4, #14]
    vmov s0, r0
    vcvt.f32.s32 s0, s0
    vdiv.f32 s0, s0, s2
    vstr.32 s0, [r4, #4]
    
    /* Gyro Z */
    ldrsh r0, [r4, #16]
    vmov s0, r0
    vcvt.f32.s32 s0, s0
    vdiv.f32 s0, s0, s2
    vstr.32 s0, [r4, #8]

    pop {r4-r8, pc}
.size mpu6000_read_all, .-mpu6000_read_all

/* Get current velocity estimate */
.section .text.get_velocity
.global get_velocity
.type get_velocity, %function
get_velocity:
    /* Returns: s0=vx, s1=vy, s2=vz in m/s */
    ldr r0, =velocity_x
    vldr.32 s0, [r0]
    vldr.32 s1, [r0, #4]
    vldr.32 s2, [r0, #8]
    bx lr
.size get_velocity, .-get_velocity

/* Get current attitude */
.section .text.get_attitude
.global get_attitude
.type get_attitude, %function
get_attitude:
    /* Returns: s0=roll, s1=pitch, s2=yaw in radians */
    ldr r0, =roll
    vldr.32 s0, [r0]
    vldr.32 s1, [r0, #4]
    vldr.32 s2, [r0, #8]
    bx lr
.size get_attitude, .-get_attitude

.section .rodata
mpu_id_fail_msg:    .asciz "ERROR: MPU WHO_AM_I mismatch!\r\n"

