/* System initialization for STM32F427 */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/stm32f427.inc"

.section .text.SystemInit
.global SystemInit
.type SystemInit, %function
SystemInit:
    push {r4, lr}

    /* Enable FPU */
    ldr r0, =0xE000ED88
    ldr r1, [r0]
    orr r1, r1, #(0xF << 20)
    str r1, [r0]
    dsb
    isb

    /* Configure Flash latency (5 wait states for 168MHz) */
    ldr r0, =FLASH_ACR
    ldr r1, =0x00000105  /* 5 WS, prefetch, instruction cache, data cache */
    str r1, [r0]

    /* Enable HSE (High Speed External oscillator) */
    ldr r0, =RCC_CR
    ldr r1, [r0]
    orr r1, r1, #(1 << 16)  /* HSEON */
    str r1, [r0]

wait_hse:
    ldr r1, [r0]
    tst r1, #(1 << 17)  /* HSERDY */
    beq wait_hse

    /* Configure PLL: HSE=8MHz, VCO=336MHz, PLLCLK=168MHz */
    ldr r0, =RCC_PLLCFGR
    ldr r1, =0x07402A04  /* PLLM=4, PLLN=168, PLLP=2, PLLQ=7, HSE */
    str r1, [r0]

    /* Enable PLL */
    ldr r0, =RCC_CR
    ldr r1, [r0]
    orr r1, r1, #(1 << 24)  /* PLLON */
    str r1, [r0]

wait_pll:
    ldr r1, [r0]
    tst r1, #(1 << 25)  /* PLLRDY */
    beq wait_pll

    /* Select PLL as system clock */
    ldr r0, =RCC_CFGR
    ldr r1, [r0]
    bic r1, r1, #0x03
    orr r1, r1, #0x02  /* SW = PLL */
    str r1, [r0]

wait_sysclk:
    ldr r1, [r0]
    and r1, r1, #0x0C
    cmp r1, #0x08  /* SWS = PLL */
    bne wait_sysclk

    /* Enable peripheral clocks */
    ldr r0, =RCC_AHB1ENR
    ldr r1, =0x000001FF  /* Enable GPIOA-I */
    str r1, [r0]

    ldr r0, =RCC_APB2ENR
    ldr r1, =0x00004001  /* Enable USART1, SYSCFG */
    str r1, [r0]

    pop {r4, pc}

.size SystemInit, .-SystemInit
