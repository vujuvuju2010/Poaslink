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

    /* Enable TIM1 and TIM2 clocks */
    ldr r0, =RCC_APB2ENR
    ldr r1, [r0]
    orr r1, r1, #(1 << 0)  /* TIM1EN */
    str r1, [r0]
    
    ldr r0, =RCC_APB1ENR
    ldr r1, [r0]
    orr r1, r1, #(1 << 0)  /* TIM2EN */
    str r1, [r0]

    /* Configure GPIO pins for PWM output */
    /* TIM1: PE9(CH1), PE11(CH2), PE13(CH3), PE14(CH4) */
    ldr r0, =GPIOE_BASE
    
    /* Set alternate function mode */
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0x3 << 18)  /* PE9 */
    orr r1, r1, #(0x2 << 18)
    bic r1, r1, #(0x3 << 22)  /* PE11 */
    orr r1, r1, #(0x2 << 22)
    bic r1, r1, #(0x3 << 26)  /* PE13 */
    orr r1, r1, #(0x2 << 26)
    bic r1, r1, #(0x3 << 28)  /* PE14 */
    orr r1, r1, #(0x2 << 28)
    str r1, [r0, #GPIO_MODER]
    
    /* Set AF1 (TIM1) for PE9, PE11, PE13, PE14 */
    ldr r1, [r0, #GPIO_AFRH]
    bic r1, r1, #(0xF << 4)   /* PE9 */
    orr r1, r1, #(0x1 << 4)
    bic r1, r1, #(0xF << 12)  /* PE11 */
    orr r1, r1, #(0x1 << 12)
    bic r1, r1, #(0xF << 20)  /* PE13 */
    orr r1, r1, #(0x1 << 20)
    bic r1, r1, #(0xF << 24)  /* PE14 */
    orr r1, r1, #(0x1 << 24)
    str r1, [r0, #GPIO_AFRH]
    
    /* Set high speed */
    ldr r1, [r0, #GPIO_OSPEEDR]
    orr r1, r1, #(0x3 << 18)
    orr r1, r1, #(0x3 << 22)
    orr r1, r1, #(0x3 << 26)
    orr r1, r1, #(0x3 << 28)
    str r1, [r0, #GPIO_OSPEEDR]

    /* TIM2: PA0(CH1), PA1(CH2), PA2(CH3), PA3(CH4) */
    ldr r0, =GPIOA_BASE
    
    /* Set alternate function mode */
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0xFF)       /* PA0-3 */
    orr r1, r1, #(0xAA)       /* Alternate function */
    str r1, [r0, #GPIO_MODER]
    
    /* Set AF1 (TIM2) */
    ldr r1, [r0, #GPIO_AFRL]
    movw r2, #0xFFFF
    bic r1, r1, r2
    movw r2, #0x1111
    orr r1, r1, r2
    str r1, [r0, #GPIO_AFRL]
    
    /* Set high speed */
    ldr r1, [r0, #GPIO_OSPEEDR]
    orr r1, r1, #(0xFF)
    str r1, [r0, #GPIO_OSPEEDR]

    /* Initialize TIM1 for channels 1-4 (motors 0-3) */
    ldr r0, =TIM1_BASE
    
    /* Prescaler: 168MHz / 84 = 2MHz */
    ldr r1, =83
    str r1, [r0, #TIM_PSC]
    
    /* ARR: 2MHz / 40000 = 50Hz */
    ldr r1, =39999
    str r1, [r0, #TIM_ARR]
    
    /* Neutral: 1500us * 2 ticks/us = 3000 */
    ldr r1, =3000
    str r1, [r0, #TIM_CCR1]
    str r1, [r0, #TIM_CCR1 + 4]   /* CCR2 */
    str r1, [r0, #TIM_CCR1 + 8]   /* CCR3 */
    str r1, [r0, #TIM_CCR1 + 12]  /* CCR4 */
    
    /* Configure PWM mode 1 for all channels */
    ldr r1, =0x6868  /* OC1M=110, OC2M=110 (PWM mode 1) */
    str r1, [r0, #0x18]  /* CCMR1 */
    ldr r1, =0x6868  /* OC3M=110, OC4M=110 */
    str r1, [r0, #0x1C]  /* CCMR2 */
    
    /* Enable outputs */
    ldr r1, =0x1111  /* CC1E, CC2E, CC3E, CC4E */
    str r1, [r0, #0x20]  /* CCER */
    
    /* Main output enable (TIM1 specific) */
    ldr r1, [r0, #0x44]  /* BDTR */
    orr r1, r1, #(1 << 15)  /* MOE */
    str r1, [r0, #0x44]
    
    /* Enable counter */
    ldr r1, =0x01  /* CEN */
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
    
    /* Configure PWM mode 1 */
    ldr r1, =0x6868
    str r1, [r0, #0x18]  /* CCMR1 */
    ldr r1, =0x6868
    str r1, [r0, #0x1C]  /* CCMR2 */
    
    /* Enable outputs */
    ldr r1, =0x1111
    str r1, [r0, #0x20]  /* CCER */
    
    /* Enable counter */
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
