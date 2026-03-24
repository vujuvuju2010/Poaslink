/* UART communication for telemetry */

.syntax unified
.cpu cortex-m4
.thumb

.include "include/stm32f427.inc"

.section .text.uart_init
.global uart_init
.type uart_init, %function
uart_init:
    push {r4, lr}

    /* Configure USART1: PA9(TX), PA10(RX) */
    ldr r0, =GPIOA_BASE
    
    /* Set PA9, PA10 to alternate function mode */
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0xF << 18)
    orr r1, r1, #(0xA << 18)
    str r1, [r0, #GPIO_MODER]
    
    /* Set alternate function AF7 (USART1) */
    ldr r1, [r0, #GPIO_AFRH]
    bic r1, r1, #(0xFF << 4)
    orr r1, r1, #(0x77 << 4)
    str r1, [r0, #GPIO_AFRH]

    /* Configure USART1: 115200 baud, 8N1 */
    ldr r0, =USART1_BASE
    
    /* BRR = 168MHz / 115200 = 1458 = 0x5B2 */
    ldr r1, =0x5B2
    str r1, [r0, #USART_BRR]
    
    /* Enable USART, TX, RX */
    ldr r1, =0x200C  /* UE | TE | RE */
    str r1, [r0, #USART_CR1]

    pop {r4, pc}
.size uart_init, .-uart_init

/* Send byte via UART */
.section .text.uart_send_byte
.global uart_send_byte
.type uart_send_byte, %function
uart_send_byte:
    ldr r1, =USART1_BASE
wait_txe:
    ldr r2, [r1, #USART_SR]
    tst r2, #(1 << 7)  /* TXE flag */
    beq wait_txe
    str r0, [r1, #USART_DR]
    bx lr
.size uart_send_byte, .-uart_send_byte
