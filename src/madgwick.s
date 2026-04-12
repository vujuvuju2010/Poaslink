/* Madgwick AHRS Filter - Proper Quaternion-based Attitude Estimation */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

/* Quaternion state (q0, q1, q2, q3) */
.section .data
.align 4
.global q0
.global q1
.global q2
.global q3
q0:     .float 1.0      /* w */
q1:     .float 0.0      /* x */
q2:     .float 0.0      /* y */
q3:     .float 0.0      /* z */

.section .rodata
.align 4
zero_const:     .float 0.0
one_const:      .float 1.0
two_const:      .float 2.0
half_const:     .float 0.5
four_const:     .float 4.0
beta:           .float 0.1      /* Filter gain */
sample_freq:    .float 100.0    /* 100Hz update rate */
two_float:      .float 2.0
half_float:     .float 0.5
epsilon:        .float 0.0001

.section .text.madgwick_init
.global madgwick_init
.type madgwick_init, %function
madgwick_init:
    /* Initialize quaternion to identity */
    ldr r0, =q0
    ldr r1, =one_const
    vldr.32 s0, [r1]
    vstr.32 s0, [r0]
    ldr r1, =zero_const
    vldr.32 s0, [r1]
    vstr.32 s0, [r0, #4]
    vstr.32 s0, [r0, #8]
    vstr.32 s0, [r0, #12]
    bx lr
.size madgwick_init, .-madgwick_init

.section .text.madgwick_update
.global madgwick_update
.type madgwick_update, %function
madgwick_update:
    /* Update quaternion from gyro and accel
     * Input: gyro (rad/s) and accel (g) in global variables
     */
    push {r4-r11, lr}
    vpush {s16-s31}
    
    /* Load gyro rates (rad/s) */
    ldr r0, =gyro_x
    vldr.32 s0, [r0]        /* gx */
    vldr.32 s1, [r0, #4]    /* gy */
    vldr.32 s2, [r0, #8]    /* gz */
    
    /* Load accel (g) */
    ldr r0, =accel_x
    vldr.32 s3, [r0]        /* ax */
    vldr.32 s4, [r0, #4]    /* ay */
    vldr.32 s5, [r0, #8]    /* az */
    
    /* Normalize accelerometer */
    vmul.f32 s6, s3, s3
    vmul.f32 s7, s4, s4
    vadd.f32 s6, s6, s7
    vmul.f32 s7, s5, s5
    vadd.f32 s6, s6, s7
    vsqrt.f32 s6, s6
    
    /* Check for zero */
    ldr r0, =epsilon
    vldr.32 s7, [r0]
    vcmp.f32 s6, s7
    vmrs APSR_nzcv, FPSCR
    blt madgwick_skip_accel
    
    /* Normalize */
    vdiv.f32 s3, s3, s6
    vdiv.f32 s4, s4, s6
    vdiv.f32 s5, s5, s6
    
    /* Load current quaternion */
    ldr r0, =q0
    vldr.32 s16, [r0]       /* q0 */
    vldr.32 s17, [r0, #4]   /* q1 */
    vldr.32 s18, [r0, #8]   /* q2 */
    vldr.32 s19, [r0, #12]  /* q3 */
    
    /* Auxiliary variables */
    vmul.f32 s20, s16, s16  /* q0*q0 */
    vmul.f32 s21, s17, s17  /* q1*q1 */
    vmul.f32 s22, s18, s18  /* q2*q2 */
    vmul.f32 s23, s19, s19  /* q3*q3 */
    
    /* Gradient descent algorithm corrective step */
    /* s0 = 2*(q1*q3 - q0*q2) - ax */
    vmul.f32 s24, s17, s19
    vmul.f32 s25, s16, s18
    vsub.f32 s24, s24, s25
    ldr r0, =two_float
    vldr.32 s25, [r0]
    vmul.f32 s24, s24, s25
    vsub.f32 s24, s24, s3
    
    /* s1 = 2*(q0*q1 + q2*q3) - ay */
    vmul.f32 s26, s16, s17
    vmul.f32 s27, s18, s19
    vadd.f32 s26, s26, s27
    vmul.f32 s26, s26, s25
    vsub.f32 s26, s26, s4
    
    /* s2 = 2*(0.5 - q1*q1 - q2*q2) - az */
    ldr r0, =half_float
    vldr.32 s27, [r0]
    vsub.f32 s27, s27, s21
    vsub.f32 s27, s27, s22
    ldr r0, =two_float
    vldr.32 s25, [r0]
    vmul.f32 s27, s27, s25
    vsub.f32 s27, s27, s5
    
    /* Compute gradient (J^T * s) */
    /* _2q0 = 2*q0, etc */
    vmul.f32 s6, s16, s25   /* 2*q0 */
    vmul.f32 s7, s17, s25   /* 2*q1 */
    vmul.f32 s8, s18, s25   /* 2*q2 */
    vmul.f32 s9, s19, s25   /* 2*q3 */
    
    /* Gradient components */
    /* s10 = -_2q2*s0 + _2q1*s1 */
    vneg.f32 s10, s8
    vmul.f32 s10, s10, s24
    vmul.f32 s28, s7, s26
    vadd.f32 s10, s10, s28
    
    /* s11 = _2q3*s0 + _2q0*s1 - 4*q1*s2 */
    vmul.f32 s11, s9, s24
    vmul.f32 s28, s6, s26
    vadd.f32 s11, s11, s28
    ldr r0, =0x40800000     /* 4.0 */
    vmov s28, r0
    vmul.f32 s29, s17, s28
    vmul.f32 s29, s29, s27
    vsub.f32 s11, s11, s29
    
    /* s12 = -_2q0*s0 + _2q3*s1 - 4*q2*s2 */
    vneg.f32 s12, s6
    vmul.f32 s12, s12, s24
    vmul.f32 s28, s9, s26
    vadd.f32 s12, s12, s28
    ldr r0, =0x40800000
    vmov s28, r0
    vmul.f32 s29, s18, s28
    vmul.f32 s29, s29, s27
    vsub.f32 s12, s12, s29
    
    /* s13 = _2q1*s0 + _2q2*s1 */
    vmul.f32 s13, s7, s24
    vmul.f32 s28, s8, s26
    vadd.f32 s13, s13, s28
    
    /* Normalize gradient */
    vmul.f32 s14, s10, s10
    vmul.f32 s15, s11, s11
    vadd.f32 s14, s14, s15
    vmul.f32 s15, s12, s12
    vadd.f32 s14, s14, s15
    vmul.f32 s15, s13, s13
    vadd.f32 s14, s14, s15
    vsqrt.f32 s14, s14
    
    vdiv.f32 s10, s10, s14
    vdiv.f32 s11, s11, s14
    vdiv.f32 s12, s12, s14
    vdiv.f32 s13, s13, s14
    
    /* Apply feedback step */
    ldr r0, =beta
    vldr.32 s14, [r0]
    vmul.f32 s10, s10, s14
    vmul.f32 s11, s11, s14
    vmul.f32 s12, s12, s14
    vmul.f32 s13, s13, s14
    
    /* Integrate rate of change of quaternion */
    ldr r0, =half_const
    vldr.32 s14, [r0]
    
    /* qDot = 0.5 * q * [0, gx, gy, gz] - gradient */
    vmul.f32 s6, s0, s14    /* 0.5*gx */
    vmul.f32 s7, s1, s14    /* 0.5*gy */
    vmul.f32 s8, s2, s14    /* 0.5*gz */
    
    /* qDot0 = -q1*gx - q2*gy - q3*gz - s10 */
    vmul.f32 s20, s17, s6
    vmul.f32 s21, s18, s7
    vmul.f32 s22, s19, s8
    vneg.f32 s20, s20
    vsub.f32 s20, s20, s21
    vsub.f32 s20, s20, s22
    vsub.f32 s20, s20, s10
    
    /* qDot1 = q0*gx + q2*gz - q3*gy - s11 */
    vmul.f32 s21, s16, s6
    vmul.f32 s22, s18, s8
    vmul.f32 s23, s19, s7
    vadd.f32 s21, s21, s22
    vsub.f32 s21, s21, s23
    vsub.f32 s21, s21, s11
    
    /* qDot2 = q0*gy - q1*gz + q3*gx - s12 */
    vmul.f32 s22, s16, s7
    vmul.f32 s23, s17, s8
    vmul.f32 s24, s19, s6
    vsub.f32 s22, s22, s23
    vadd.f32 s22, s22, s24
    vsub.f32 s22, s22, s12
    
    /* qDot3 = q0*gz + q1*gy - q2*gx - s13 */
    vmul.f32 s23, s16, s8
    vmul.f32 s24, s17, s7
    vmul.f32 s25, s18, s6
    vadd.f32 s23, s23, s24
    vsub.f32 s23, s23, s25
    vsub.f32 s23, s23, s13
    
    b madgwick_integrate
    
madgwick_skip_accel:
    /* No accel correction - just integrate gyro */
    ldr r0, =q0
    vldr.32 s16, [r0]
    vldr.32 s17, [r0, #4]
    vldr.32 s18, [r0, #8]
    vldr.32 s19, [r0, #12]
    
    ldr r0, =half_const
    vldr.32 s14, [r0]
    vmul.f32 s6, s0, s14
    vmul.f32 s7, s1, s14
    vmul.f32 s8, s2, s14
    
    vmul.f32 s20, s17, s6
    vmul.f32 s21, s18, s7
    vmul.f32 s22, s19, s8
    vneg.f32 s20, s20
    vsub.f32 s20, s20, s21
    vsub.f32 s20, s20, s22
    
    vmul.f32 s21, s16, s6
    vmul.f32 s22, s18, s8
    vmul.f32 s23, s19, s7
    vadd.f32 s21, s21, s22
    vsub.f32 s21, s21, s23
    
    vmul.f32 s22, s16, s7
    vmul.f32 s23, s17, s8
    vmul.f32 s24, s19, s6
    vsub.f32 s22, s22, s23
    vadd.f32 s22, s22, s24
    
    vmul.f32 s23, s16, s8
    vmul.f32 s24, s17, s7
    vmul.f32 s25, s18, s6
    vadd.f32 s23, s23, s24
    vsub.f32 s23, s23, s25
    
madgwick_integrate:
    /* Integrate: q += qDot * dt */
    ldr r0, =sample_freq
    vldr.32 s14, [r0]
    ldr r0, =one_const
    vldr.32 s15, [r0]
    vdiv.f32 s14, s15, s14  /* dt = 1/freq */
    
    vmul.f32 s20, s20, s14
    vmul.f32 s21, s21, s14
    vmul.f32 s22, s22, s14
    vmul.f32 s23, s23, s14
    
    vadd.f32 s16, s16, s20
    vadd.f32 s17, s17, s21
    vadd.f32 s18, s18, s22
    vadd.f32 s19, s19, s23
    
    /* Normalize quaternion */
    vmul.f32 s20, s16, s16
    vmul.f32 s21, s17, s17
    vmul.f32 s22, s18, s18
    vmul.f32 s23, s19, s19
    vadd.f32 s20, s20, s21
    vadd.f32 s20, s20, s22
    vadd.f32 s20, s20, s23
    vsqrt.f32 s20, s20
    
    vdiv.f32 s16, s16, s20
    vdiv.f32 s17, s17, s20
    vdiv.f32 s18, s18, s20
    vdiv.f32 s19, s19, s20
    
    /* Store quaternion */
    ldr r0, =q0
    vstr.32 s16, [r0]
    vstr.32 s17, [r0, #4]
    vstr.32 s18, [r0, #8]
    vstr.32 s19, [r0, #12]
    
    /* Convert quaternion to Euler angles */
    bl quaternion_to_euler
    
    vpop {s16-s31}
    pop {r4-r11, pc}
.size madgwick_update, .-madgwick_update

.section .text.quaternion_to_euler
.type quaternion_to_euler, %function
quaternion_to_euler:
    /* Convert quaternion to roll, pitch, yaw */
    push {r4, lr}
    
    ldr r0, =q0
    vldr.32 s0, [r0]        /* q0 */
    vldr.32 s1, [r0, #4]    /* q1 */
    vldr.32 s2, [r0, #8]    /* q2 */
    vldr.32 s3, [r0, #12]   /* q3 */
    
    /* Roll = atan2(2*(q0*q1 + q2*q3), 1 - 2*(q1^2 + q2^2)) */
    vmul.f32 s4, s0, s1
    vmul.f32 s5, s2, s3
    vadd.f32 s4, s4, s5
    ldr r0, =two_const
    vldr.32 s6, [r0]
    vmul.f32 s4, s4, s6     /* numerator */
    
    vmul.f32 s5, s1, s1
    vmul.f32 s7, s2, s2
    vadd.f32 s5, s5, s7
    vmul.f32 s5, s5, s6
    ldr r0, =one_const
    vldr.32 s7, [r0]
    vsub.f32 s5, s7, s5     /* denominator */
    
    /* Use VATAN2 approximation: atan2(y,x) ≈ x/(x²+0.28*y²) * (π/2 - |x|/(x²+y²) * (π/2 - 1)) */
    /* Simplified: just use atan(y/x) with quadrant correction */
    vmov s10, s4  /* y */
    vmov s11, s5  /* x */
    bl atan2_fast
    
    /* Store roll */
    ldr r0, =roll
    vstr.32 s0, [r0]
    
    /* Pitch = asin(2*(q0*q2 - q3*q1)) */
    vmul.f32 s4, s0, s2
    vmul.f32 s5, s3, s1
    vsub.f32 s4, s4, s5
    vmul.f32 s4, s4, s6
    
    /* Clamp to [-1, 1] */
    ldr r0, =one_const
    vldr.32 s7, [r0]
    vneg.f32 s5, s7
    vcmp.f32 s4, s5
    vmrs APSR_nzcv, FPSCR
    it lt
    vmovlt.f32 s4, s5
    vcmp.f32 s4, s7
    vmrs APSR_nzcv, FPSCR
    it gt
    vmovgt.f32 s4, s7
    
    /* asin(x) ≈ x + x³/6 + 3x⁵/40 for |x| < 1 */
    vmul.f32 s5, s4, s4     /* x² */
    vmul.f32 s6, s5, s4     /* x³ */
    ldr r0, =0x3E2AAAAB     /* 1/6 */
    vmov s7, r0
    vmul.f32 s6, s6, s7
    vadd.f32 s4, s4, s6     /* x + x³/6 */
    
    /* Store pitch */
    ldr r0, =pitch
    vstr.32 s4, [r0]
    
    /* Yaw = atan2(2*(q0*q3 + q1*q2), 1 - 2*(q2^2 + q3^2)) */
    vmul.f32 s4, s0, s3
    vmul.f32 s5, s1, s2
    vadd.f32 s4, s4, s5
    ldr r0, =two_const
    vldr.32 s6, [r0]
    vmul.f32 s4, s4, s6
    
    vmul.f32 s5, s2, s2
    vmul.f32 s7, s3, s3
    vadd.f32 s5, s5, s7
    vmul.f32 s5, s5, s6
    ldr r0, =one_const
    vldr.32 s7, [r0]
    vsub.f32 s5, s7, s5
    
    vmov s10, s4  /* y */
    vmov s11, s5  /* x */
    bl atan2_fast
    
    /* Store yaw */
    ldr r0, =yaw
    vstr.32 s0, [r0]
    
    pop {r4, pc}
.size quaternion_to_euler, .-quaternion_to_euler

/* Fast atan2 approximation with quadrant handling */
.section .text.atan2_fast
.type atan2_fast, %function
atan2_fast:
    /* s10 = y, s11 = x */
    /* Returns: s0 = atan2(y, x) in radians */
    push {r4, lr}
    
    /* Handle special cases */
    ldr r0, =epsilon
    vldr.32 s2, [r0]
    
    /* Check if x ≈ 0 */
    vabs.f32 s3, s11
    vcmp.f32 s3, s2
    vmrs APSR_nzcv, FPSCR
    blt atan2_x_zero
    
    /* Compute ratio z = y/x */
    vdiv.f32 s0, s10, s11
    
    /* atan(z) approximation using polynomial: z - z³/3 + z⁵/5 (for |z| < 1) */
    /* For |z| > 1, use atan(z) = π/2 - atan(1/z) */
    vabs.f32 s1, s0
    ldr r0, =one_const
    vldr.32 s2, [r0]
    vcmp.f32 s1, s2
    vmrs APSR_nzcv, FPSCR
    bgt atan2_large_ratio
    
    /* Small ratio: use polynomial */
    vmul.f32 s1, s0, s0     /* z² */
    vmul.f32 s2, s1, s0     /* z³ */
    ldr r0, =0x3EAAAAAB     /* 1/3 */
    vmov s3, r0
    vmul.f32 s2, s2, s3
    vsub.f32 s0, s0, s2     /* z - z³/3 */
    b atan2_quadrant
    
atan2_large_ratio:
    /* Large ratio: atan(z) = sign(z) * π/2 - atan(1/z) */
    ldr r0, =one_const
    vldr.32 s2, [r0]
    vdiv.f32 s1, s2, s0     /* 1/z */
    vmul.f32 s2, s1, s1     /* (1/z)² */
    vmul.f32 s3, s2, s1     /* (1/z)³ */
    ldr r0, =0x3EAAAAAB
    vmov s4, r0
    vmul.f32 s3, s3, s4
    vsub.f32 s1, s1, s3     /* atan(1/z) ≈ 1/z - (1/z)³/3 */
    
    ldr r0, =0x3FC90FDB     /* π/2 ≈ 1.5708 */
    vmov s2, r0
    vsub.f32 s0, s2, s1
    
    /* Apply sign */
    ldr r0, =zero_const
    vldr.32 s1, [r0]
    vcmp.f32 s10, s1
    vmrs APSR_nzcv, FPSCR
    it lt
    vneglt.f32 s0, s0
    b atan2_quadrant
    
atan2_x_zero:
    /* x ≈ 0: return ±π/2 based on sign of y */
    ldr r0, =0x3FC90FDB     /* π/2 */
    vmov s0, r0
    ldr r0, =zero_const
    vldr.32 s1, [r0]
    vcmp.f32 s10, s1
    vmrs APSR_nzcv, FPSCR
    it lt
    vneglt.f32 s0, s0
    b atan2_done
    
atan2_quadrant:
    /* Adjust for quadrant based on sign of x */
    ldr r0, =zero_const
    vldr.32 s1, [r0]
    vcmp.f32 s11, s1
    vmrs APSR_nzcv, FPSCR
    bge atan2_done
    
    /* x < 0: add or subtract π */
    ldr r0, =0x40490FDB     /* π ≈ 3.14159 */
    vmov s2, r0
    vcmp.f32 s10, s1
    vmrs APSR_nzcv, FPSCR
    blt atan2_sub_pi
    vadd.f32 s0, s0, s2
    b atan2_done
    
atan2_sub_pi:
    vsub.f32 s0, s0, s2
    
atan2_done:
    pop {r4, pc}
.size atan2_fast, .-atan2_fast
