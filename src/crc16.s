/* CRC-16-CCITT Implementation */

.syntax unified
.cpu cortex-m4
.thumb

.equ CRC16_POLY,    0x1021
.equ CRC16_INIT,    0xFFFF

/* Calculate CRC-16-CCITT */
.section .text.crc16_calculate
.global crc16_calculate
.type crc16_calculate, %function
crc16_calculate:
    /* r0 = data pointer, r1 = length */
    /* Returns: r0 = CRC16 */
    push {r4-r7, lr}
    
    mov r4, r0      /* Data pointer */
    mov r5, r1      /* Length */
    ldr r6, =CRC16_INIT
    
    cmp r5, #0
    beq crc_done
    
crc_byte_loop:
    /* Load byte and XOR with high byte of CRC */
    ldrb r0, [r4], #1
    eor r6, r6, r0, lsl #8
    
    /* Process 8 bits */
    mov r7, #8
    
crc_bit_loop:
    /* Check MSB */
    tst r6, #0x8000
    beq crc_no_xor
    
    /* Shift left and XOR with polynomial */
    lsl r6, r6, #1
    ldr r0, =CRC16_POLY
    eor r6, r6, r0
    b crc_bit_next
    
crc_no_xor:
    /* Just shift left */
    lsl r6, r6, #1
    
crc_bit_next:
    /* Keep in 16-bit range */
    ldr r0, =0xFFFF
    and r6, r6, r0
    
    subs r7, r7, #1
    bne crc_bit_loop
    
    subs r5, r5, #1
    bne crc_byte_loop
    
crc_done:
    mov r0, r6
    pop {r4-r7, pc}
.size crc16_calculate, .-crc16_calculate
