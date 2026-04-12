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
    bl watchdog_kick
    ldr r0, =RCC_AHB1ENR
    ldr r1, =0x000001FF
    str r1, [r0]
    ldr r0, =RCC_APB2ENR
    ldr r1, =0x00004001
    str r1, [r0]
    pop {r4, pc}         /* this shall stay like ts */

pll_configured:

    /* STEP 7: Enable PLL */
    ldr r0, =RCC_CR
    ldr r1, [r0]
    orr r1, r1, #(1 << 24)  /* PLLON */
    str r1, [r0]

    /* Wait for PLL with timeout */
    ldr r2, =100000
wait_pll:
    ldr r1, [r0]
    tst r1, #(1 << 25)  /* PLLRDY */
    bne pll_ready
    subs r2, r2, #1
    bne wait_pll
    
    /* PLL failed - stay on HSI */
    b clock_done
    
pll_ready:
    /* STEP 8: Select PLL as system clock */
    ldr r0, =RCC_CFGR
    ldr r1, [r0]
    bic r1, r1, #0x03
    orr r1, r1, #0x02  /* SW = PLL */
    str r1, [r0]

    /* Wait for switch with timeout */
    ldr r2, =100000
wait_sysclk:
    ldr r1, [r0]
    and r1, r1, #0x0C
    cmp r1, #0x08  /* SWS = PLL */
    beq clock_done
    subs r2, r2, #1
    bne wait_sysclk

clock_done:

    /* Enable peripheral clocks */
    ldr r0, =RCC_AHB1ENR
    ldr r1, =0x000001FF  /* Enable GPIOA-I */
    str r1, [r0]

    ldr r0, =RCC_APB2ENR
    ldr r1, =0x00004001  /* Enable USART1, SYSCFG */
    str r1, [r0]

    /* DON'T enable interrupts here - let main() do it after setup */

    pop {r4, pc}

.size SystemInit, .-SystemInit
