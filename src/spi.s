/* SPI driver for IMU (MPU6000/9250) */

.syntax unified
.cpu cortex-m4
.thumb

.include "include/stm32f427.inc"

.section .text.spi_init
.global spi_init
.type spi_init, %function
spi_init:
    push {r4-r5, lr}

    /* Enable SPI1 clock */
    ldr r0, =RCC_APB2ENR
    ldr r1, [r0]
    orr r1, r1, #(1 << 12)  /* SPI1EN */
    str r1, [r0]

    /* Configure SPI1 pins: PA5 (SCK), PA6 (MISO), PA7 (MOSI), PA4 (CS) */
    ldr r0, =GPIOA_BASE
    
    /* Set alternate function mode for SCK, MISO, MOSI */
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0x3F << 10)
    orr r1, r1, #(0x2A << 10)  /* AF for PA5,6,7 */
    str r1, [r0, #GPIO_MODER]
    
    /* Set PA4 as output (CS) */
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0x3 << 8)
    orr r1, r1, #(0x1 << 8)
    str r1, [r0, #GPIO_MODER]
    
    /* Set CS high (inactive) */
    ldr r1, [r0, #GPIO_BSRR]
    orr r1, r1, #(1 << 4)
    str r1, [r0, #GPIO_BSRR]
    
    /* Set AF5 (SPI1) for PA5,6,7 */
    ldr r1, [r0, #GPIO_AFRL]
    ldr r2, =0xFFF00000
    bic r1, r1, r2
    ldr r2, =0x55500000
    orr r1, r1, r2
    str r1, [r0, #GPIO_AFRL]
    
    /* Set high speed */
    ldr r1, [r0, #GPIO_OSPEEDR]
    orr r1, r1, #(0x3F << 10)
    str r1, [r0, #GPIO_OSPEEDR]

    /* Configure SPI1 */
    ldr r4, =SPI1_BASE
    
    /* SPI configuration: Master, 8-bit, CPOL=0, CPHA=0, MSB first */
    /* Baud rate = APB2/16 = 168MHz/16 = 10.5MHz */
    ldr r0, =0x0304  /* MSTR | BR[2:0]=011 (div 16) | SSM | SSI */
    str r0, [r4, #SPI_CR1]
    
    /* Enable SPI */
    ldr r0, [r4, #SPI_CR1]
    orr r0, r0, #(1 << 6)  /* SPE */
    str r0, [r4, #SPI_CR1]

    pop {r4-r5, pc}
.size spi_init, .-spi_init

/* SPI transfer byte */
.section .text.spi_transfer
.global spi_transfer
.type spi_transfer, %function
spi_transfer:
    /* r0 = data to send */
    /* Returns: r0 = received data */
    push {r4, lr}
    
    ldr r4, =SPI1_BASE
    
    /* Wait for TXE */
wait_txe_spi:
    ldr r1, [r4, #SPI_SR]
    tst r1, #(1 << 1)
    beq wait_txe_spi
    
    /* Send data */
    str r0, [r4, #SPI_DR]
    
    /* Wait for RXNE */
wait_rxne_spi:
    ldr r1, [r4, #SPI_SR]
    tst r1, #(1 << 0)
    beq wait_rxne_spi
    
    /* Read received data */
    ldr r0, [r4, #SPI_DR]
    
    pop {r4, pc}
.size spi_transfer, .-spi_transfer

/* SPI CS control */
.section .text.spi_cs_low
.global spi_cs_low
.type spi_cs_low, %function
spi_cs_low:
    ldr r0, =GPIOA_BASE
    ldr r1, =(1 << 20)  /* Reset PA4 */
    str r1, [r0, #GPIO_BSRR]
    bx lr
.size spi_cs_low, .-spi_cs_low

.section .text.spi_cs_high
.global spi_cs_high
.type spi_cs_high, %function
spi_cs_high:
    ldr r0, =GPIOA_BASE
    ldr r1, =(1 << 4)  /* Set PA4 */
    str r1, [r0, #GPIO_BSRR]
    bx lr
.size spi_cs_high, .-spi_cs_high
