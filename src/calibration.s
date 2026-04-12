/* Sensor Calibration Routines */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

/* Calibration data storage */
.section .bss
.align 4
.global gyro_bias_x
.global gyro_bias_y
.global gyro_bias_z
.global accel_bias_x
.global accel_bias_y
.global accel_bias_z
.global accel_scale_x
.global accel_scale_y
.global accel_scale_z

gyro_bias_x:    .space 4
gyro_bias_y:    .space 4
gyro_bias_z:    .space 4
accel_bias_x:   .space 4
accel_bias_y:   .space 4
accel_bias_z:   .space 4
accel_scale_x:  .space 4
accel_scale_y:  .space 4
accel_scale_z:  .space 4

.section .rodata
.align 4
cal_samples:    .word 1000      /* Number of calibration samples */
zero_const:     .float 0.0
one_float:      .float 1.0
gravity_ref:    .float 9.81

.section .text.calibrate_gyro
.global calibrate_gyro
.type calibrate_gyro, %function
calibrate_gyro:
    /* Calibrate gyro by averaging samples while stationary */
    push {r4-r8, lr}
    
    /* Log calibration start */
    ldr r0, =cal_gyro_msg
    bl log_string
    
    /* Initialize accumulators to zero */
    ldr r0, =zero_const
    vldr.32 s0, [r0]
    vldr.32 s1, [r0]
    vldr.32 s2, [r0]
    
    /* Sample count */
    ldr r4, =cal_samples
    ldr r4, [r4]
    mov r5, #0
    
cal_gyro_loop:
    /* Kick watchdog */
    push {r0-r5}
    bl watchdog_kick
    pop {r0-r5}
    
    /* Read IMU */
    bl mpu6000_read_all
    
    /* Accumulate gyro readings */
    ldr r0, =gyro_x
    vldr.32 s3, [r0]
    vldr.32 s4, [r0, #4]
    vldr.32 s5, [r0, #8]
    
    vadd.f32 s0, s0, s3
    vadd.f32 s1, s1, s4
    vadd.f32 s2, s2, s5
    
    /* Delay 5ms between samples */
    ldr r0, =5
    bl delay_ms
    
    add r5, r5, #1
    cmp r5, r4
    blt cal_gyro_loop
    
    /* Calculate average (bias) */
    vmov s3, r4
    vcvt.f32.u32 s3, s3
    
    vdiv.f32 s0, s0, s3
    vdiv.f32 s1, s1, s3
    vdiv.f32 s2, s2, s3
    
    /* Store biases */
    ldr r0, =gyro_bias_x
    vstr.32 s0, [r0]
    vstr.32 s1, [r0, #4]
    vstr.32 s2, [r0, #8]
    
    /* Log completion */
    ldr r0, =cal_gyro_done_msg
    bl log_string
    
    pop {r4-r8, pc}
.size calibrate_gyro, .-calibrate_gyro

.section .text.calibrate_accel
.global calibrate_accel
.type calibrate_accel, %function
calibrate_accel:
    /* Calibrate accelerometer - assumes device is level */
    push {r4-r8, lr}
    
    ldr r0, =cal_accel_msg
    bl log_string
    
    /* Initialize accumulators to zero */
    ldr r0, =zero_const
    vldr.32 s0, [r0]
    vldr.32 s1, [r0]
    vldr.32 s2, [r0]
    
    ldr r4, =cal_samples
    ldr r4, [r4]
    mov r5, #0
    
cal_accel_loop:
    /* Kick watchdog */
    push {r0-r5}
    bl watchdog_kick
    pop {r0-r5}
    
    bl mpu6000_read_all
    
    /* Accumulate accel readings */
    ldr r0, =accel_x
    vldr.32 s3, [r0]
    vldr.32 s4, [r0, #4]
    vldr.32 s5, [r0, #8]
    
    vadd.f32 s0, s0, s3
    vadd.f32 s1, s1, s4
    vadd.f32 s2, s2, s5
    
    ldr r0, =5
    bl delay_ms
    
    add r5, r5, #1
    cmp r5, r4
    blt cal_accel_loop
    
    /* Calculate average */
    vmov s3, r4
    vcvt.f32.u32 s3, s3
    
    vdiv.f32 s0, s0, s3
    vdiv.f32 s1, s1, s3
    vdiv.f32 s2, s2, s3
    
    /* X and Y should be ~0, Z should be ~1g */
    /* Bias = measured - expected */
    ldr r0, =accel_bias_x
    vstr.32 s0, [r0]        /* X bias */
    vstr.32 s1, [r0, #4]    /* Y bias */
    
    /* Z bias = measured - 1.0 */
    ldr r1, =one_float
    vldr.32 s3, [r1]
    vsub.f32 s2, s2, s3
    vstr.32 s2, [r0, #8]
    
    /* Set scale factors to 1.0 (would need 6-position cal for proper scale) */
    ldr r0, =accel_scale_x
    vldr.32 s0, [r1]
    vstr.32 s0, [r0]
    vstr.32 s0, [r0, #4]
    vstr.32 s0, [r0, #8]
    
    ldr r0, =cal_accel_done_msg
    bl log_string
    
    pop {r4-r8, pc}
.size calibrate_accel, .-calibrate_accel

.section .text.apply_gyro_calibration
.global apply_gyro_calibration
.type apply_gyro_calibration, %function
apply_gyro_calibration:
    /* Apply gyro bias correction to current readings */
    push {r4, lr}
    
    ldr r0, =gyro_x
    ldr r1, =gyro_bias_x
    
    /* X */
    vldr.32 s0, [r0]
    vldr.32 s1, [r1]
    vsub.f32 s0, s0, s1
    vstr.32 s0, [r0]
    
    /* Y */
    vldr.32 s0, [r0, #4]
    vldr.32 s1, [r1, #4]
    vsub.f32 s0, s0, s1
    vstr.32 s0, [r0, #4]
    
    /* Z */
    vldr.32 s0, [r0, #8]
    vldr.32 s1, [r1, #8]
    vsub.f32 s0, s0, s1
    vstr.32 s0, [r0, #8]
    
    pop {r4, pc}
.size apply_gyro_calibration, .-apply_gyro_calibration

.section .text.apply_accel_calibration
.global apply_accel_calibration
.type apply_accel_calibration, %function
apply_accel_calibration:
    /* Apply accel bias and scale correction */
    push {r4, lr}
    
    ldr r0, =accel_x
    ldr r1, =accel_bias_x
    ldr r2, =accel_scale_x
    
    /* X: (raw - bias) * scale */
    vldr.32 s0, [r0]
    vldr.32 s1, [r1]
    vldr.32 s2, [r2]
    vsub.f32 s0, s0, s1
    vmul.f32 s0, s0, s2
    vstr.32 s0, [r0]
    
    /* Y */
    vldr.32 s0, [r0, #4]
    vldr.32 s1, [r1, #4]
    vldr.32 s2, [r2, #4]
    vsub.f32 s0, s0, s1
    vmul.f32 s0, s0, s2
    vstr.32 s0, [r0, #4]
    
    /* Z */
    vldr.32 s0, [r0, #8]
    vldr.32 s1, [r1, #8]
    vldr.32 s2, [r2, #8]
    vsub.f32 s0, s0, s1
    vmul.f32 s0, s0, s2
    vstr.32 s0, [r0, #8]
    
    pop {r4, pc}
.size apply_accel_calibration, .-apply_accel_calibration

.section .rodata
cal_gyro_msg:       .asciz "Calibrating gyro (keep still)...\r\n"
cal_gyro_done_msg:  .asciz "Gyro calibration complete\r\n"
cal_accel_msg:      .asciz "Calibrating accel (keep level)...\r\n"
cal_accel_done_msg: .asciz "Accel calibration complete\r\n"
