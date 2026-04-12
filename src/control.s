/* Control loop for 8-motor underwater vehicle */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/poaslink.inc"

.section .bss
.align 4
.global depth_setpoint
.global roll_setpoint
.global pitch_setpoint
.global yaw_setpoint
depth_setpoint:     .space 4
current_depth:      .space 4
roll_setpoint:      .space 4
pitch_setpoint:     .space 4
yaw_setpoint:       .space 4

/* Control outputs: forward, lateral, vertical, roll, pitch, yaw */
.global thrust_forward
.global thrust_lateral
.global thrust_vertical
.global thrust_roll
.global thrust_pitch
.global thrust_yaw
thrust_forward:     .space 4
thrust_lateral:     .space 4
thrust_vertical:    .space 4
thrust_roll:        .space 4
thrust_pitch:       .space 4
thrust_yaw:         .space 4

.section .rodata
.align 4
zero_float:     .float 0.0

.section .text.control_loop
.global control_loop
.type control_loop, %function
control_loop:
    push {r4-r7, lr}
    
    /* Check vehicle mode */
    ldr r0, =vehicle_mode
    ldr r0, [r0]
    
    cmp r0, #MODE_MANUAL
    beq manual_mode
    cmp r0, #MODE_STABILIZE
    beq stabilize_mode
    cmp r0, #MODE_DEPTH_HOLD
    beq depth_hold_mode
    
    /* Default: disarmed - zero all outputs */
    b zero_outputs
    
manual_mode:
    /* Manual mode: thrust values already set by POASLink */
    b control_exit
    
stabilize_mode:
    /* Stabilize: auto-level roll/pitch, manual vertical/yaw */
    /* Keep forward/lateral from manual input */
    
    /* Roll stabilization: target = 0 */
    ldr r0, =pid_roll
    ldr r1, =zero_float
    vldr.32 s0, [r1]
    bl get_attitude
    vmov.f32 s1, s0  /* current roll */
    bl pid_compute
    ldr r0, =thrust_roll
    vstr.32 s0, [r0]
    
    /* Pitch stabilization: target = 0 */
    ldr r0, =pid_pitch
    ldr r1, =zero_float
    vldr.32 s0, [r1]
    bl get_attitude
    vmov.f32 s1, s1  /* current pitch */
    bl pid_compute
    ldr r0, =thrust_pitch
    vstr.32 s0, [r0]
    
    /* Yaw and vertical from manual input (already set) */
    b control_exit
    
depth_hold_mode:
    /* Depth hold: maintain target depth */
    ldr r0, =pid_depth
    ldr r1, =depth_setpoint
    vldr.32 s0, [r1]
    bl get_depth
    vmov.f32 s1, s0  /* current depth */
    ldr r0, =pid_depth
    vldr.32 s0, [r1]
    bl pid_compute
    ldr r0, =thrust_vertical
    vstr.32 s0, [r0]
    
    /* Roll/pitch stabilization */
    ldr r0, =pid_roll
    ldr r1, =zero_float
    vldr.32 s0, [r1]
    bl get_attitude
    vmov.f32 s1, s0
    bl pid_compute
    ldr r0, =thrust_roll
    vstr.32 s0, [r0]
    
    ldr r0, =pid_pitch
    ldr r1, =zero_float
    vldr.32 s0, [r1]
    bl get_attitude
    vmov.f32 s1, s1
    bl pid_compute
    ldr r0, =thrust_pitch
    vstr.32 s0, [r0]
    
    /* Forward/lateral/yaw from manual input */
    b control_exit
    
zero_outputs:
    ldr r0, =thrust_forward
    ldr r1, =zero_float
    vldr.32 s0, [r1]
    vstr.32 s0, [r0]
    vstr.32 s0, [r0, #4]
    vstr.32 s0, [r0, #8]
    vstr.32 s0, [r0, #12]
    vstr.32 s0, [r0, #16]
    vstr.32 s0, [r0, #20]
    
control_exit:
    /* Check if armed */
    ldr r0, =armed
    ldr r0, [r0]
    cmp r0, #0
    beq zero_outputs
    
    pop {r4-r7, pc}
.size control_loop, .-control_loop

/* 8-Motor Thruster Mixing Matrix
 * Standard vectored configuration:
 * Motors 0-3: Vertical thrusters (corners)
 * Motors 4-7: Horizontal thrusters (forward/lateral/yaw)
 */
.section .text.update_thrusters
.global update_thrusters
.type update_thrusters, %function
update_thrusters:
    push {r4-r8, lr}
    
    /* Load control inputs */
    ldr r4, =thrust_forward
    vldr.32 s0, [r4]        /* Forward */
    vldr.32 s1, [r4, #4]    /* Lateral */
    vldr.32 s2, [r4, #8]    /* Vertical */
    vldr.32 s3, [r4, #12]   /* Roll */
    vldr.32 s4, [r4, #16]   /* Pitch */
    vldr.32 s5, [r4, #20]   /* Yaw */
    
    /* Motor 0 (Front-Left Vertical): vertical + roll - pitch */
    vmov.f32 s8, s2
    vadd.f32 s8, s8, s3
    vsub.f32 s8, s8, s4
    bl float_to_pwm
    mov r1, r0
    mov r0, #0
    bl set_thruster_pwm
    
    /* Motor 1 (Front-Right Vertical): vertical - roll - pitch */
    vmov.f32 s8, s2
    vsub.f32 s8, s8, s3
    vsub.f32 s8, s8, s4
    bl float_to_pwm
    mov r1, r0
    mov r0, #1
    bl set_thruster_pwm
    
    /* Motor 2 (Rear-Left Vertical): vertical + roll + pitch */
    vmov.f32 s8, s2
    vadd.f32 s8, s8, s3
    vadd.f32 s8, s8, s4
    bl float_to_pwm
    mov r1, r0
    mov r0, #2
    bl set_thruster_pwm
    
    /* Motor 3 (Rear-Right Vertical): vertical - roll + pitch */
    vmov.f32 s8, s2
    vsub.f32 s8, s8, s3
    vadd.f32 s8, s8, s4
    bl float_to_pwm
    mov r1, r0
    mov r0, #3
    bl set_thruster_pwm
    
    /* Motor 4 (Front-Left Horizontal): forward - lateral + yaw */
    vmov.f32 s8, s0
    vsub.f32 s8, s8, s1
    vadd.f32 s8, s8, s5
    bl float_to_pwm
    mov r1, r0
    mov r0, #4
    bl set_thruster_pwm
    
    /* Motor 5 (Front-Right Horizontal): forward + lateral - yaw */
    vmov.f32 s8, s0
    vadd.f32 s8, s8, s1
    vsub.f32 s8, s8, s5
    bl float_to_pwm
    mov r1, r0
    mov r0, #5
    bl set_thruster_pwm
    
    /* Motor 6 (Rear-Left Horizontal): forward + lateral + yaw */
    vmov.f32 s8, s0
    vadd.f32 s8, s8, s1
    vadd.f32 s8, s8, s5
    bl float_to_pwm
    mov r1, r0
    mov r0, #6
    bl set_thruster_pwm
    
    /* Motor 7 (Rear-Right Horizontal): forward - lateral - yaw */
    vmov.f32 s8, s0
    vsub.f32 s8, s8, s1
    vsub.f32 s8, s8, s5
    bl float_to_pwm
    mov r1, r0
    mov r0, #7
    bl set_thruster_pwm
    
    pop {r4-r8, pc}
.size update_thrusters, .-update_thrusters

/* Float constants for PWM conversion */
.section .rodata
.align 4
const_500:      .float 500.0
const_1000:     .float 1000.0
const_neg1:     .float -1.0
const_pos1:     .float 1.0

/* Convert float thrust (-1.0 to 1.0) to PWM (1000-2000us) */
.section .text.float_to_pwm
.type float_to_pwm, %function
float_to_pwm:
    /* Input: s8 = thrust value (-1.0 to 1.0) */
    /* Output: r0 = PWM value (1000-2000us) */
    
    /* Clamp to -1.0 to 1.0 */
    ldr r0, =const_neg1
    vldr.32 s9, [r0]
    ldr r0, =const_pos1
    vldr.32 s10, [r0]
    vcmp.f32 s8, s9
    vmrs APSR_nzcv, FPSCR
    it lt
    vmovlt.f32 s8, s9
    vcmp.f32 s8, s10
    vmrs APSR_nzcv, FPSCR
    it gt
    vmovgt.f32 s8, s10
    
    /* Scale: (thrust + 1.0) * 500 + 1000 */
    ldr r0, =const_1000
    vldr.32 s9, [r0]
    vadd.f32 s8, s8, s9
    ldr r0, =const_500
    vldr.32 s9, [r0]
    vmul.f32 s8, s8, s9
    ldr r0, =const_1000
    vldr.32 s9, [r0]
    vadd.f32 s8, s8, s9
    
    /* Convert to integer */
    vcvt.u32.f32 s8, s8
    vmov r0, s8
    
    bx lr
.size float_to_pwm, .-float_to_pwm
