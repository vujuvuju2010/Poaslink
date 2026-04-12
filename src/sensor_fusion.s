/* Sensor fusion - Complementary filter for attitude estimation */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

/* Filter constants */
.section .rodata
.align 4
zero_const:     .float 0.0
one_const:      .float 1.0
alpha:          .float 0.98     /* Gyro weight */
dt:             .float 0.01     /* 100Hz update rate = 10ms */
rad_to_deg:     .float 57.2958
deg_to_rad:     .float 0.0174533
gravity:        .float 9.81     /* m/s² */
damping:        .float 0.99     /* Velocity damping factor */

.section .text.update_attitude
.global update_attitude
.type update_attitude, %function
update_attitude:
    push {r4, lr}
    
    /* Apply calibration to sensor readings */
    bl apply_gyro_calibration
    bl apply_accel_calibration
    
    /* Convert gyro from deg/s to rad/s */
    ldr r0, =gyro_x
    ldr r1, =deg_to_rad
    vldr.32 s3, [r1]
    
    vldr.32 s0, [r0]
    vmul.f32 s0, s0, s3
    vstr.32 s0, [r0]
    
    vldr.32 s0, [r0, #4]
    vmul.f32 s0, s0, s3
    vstr.32 s0, [r0, #4]
    
    vldr.32 s0, [r0, #8]
    vmul.f32 s0, s0, s3
    vstr.32 s0, [r0, #8]
    
    /* Run Madgwick filter */
    bl madgwick_update
    
    pop {r4, pc}
.size update_attitude, .-update_attitude

/* Approximate atan2 function */
.section .text.atan2_approx
.type atan2_approx, %function
atan2_approx:
    /* s10 = y, s11 = x */
    /* Returns: s0 = atan2(y, x) */
    
    /* Simple approximation: atan2(y,x) ≈ y/x for small angles */
    vdiv.f32 s0, s10, s11
    
    /* Better approximation would use lookup table or CORDIC */
    bx lr
.size atan2_approx, .-atan2_approx

/* Update velocity from accelerometer */
.section .text.update_velocity
.global update_velocity
.type update_velocity, %function
update_velocity:
    push {r4, lr}
    
    /* Load accelerometer data (in g's) */
    ldr r0, =accel_x
    vldr.32 s0, [r0]
    vldr.32 s1, [r0, #4]
    vldr.32 s2, [r0, #8]
    
    /* Convert to m/s² (multiply by 9.81) */
    ldr r0, =gravity
    vldr.32 s3, [r0]
    vmul.f32 s0, s0, s3
    vmul.f32 s1, s1, s3
    vmul.f32 s2, s2, s3
    
    /* Integrate: velocity += accel * dt */
    ldr r0, =dt
    vldr.32 s3, [r0]
    
    vmul.f32 s0, s0, s3
    vmul.f32 s1, s1, s3
    vmul.f32 s2, s2, s3
    
    /* Add to current velocity */
    ldr r0, =velocity_x
    vldr.32 s4, [r0]
    vldr.32 s5, [r0, #4]
    vldr.32 s6, [r0, #8]
    
    vadd.f32 s4, s4, s0
    vadd.f32 s5, s5, s1
    vadd.f32 s6, s6, s2
    
    /* Apply damping to prevent unbounded drift */
    ldr r0, =damping
    vldr.32 s7, [r0]
    vmul.f32 s4, s4, s7
    vmul.f32 s5, s5, s7
    vmul.f32 s6, s6, s7
    
    /* Store velocity */
    vstr.32 s4, [r0]
    vstr.32 s5, [r0, #4]
    vstr.32 s6, [r0, #8]
    
    pop {r4, pc}
.size update_velocity, .-update_velocity
