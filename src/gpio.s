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

    /* Configure LED pin (example: PE12) */
    ldr r0, =GPIOE_BASE
    
    /* Set PE12 as output */
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0x3 << 24)
    orr r1, r1, #(0x1 << 24)
    str r1, [r0, #GPIO_MODER]
    
    /* Set output type to push-pull */
    ldr r1, [r0, #GPIO_OTYPER]
    bic r1, r1, #(1 << 12)
    str r1, [r0, #GPIO_OTYPER]
    
    /* Set speed to high */
    ldr r1, [r0, #GPIO_OSPEEDR]
    orr r1, r1, #(0x3 << 24)
    str r1, [r0, #GPIO_OSPEEDR]

    pop {r4, pc}
.size gpio_init, .-gpio_init

/* Toggle LED */
.section .text.gpio_toggle_led
.global gpio_toggle_led
.type gpio_toggle_led, %function
gpio_toggle_led:
    ldr r0, =GPIOE_BASE
    ldr r1, [r0, #GPIO_ODR]
    eor r1, r1, #(1 << 12)
    str r1, [r0, #GPIO_ODR]
    bx lr
.size gpio_toggle_led, .-gpio_toggle_led
