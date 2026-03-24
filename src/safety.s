/* Safety and monitoring functions */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.section .rodata
.align 4
zero_float_safety:  .float 0.0

.section .text.safety_check
.global safety_check
.type safety_check, %function
safety_check:
    push {r4-r6, lr}
    
    /* Check depth limits */
    bl check_depth_limits
    cmp r0, #0
    bne depth_exceeded
    
    b safety_exit
    
depth_exceeded:
    /* Stop vertical movement if depth limit hit */
    ldr r0, =thrust_vertical
    ldr r1, =zero_float_safety
    vldr.32 s0, [r1]
    vstr.32 s0, [r0]
    
safety_exit:
    pop {r4-r6, pc}
.size safety_check, .-safety_check

/* Check depth limits */
.section .text.check_depth_limits
.global check_depth_limits
.type check_depth_limits, %function
check_depth_limits:
    push {r4, lr}
    
    bl get_depth
    
    /* Check max depth (e.g., 100m) */
    ldr r0, =0x42C80000  /* 100.0 */
    vmov s1, r0
    vcmp.f32 s0, s1
    vmrs APSR_nzcv, FPSCR
    bgt depth_limit_fail
    
    /* Check min depth (surface = 0m) */
    ldr r0, =zero_float_safety
    vldr.32 s1, [r0]
    vcmp.f32 s0, s1
    vmrs APSR_nzcv, FPSCR
    blt depth_limit_fail
    
    mov r0, #0  /* OK */
    b depth_check_done
    
depth_limit_fail:
    mov r0, #1  /* Limit exceeded */
    
depth_check_done:
    pop {r4, pc}
.size check_depth_limits, .-check_depth_limits
