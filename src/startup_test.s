/* Absolute minimal startup for bootloader testing */

.syntax unified
.cpu cortex-m4
.thumb

/* Vector Table - MINIMAL */
.section .isr_vector,"a",%progbits
vector_table:
    .word 0x20030000        /* Stack top */
    .word Reset_Handler     /* Reset */
    .rept 105
    .word hang
    .endr

/* Firmware Descriptor */
.section .firmware_descriptor,"a",%progbits
firmware_descriptor:
    .byte 'A', 'P', 'D', 'e', 's', 'c', '0', '0'
    .word 0x00000000
    .word 0x00000000
    .word 0x00000000
    .word 0x00000000
    .word 0x00000032
    .word 0x00000000

/* Reset Handler - ONLY BLINK LED */
.section .text
.global Reset_Handler
.thumb_func
Reset_Handler:
    /* Stack already set by hardware */
    
    /* Kick watchdog */
    ldr r0, =0x40003000
    movw r1, #0xAAAA
    str r1, [r0]
    
    /* Enable GPIOE clock */
    ldr r0, =0x40023830
    ldr r1, [r0]
    orr r1, #(1 << 4)
    str r1, [r0]
    
    /* PE12 as output */
    ldr r0, =0x40021000
    ldr r1, [r0]
    bic r1, #(3 << 24)
    orr r1, #(1 << 24)
    str r1, [r0]
    
blink_loop:
    /* Kick watchdog */
    ldr r0, =0x40003000
    movw r1, #0xAAAA
    str r1, [r0]
    
    /* Toggle LED */
    ldr r0, =0x40021014
    ldr r1, [r0]
    eor r1, #(1 << 12)
    str r1, [r0]
    
    /* Delay */
    ldr r2, =1000000
delay:
    subs r2, #1
    bne delay
    
    b blink_loop

hang:
    b hang
