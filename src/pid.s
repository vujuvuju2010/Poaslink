/* PID Controller Implementation */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

/* PID state structure (16 bytes each) */
/* offset 0: kp (float) */
/* offset 4: ki (float) */
/* offset 8: kd (float) */
/* offset 12: integral (float) */
/* offset 16: prev_error (float) */
/* offset 20: output_min (float) */
/* offset 24: output_max (float) */

.section .bss
.align 4
.global pid_depth
.global pid_roll
.global pid_pitch
.global pid_yaw
pid_depth:      .space 28
pid_roll:       .space 28
pid_pitch:      .space 28
pid_yaw:        .space 28

.section .rodata
.align 4
dt_control:     .float 0.01     /* 100Hz control loop */
zero_float:     .float 0.0
one_float:      .float 1.0
neg_one_float:  .float -1.0
two_float:      .float 2.0
three_float:    .float 3.0
four_float:     .float 4.0
half_float:     .float 0.5
point_one:      .float 0.1
neg_ten:        .float -10.0
ten:            .float 10.0

.section .text.pid_init
.global pid_init
.type pid_init, %function
pid_init:
    push {r4-r6, lr}
    
    /* Initialize depth PID: kp=2.0, ki=0.5, kd=1.0 */
    ldr r4, =pid_depth
    ldr r0, =two_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4]
    ldr r0, =half_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #4]
    ldr r0, =one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #8]
    ldr r0, =zero_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #12]   /* integral */
    vstr.32 s0, [r4, #16]   /* prev_error */
    ldr r0, =neg_one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #20]   /* output_min */
    ldr r0, =one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #24]   /* output_max */
    
    /* Initialize roll PID: kp=4.0, ki=0.1, kd=0.5 */
    ldr r4, =pid_roll
    ldr r0, =four_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4]
    ldr r0, =point_one
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #4]
    ldr r0, =half_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #8]
    ldr r0, =zero_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #12]
    vstr.32 s0, [r4, #16]
    ldr r0, =neg_one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #20]
    ldr r0, =one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #24]
    
    /* Initialize pitch PID: same as roll */
    ldr r4, =pid_pitch
    ldr r0, =four_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4]
    ldr r0, =point_one
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #4]
    ldr r0, =half_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #8]
    ldr r0, =zero_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #12]
    vstr.32 s0, [r4, #16]
    ldr r0, =neg_one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #20]
    ldr r0, =one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #24]
    
    /* Initialize yaw PID: kp=3.0, ki=0.05, kd=0.3 */
    ldr r4, =pid_yaw
    ldr r0, =three_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4]
    ldr r0, =0x3D4CCCCD  /* 0.05 */
    vmov s0, r0
    vstr.32 s0, [r4, #4]
    ldr r0, =0x3E99999A  /* 0.3 */
    vmov s0, r0
    vstr.32 s0, [r4, #8]
    ldr r0, =zero_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #12]
    vstr.32 s0, [r4, #16]
    ldr r0, =neg_one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #20]
    ldr r0, =one_float
    vldr.32 s0, [r0]
    vstr.32 s0, [r4, #24]
    
    pop {r4-r6, pc}
.size pid_init, .-pid_init

/* PID compute function */
.section .text.pid_compute
.global pid_compute
.type pid_compute, %function
pid_compute:
    /* r0 = PID structure pointer, s0 = setpoint, s1 = measurement */
    /* Returns: s0 = output */
    push {r4, lr}
    
    mov r4, r0
    
    /* Calculate error */
    vsub.f32 s2, s0, s1  /* error = setpoint - measurement */
    
    /* Load PID gains */
    vldr.32 s3, [r4]        /* kp */
    vldr.32 s4, [r4, #4]    /* ki */
    vldr.32 s5, [r4, #8]    /* kd */
    vldr.32 s6, [r4, #12]   /* integral */
    vldr.32 s7, [r4, #16]   /* prev_error */
    
    /* P term */
    vmul.f32 s8, s3, s2
    
    /* I term: integral += error * dt */
    ldr r0, =dt_control
    vldr.32 s9, [r0]
    vmul.f32 s10, s2, s9
    vadd.f32 s6, s6, s10
    
    /* Anti-windup: clamp integral */
    ldr r0, =neg_ten
    vldr.32 s10, [r0]
    ldr r0, =ten
    vldr.32 s11, [r0]
    vcmp.f32 s6, s10
    vmrs APSR_nzcv, FPSCR
    it lt
    vmovlt.f32 s6, s10
    vcmp.f32 s6, s11
    vmrs APSR_nzcv, FPSCR
    it gt
    vmovgt.f32 s6, s11
    
    vmul.f32 s9, s4, s6
    
    /* D term: (error - prev_error) / dt */
    vsub.f32 s10, s2, s7
    ldr r0, =dt_control
    vldr.32 s11, [r0]
    vdiv.f32 s10, s10, s11
    vmul.f32 s10, s5, s10
    
    /* Output = P + I + D */
    vadd.f32 s0, s8, s9
    vadd.f32 s0, s0, s10
    
    /* Clamp output */
    vldr.32 s8, [r4, #20]   /* output_min */
    vldr.32 s9, [r4, #24]   /* output_max */
    vcmp.f32 s0, s8
    vmrs APSR_nzcv, FPSCR
    it lt
    vmovlt.f32 s0, s8
    vcmp.f32 s0, s9
    vmrs APSR_nzcv, FPSCR
    it gt
    vmovgt.f32 s0, s9
    
    /* Store state */
    vstr.32 s6, [r4, #12]   /* integral */
    vstr.32 s2, [r4, #16]   /* prev_error */
    
    pop {r4, pc}
.size pid_compute, .-pid_compute

/* Reset PID controller */
.section .text.pid_reset
.global pid_reset
.type pid_reset, %function
pid_reset:
    /* r0 = PID structure pointer */
    ldr r1, =zero_float
    vldr.32 s0, [r1]
    vstr.32 s0, [r0, #12]   /* Clear integral */
    vstr.32 s0, [r0, #16]   /* Clear prev_error */
    bx lr
.size pid_reset, .-pid_reset
