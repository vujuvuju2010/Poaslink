/* PWM control for 8 thrusters */

.syntax unified
.cpu cortex-m4
.thumb

.include "include/stm32f427.inc"

/* PWM output values for 8 motors (1000-2000us) */
.section .bss
.align 4
.global motor_pwm
motor_pwm:
    .space 32  /* 8 motors x 4 bytes each */

.section .text.pwm_init
.global pwm_init
.type pwm_init, %function
pwm_init:
    push {r4-r6, lr}

    /* Initialize all 8 motors to neutral (1500us) */
    ldr r0, =motor_pwm
    ldr r1, =1500
    mov r2, #8
init_motors_loop:
    str r1, [r0], #4
    subs r2, r2, #1
    bne init_motors_loop

    /* Initialize TIM1 for channels 1-4 (motors 0-3) */
    ldr r0, =TIM1_BASE
    ldr r1, =83          /* Prescaler: 168MHz / 84 = 2MHz */
    str r1, [r0, #TIM_PSC]
    ldr r1, =39999       /* ARR: 2MHz / 40000 = 50Hz */
    str r1, [r0, #TIM_ARR]
    ldr r1, =3000        /* Neutral: 1500us * 2 ticks/us */
    str r1, [r0, #TIM_CCR1]
    str r1, [r0, #TIM_CCR1 + 4]   /* CCR2 */
    str r1, [r0, #TIM_CCR1 + 8]   /* CCR3 */
    str r1, [r0, #TIM_CCR1 + 12]  /* CCR4 */
    ldr r1, =0x01
    str r1, [r0, #TIM_CR1]

    /* Initialize TIM2 for channels 1-4 (motors 4-7) */
    ldr r0, =TIM2_BASE
    ldr r1, =83
    str r1, [r0, #TIM_PSC]
    ldr r1, =39999
    str r1, [r0, #TIM_ARR]
    ldr r1, =3000
    str r1, [r0, #TIM_CCR1]
    str r1, [r0, #TIM_CCR1 + 4]
    str r1, [r0, #TIM_CCR1 + 8]
    str r1, [r0, #TIM_CCR1 + 12]
    ldr r1, =0x01
    str r1, [r0, #TIM_CR1]

    pop {r4-r6, pc}
.size pwm_init, .-pwm_init

/* Set thruster PWM value (1000-2000us) */
.section .text.set_thruster_pwm
.global set_thruster_pwm
.type set_thruster_pwm, %function
set_thruster_pwm:
    /* r0 = channel (0-7), r1 = pulse width in us */
    push {r4-r5}
    
    /* Clamp to 1000-2000us range */
    ldr r2, =1000
    cmp r1, r2
    it lt
    movlt r1, r2
    ldr r2, =2000
    cmp r1, r2
    it gt
    movgt r1, r2
    
    /* Store in motor_pwm array */
    ldr r2, =motor_pwm
    str r1, [r2, r0, lsl #2]
    
    /* Convert us to timer ticks (2 ticks per us) */
    lsl r1, r1, #1
    
    /* Select timer and channel based on motor number */
    cmp r0, #4
    blt tim1_channel
    
    /* TIM2 for motors 4-7 */
    ldr r2, =TIM2_BASE
    sub r0, r0, #4
    b set_ccr
    
tim1_channel:
    /* TIM1 for motors 0-3 */
    ldr r2, =TIM1_BASE
    
set_ccr:
    /* Calculate CCR offset: CCR1 + (channel * 4) */
    add r2, r2, #TIM_CCR1
    str r1, [r2, r0, lsl #2]
    
    pop {r4-r5}
    bx lr
.size set_thruster_pwm, .-set_thruster_pwm

/* Update all 8 motors from motor_pwm array */
.section .text.pwm_update_all
.global pwm_update_all
.type pwm_update_all, %function
pwm_update_all:
    push {r4-r6, lr}
    
    ldr r4, =motor_pwm
    mov r5, #0
    
update_loop:
    ldr r1, [r4, r5, lsl #2]
    mov r0, r5
    bl set_thruster_pwm
    add r5, r5, #1
    cmp r5, #8
    blt update_loop
    
    pop {r4-r6, pc}
.size pwm_update_all, .-pwm_update_all
