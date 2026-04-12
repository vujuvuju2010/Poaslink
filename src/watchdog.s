/* Independent Watchdog (IWDG) Driver */

.syntax unified
.cpu cortex-m4
.thumb

.include "include/stm32f427.inc"

/* IWDG Keys */
.equ IWDG_KEY_RELOAD,   0xAAAA
.equ IWDG_KEY_ENABLE,   0xCCCC
.equ IWDG_KEY_WRITE,    0x5555

.section .text.watchdog_init
.global watchdog_init
.type watchdog_init, %function
watchdog_init:
    /* Initialize IWDG with ~2 second timeout */
    push {r4, lr}
    
    ldr r4, =IWDG_BASE
    
    /* Enable write access to IWDG_PR and IWDG_RLR */
    ldr r0, =IWDG_KEY_WRITE
    str r0, [r4, #IWDG_KR]
    
    /* Set prescaler to 256 (LSI/256 = ~125Hz) */
    mov r0, #6  /* PR = 6 → divider = 256 */
    str r0, [r4, #IWDG_PR]
    
    /* Set reload value for ~2 seconds (250 counts at 125Hz) */
    movw r0, #250
    str r0, [r4, #IWDG_RLR]
    
    /* Wait for registers to update */
    ldr r0, =10000
wait_update:
    ldr r1, [r4, #IWDG_SR]
    cmp r1, #0
    beq update_done
    subs r0, r0, #1
    bne wait_update
    
update_done:
    /* Reload counter */
    ldr r0, =IWDG_KEY_RELOAD
    str r0, [r4, #IWDG_KR]
    
    /* Start watchdog */
    ldr r0, =IWDG_KEY_ENABLE
    str r0, [r4, #IWDG_KR]
    
    pop {r4, pc}
.size watchdog_init, .-watchdog_init

.section .text.watchdog_kick
.global watchdog_kick
.type watchdog_kick, %function
watchdog_kick:
    /* Reload watchdog counter */
    ldr r0, =IWDG_BASE
    ldr r1, =IWDG_KEY_RELOAD
    str r1, [r0, #IWDG_KR]
    bx lr
.size watchdog_kick, .-watchdog_kick
