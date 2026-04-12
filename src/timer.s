/* Timer Interrupt for Precise Control Loop Timing */

.syntax unified
.cpu cortex-m4
.thumb

.include "include/stm32f427.inc"

.section .bss
.align 4
.global control_loop_flag
control_loop_flag:  .space 4

.section .text.timer_init
.global timer_init
.type timer_init, %function
timer_init:
    /* Setup TIM7 for 100Hz control loop interrupt */
    push {r4, lr}
    
    /* Enable TIM7 clock */
    ldr r0, =RCC_APB1ENR
    ldr r1, [r0]
    orr r1, r1, #(1 << 5)  /* TIM7EN */
    str r1, [r0]
    
    /* Configure TIM7 */
    ldr r0, =TIM7_BASE
    
    /* Prescaler: 84MHz / 8400 = 10kHz */
    ldr r1, =8399
    str r1, [r0, #TIM_PSC]
    
    /* Auto-reload: 10kHz / 100 = 100Hz */
    ldr r1, =99
    str r1, [r0, #TIM_ARR]
    
    /* Enable update interrupt */
    ldr r1, =0x01  /* UIE */
    str r1, [r0, #0x0C]  /* DIER */
    
    /* Enable TIM7 interrupt in NVIC (IRQ 55) */
    ldr r0, =0xE000E104  /* NVIC_ISER1 */
    ldr r1, =(1 << 23)   /* IRQ 55 = bit 23 in ISER1 */
    str r1, [r0]
    
    /* Start timer */
    ldr r0, =TIM7_BASE
    ldr r1, =0x01  /* CEN */
    str r1, [r0, #TIM_CR1]
    
    /* Initialize flag */
    ldr r0, =control_loop_flag
    mov r1, #0
    str r1, [r0]
    
    pop {r4, pc}
.size timer_init, .-timer_init

/* TIM7 Interrupt Handler - 100Hz */
.section .text.TIM7_IRQHandler
.global TIM7_IRQHandler
.type TIM7_IRQHandler, %function
TIM7_IRQHandler:
    /* Fast interrupt - no FPU usage, just set flag */
    push {r4, lr}
    
    /* Clear interrupt flag */
    ldr r0, =TIM7_BASE
    ldr r1, [r0, #0x10]  /* SR */
    bic r1, r1, #0x01    /* Clear UIF */
    str r1, [r0, #0x10]
    
    /* Set control loop flag */
    ldr r0, =control_loop_flag
    mov r1, #1
    str r1, [r0]
    
    /* Kick watchdog in interrupt */
    bl watchdog_kick
    
    pop {r4, pc}
.size TIM7_IRQHandler, .-TIM7_IRQHandler

/* Wait for next control loop tick */
.section .text.wait_control_tick
.global wait_control_tick
.type wait_control_tick, %function
wait_control_tick:
    push {r4, lr}
    
    ldr r4, =control_loop_flag
    
wait_tick_loop:
    /* Kick watchdog while waiting */
    bl watchdog_kick
    
    ldr r0, [r4]
    cmp r0, #0
    beq wait_tick_loop
    
    /* Clear flag */
    mov r0, #0
    str r0, [r4]
    
    pop {r4, pc}
.size wait_control_tick, .-wait_control_tick
