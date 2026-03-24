/* Startup code for STM32F427 - Pixhawk 2.4.8 */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/stm32f427.inc"

/* Vector Table */
.section .isr_vector,"a",%progbits
.type vector_table, %object
vector_table:
    .word _estack
    .word Reset_Handler
    .word NMI_Handler
    .word HardFault_Handler
    .word MemManage_Handler
    .word BusFault_Handler
    .word UsageFault_Handler
    .word 0
    .word 0
    .word 0
    .word 0
    .word SVC_Handler
    .word DebugMon_Handler
    .word 0
    .word PendSV_Handler
    .word SysTick_Handler
    /* External interrupts */
    .rept 82
    .word Default_Handler
    .endr

.size vector_table, .-vector_table

/* Reset Handler */
.section .text.Reset_Handler
.weak Reset_Handler
.type Reset_Handler, %function
Reset_Handler:
    /* Copy data from flash to RAM */
    ldr r0, =_sdata
    ldr r1, =_edata
    ldr r2, =_sidata
    movs r3, #0
    b copy_data_check

copy_data_loop:
    ldr r4, [r2, r3]
    str r4, [r0, r3]
    adds r3, r3, #4

copy_data_check:
    adds r4, r0, r3
    cmp r4, r1
    bcc copy_data_loop

    /* Zero BSS section */
    ldr r0, =_sbss
    ldr r1, =_ebss
    movs r2, #0
    b zero_bss_check

zero_bss_loop:
    str r2, [r0]
    adds r0, r0, #4

zero_bss_check:
    cmp r0, r1
    bcc zero_bss_loop

    /* Call system init */
    bl SystemInit
    
    /* Call main */
    bl main
    
    /* Infinite loop if main returns */
hang:
    b hang

.size Reset_Handler, .-Reset_Handler

/* Default Handler */
.section .text.Default_Handler,"ax",%progbits
Default_Handler:
    b Default_Handler
.size Default_Handler, .-Default_Handler

/* Exception Handlers */
.weak NMI_Handler
.thumb_set NMI_Handler,Default_Handler

.weak HardFault_Handler
.thumb_set HardFault_Handler,Default_Handler

.weak MemManage_Handler
.thumb_set MemManage_Handler,Default_Handler

.weak BusFault_Handler
.thumb_set BusFault_Handler,Default_Handler

.weak UsageFault_Handler
.thumb_set UsageFault_Handler,Default_Handler

.weak SVC_Handler
.thumb_set SVC_Handler,Default_Handler

.weak DebugMon_Handler
.thumb_set DebugMon_Handler,Default_Handler

.weak PendSV_Handler
.thumb_set PendSV_Handler,Default_Handler

.weak SysTick_Handler
.thumb_set SysTick_Handler,Default_Handler
