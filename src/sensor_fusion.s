/* Sensor fusion - Complementary filter for attitude estimation */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

/* Filter constants */
.section .rodata
.align 4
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
    
    /* Load gyro rates (rad/s) */
    ldr r0, =gyro_x
    vldr.32 s0, [r0]        /* gyro_x */
    vldr.32 s1, [r0, #4]    /* gyro_y */
    vldr.32 s2, [r0, #8]    /* gyro_z */
    
    /* Convert gyro from deg/s to rad/s */
    ldr r0, =deg_to_rad
    vldr.32 s3, [r0]
    vmul.f32 s0, s0, s3
    vmul.f32 s1, s1, s3
    vmul.f32 s2, s2, s3
    
    /* Load current attitude */
    ldr r0, =roll
    vldr.32 s4, [r0]        /* roll */
    vldr.32 s5, [r0, #4]    /* pitch */
    vldr.32 s6, [r0, #8]    /* yaw */
    
    /* Integrate gyro: angle += gyro_rate * dt */
    ldr r0, =dt
    vldr.32 s7, [r0]
    
    vmul.f32 s8, s0, s7
    vadd.f32 s4, s4, s8     /* roll += gyro_x * dt */
    
    vmul.f32 s8, s1, s7
    vadd.f32 s5, s5, s8     /* pitch += gyro_y * dt */
    
    vmul.f32 s8, s2, s7
    vadd.f32 s6, s6, s8     /* yaw += gyro_z * dt */
    
    /* Calculate roll/pitch from accelerometer */
    ldr r0, =accel_x
    vldr.32 s0, [r0]        /* accel_x */
    vldr.32 s1, [r0, #4]    /* accel_y */
    vldr.32 s2, [r0, #8]    /* accel_z */
    
    /* roll_accel = atan2(accel_y, accel_z) */
    vmov s10, s1
    vmov s11, s2
    bl atan2_approx
    vmov s8, s0  /* roll from accel */
    
    /* pitch_accel = atan2(-accel_x, sqrt(accel_y^2 + accel_z^2)) */
    vmul.f32 s10, s1, s1
    vmul.f32 s11, s2, s2
    vadd.f32 s11, s10, s11
    vsqrt.f32 s11, s11
    vneg.f32 s10, s0
    bl atan2_approx
    vmov s9, s0  /* pitch from accel */
    
    /* Complementary filter: angle = alpha * gyro + (1-alpha) * accel */
    ldr r0, =alpha
    vldr.32 s7, [r0]
    vmov.f32 s10, #1.0
    vsub.f32 s10, s10, s7
    
    /* Roll */
    vmul.f32 s4, s4, s7
    vmul.f32 s8, s8, s10
    vadd.f32 s4, s4, s8
    
    /* Pitch */
    vmul.f32 s5, s5, s7
    vmul.f32 s9, s9, s10
    vadd.f32 s5, s5, s9
    
    /* Yaw (no accel correction, just integrated gyro) */
    /* Would need magnetometer for absolute heading */
    
    /* Store updated attitude */
    ldr r0, =roll
    vstr.32 s4, [r0]
    vstr.32 s5, [r0, #4]
    vstr.32 s6, [r0, #8]
    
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
