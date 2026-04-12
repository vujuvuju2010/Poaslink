/* Startup code for STM32F427 - Pixhawk 2.4.8 */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/stm32f427.inc"

/* --------------------------------------------------------------------------
 * Vector Table
 * STM32F427 has 91 external IRQs (RM0090 Table 62).
 * Layout: 16 core exceptions + 91 device IRQs = 107 entries total.
 * -------------------------------------------------------------------------- */
.section .isr_vector,"a",%progbits
.global vector_table
.type vector_table, %object
vector_table:
    /* Core exceptions (16 entries) */
    .word _estack
    .word Reset_Handler
    .word NMI_Handler
    .word HardFault_Handler
    .word MemManage_Handler
    .word BusFault_Handler
    .word UsageFault_Handler
    .word 0                     /* Reserved */
    .word 0                     /* Reserved */
    .word 0                     /* Reserved */
    .word 0                     /* Reserved */
    .word SVC_Handler
    .word DebugMon_Handler
    .word 0                     /* Reserved */
    .word PendSV_Handler
    .word SysTick_Handler

    /* External IRQs 0-38 (39 entries) */
    .rept 39
    .word Default_Handler
    .endr

    /* IRQ 39: TIM7 */
    .word TIM7_IRQHandler

    /* IRQs 40-66 (27 entries) */
    .rept 27
    .word Default_Handler
    .endr

    /* IRQ 67: OTG_FS */
    .word OTG_FS_IRQHandler

    /* IRQs 68-81 (14 entries) */
    .rept 14
    .word Default_Handler
    .endr

    /* IRQ 82: OTG_HS */
    .word OTG_HS_IRQHandler

    /* IRQs 83-90 (8 entries — pad to 91 total external IRQs) */
    .rept 4
    .word Default_Handler
    .endr

.size vector_table, .-vector_table

/* --------------------------------------------------------------------------
 * PX4 Bootloader Firmware Descriptor
 *
 * Must land at flash_base + 0x19C (0x0800419C for app at 0x08004000).
 * image_size and CRC fields are patched by the APJ packing script post-build.
 * board_id = 50 (0x32) for Pixhawk 2.4.8.
 * -------------------------------------------------------------------------- */
.section .firmware_descriptor,"a",%progbits
.global firmware_descriptor
firmware_descriptor:
    .byte 'A', 'P', 'D', 'e', 's', 'c', '0', '0'   /* Magic              */
    .word 0x00000000    /* image_size  — patched by apj_tool post-build     */
    .word 0x00000000    /* image_crc   — patched by apj_tool post-build     */
    .word 0x00000000    /* reserved                                         */
    .word 0x00000000    /* reserved                                         */
    .word 0x00000032    /* board_id = 50 (Pixhawk 2.4.8)                   */
    .word 0x00000000    /* board_revision                                   */

/* --------------------------------------------------------------------------
 * Reset Handler
 * -------------------------------------------------------------------------- */
.section .text.Reset_Handler
.weak Reset_Handler
.type Reset_Handler, %function
.thumb_func
Reset_Handler:
    /* KICK WATCHDOG FIRST - bootloader may have 1-2 second timeout! */
    ldr  r0, =0x40003000    /* IWDG_KR */
    movw r1, #0xAAAA        /* IWDG_KEY_RELOAD */
    str  r1, [r0]
    
    /* 1. Set stack pointer */
    ldr r0, =_estack
    mov sp, r0

    /* 2. Disable interrupts */
    cpsid i

    /* 3. Kick IWDG again */
    ldr  r0, =0x40003000    /* IWDG_KR */
    movw r1, #0xAAAA        /* IWDG_KEY_RELOAD */
    str  r1, [r0]

    /* 4. Enable GPIOE clock (for boot LED) */
    ldr r0, =0x40023830     /* RCC_AHB1ENR */
    ldr r1, [r0]
    orr r1, r1, #(1 << 4)  /* GPIOEEN */
    str r1, [r0]

    /* 5. Configure PE12 as output (MODER bits [25:24] = 01) */
    ldr r0, =0x40021000     /* GPIOE_MODER */
    ldr r1, [r0]
    bic r1, r1, #(3 << 24)
    orr r1, r1, #(1 << 24)
    str r1, [r0]

    /* 6. Turn on LED (PE12 high) */
    ldr r0, =0x40021014     /* GPIOE_ODR */
    ldr r1, [r0]
    orr r1, r1, #(1 << 12)
    str r1, [r0]

    /* 7. Copy .data from flash to RAM */
    ldr r0, =_sdata
    ldr r1, =_edata
    ldr r2, =_sidata
    movs r3, #0
    b copy_check
copy_loop:
    ldr r4, [r2, r3]
    str r4, [r0, r3]
    adds r3, r3, #4
copy_check:
    adds r4, r0, r3
    cmp r4, r1
    bcc copy_loop

    /* 8. Zero .bss */
    ldr r0, =_sbss
    ldr r1, =_ebss
    movs r2, #0
    b bss_check
bss_loop:
    str r2, [r0]
    adds r0, r0, #4
bss_check:
    cmp r0, r1
    bcc bss_loop

    /* 9. Set VTOR — after .data/.bss init so RAM is valid first */
    ldr r0, =0xE000ED08     /* SCB_VTOR */
    ldr r1, =0x08004000     /* Application flash base */
    str r1, [r0]

    /* 10. Kick watchdog after init */
    bl watchdog_kick

    /* 11. Initialize system clocks to 168 MHz */
    bl SystemInit

    /* 12. Enable interrupts */
    cpsie i

    /* 13. Call main */
    bl main

hang:
    b hang

.size Reset_Handler, .-Reset_Handler

/* --------------------------------------------------------------------------
 * Default Handler (infinite loop)
 * -------------------------------------------------------------------------- */
.section .text.Default_Handler,"ax",%progbits
.weak Default_Handler
.thumb_func
Default_Handler:
    b Default_Handler
.size Default_Handler, .-Default_Handler

/* --------------------------------------------------------------------------
 * Exception / IRQ weak aliases
 *
 * HardFault_Handler is defined as a STRONG symbol in main.c.
 * Do NOT redefine it here — only declare .weak so the linker uses main.c.
 * -------------------------------------------------------------------------- */
.weak NMI_Handler
.thumb_func
.thumb_set NMI_Handler,Default_Handler

/* HardFault_Handler: weak declaration only — strong definition is in main.c */
.weak HardFault_Handler
.thumb_func
.thumb_set HardFault_Handler,Default_Handler

.weak MemManage_Handler
.thumb_func
.thumb_set MemManage_Handler,Default_Handler

.weak BusFault_Handler
.thumb_func
.thumb_set BusFault_Handler,Default_Handler

.weak UsageFault_Handler
.thumb_func
.thumb_set UsageFault_Handler,Default_Handler

.weak SVC_Handler
.thumb_func
.thumb_set SVC_Handler,Default_Handler

.weak DebugMon_Handler
.thumb_func
.thumb_set DebugMon_Handler,Default_Handler

.weak PendSV_Handler
.thumb_func
.thumb_set PendSV_Handler,Default_Handler

.weak SysTick_Handler
.thumb_func
.thumb_set SysTick_Handler,Default_Handler

.weak TIM7_IRQHandler
.thumb_func
.thumb_set TIM7_IRQHandler,Default_Handler

.weak OTG_FS_IRQHandler
.thumb_func
.thumb_set OTG_FS_IRQHandler,Default_Handler

.weak OTG_HS_IRQHandler
.thumb_func
.thumb_set OTG_HS_IRQHandler,Default_Handler