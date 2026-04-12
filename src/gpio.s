/* GPIO initialization and control */

.syntax unified
.cpu cortex-m4
.thumb

.include "include/stm32f427.inc"

.section .text.gpio_init
.global gpio_init
.type gpio_init, %function
gpio_init:
    push {r4, lr}

    /* Configure Pixhawk 2.4.8 LED pins */
    /* PB11 = Red LED (FMU B/E) */
    /* PB1 = Green LED */
    /* PB3 = Blue LED */
    
    ldr r0, =GPIOB_BASE
    
    /* Set PB1, PB3, PB11 as outputs */
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0x3 << 2)   /* Clear PB1 */
    orr r1, r1, #(0x1 << 2)   /* Set PB1 output */
    bic r1, r1, #(0x3 << 6)   /* Clear PB3 */
    orr r1, r1, #(0x1 << 6)   /* Set PB3 output */
    bic r1, r1, #(0x3 << 22)  /* Clear PB11 */
    orr r1, r1, #(0x1 << 22)  /* Set PB11 output */
    str r1, [r0, #GPIO_MODER]
    
    /* Set output type to push-pull */
    ldr r1, [r0, #GPIO_OTYPER]
    bic r1, r1, #(1 << 1)   /* PB1 push-pull */
    bic r1, r1, #(1 << 3)   /* PB3 push-pull */
    bic r1, r1, #(1 << 11)  /* PB11 push-pull */
    str r1, [r0, #GPIO_OTYPER]
    
    /* Set speed to high */
    ldr r1, [r0, #GPIO_OSPEEDR]
    orr r1, r1, #(0x3 << 2)   /* PB1 high speed */
    orr r1, r1, #(0x3 << 6)   /* PB3 high speed */
    orr r1, r1, #(0x3 << 22)  /* PB11 high speed */
    str r1, [r0, #GPIO_OSPEEDR]
    
    /* Turn on red LED initially to show boot */
    ldr r1, [r0, #GPIO_ODR]
    orr r1, r1, #(1 << 11)  /* PB11 = 1 (Red LED ON) */
    str r1, [r0, #GPIO_ODR]

    pop {r4, pc}
.size gpio_init, .-gpio_init

/* Toggle Red LED (PB11) */
.section .text.gpio_toggle_led
.global gpio_toggle_led
.type gpio_toggle_led, %function
gpio_toggle_led:
    ldr r0, =GPIOB_BASE
    ldr r1, [r0, #GPIO_ODR]
    eor r1, r1, #(1 << 11)  /* Toggle PB11 */
    str r1, [r0, #GPIO_ODR]
    bx lr
.size gpio_toggle_led, .-gpio_toggle_led

/* Set LED state directly */
.section .text.gpio_set_led
.global gpio_set_led
.type gpio_set_led, %function
gpio_set_led:
    /* r0 = LED number (1=green, 3=blue, 11=red), r1 = state (0=off, 1=on) */
    push {r4, lr}
    ldr r2, =GPIOB_BASE
    ldr r3, [r2, #GPIO_ODR]
    
    cmp r1, #0
    beq led_off
    
led_on:
    mov r4, #1
    lsl r4, r4, r0
    orr r3, r3, r4
    b led_write
    
led_off:
    mov r4, #1
    lsl r4, r4, r0
    bic r3, r3, r4
    
led_write:
    str r3, [r2, #GPIO_ODR]
    pop {r4, pc}
.size gpio_set_led, .-gpio_set_led
