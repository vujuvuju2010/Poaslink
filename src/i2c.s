/* I2C driver for barometer and other sensors */

.syntax unified
.cpu cortex-m4
.thumb

.include "include/stm32f427.inc"

.section .text.i2c_init
.global i2c_init
.type i2c_init, %function
i2c_init:
    push {r4-r5, lr}

    /* Enable I2C1 clock */
    ldr r0, =RCC_APB1ENR
    ldr r1, [r0]
    orr r1, r1, #(1 << 21)  /* I2C1EN */
    str r1, [r0]

    /* Configure I2C1 pins: PB6 (SCL), PB7 (SDA) */
    ldr r0, =GPIOB_BASE
    
    /* Set alternate function mode */
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0xF << 12)
    orr r1, r1, #(0xA << 12)
    str r1, [r0, #GPIO_MODER]
    
    /* Set AF4 (I2C1) */
    ldr r1, [r0, #GPIO_AFRL]
    bic r1, r1, #(0xFF << 24)
    orr r1, r1, #(0x44 << 24)
    str r1, [r0, #GPIO_AFRL]
    
    /* Set open-drain output type */
    ldr r1, [r0, #GPIO_OTYPER]
    orr r1, r1, #(0x3 << 6)
    str r1, [r0, #GPIO_OTYPER]
    
    /* Set pull-up */
    ldr r1, [r0, #GPIO_PUPDR]
    bic r1, r1, #(0xF << 12)
    orr r1, r1, #(0x5 << 12)
    str r1, [r0, #GPIO_PUPDR]

    /* Configure I2C1 */
    ldr r4, =I2C1_BASE
    
    /* Reset I2C */
    ldr r0, [r4, #I2C_CR1]
    orr r0, r0, #(1 << 15)  /* SWRST */
    str r0, [r4, #I2C_CR1]
    bic r0, r0, #(1 << 15)
    str r0, [r4, #I2C_CR1]
    
    /* Configure timing: 100kHz standard mode */
    /* APB1 = 42MHz, FREQ = 42 */
    mov r0, #42
    str r0, [r4, #I2C_CR2]
    
    /* CCR = 42MHz / (2 * 100kHz) = 210 */
    ldr r0, =210
    str r0, [r4, #I2C_CCR]
    
    /* TRISE = 42 + 1 = 43 */
    mov r0, #43
    str r0, [r4, #I2C_TRISE]
    
    /* Enable I2C */
    ldr r0, [r4, #I2C_CR1]
    orr r0, r0, #(1 << 0)  /* PE */
    str r0, [r4, #I2C_CR1]

    pop {r4-r5, pc}
.size i2c_init, .-i2c_init

/* I2C write register */
.section .text.i2c_write_reg
.global i2c_write_reg
.type i2c_write_reg, %function
i2c_write_reg:
    /* r0 = device address, r1 = register, r2 = value */
    push {r4-r7, lr}
    
    mov r4, r0
    mov r5, r1
    mov r6, r2
    ldr r7, =I2C1_BASE
    
    /* Generate START */
    ldr r0, [r7, #I2C_CR1]
    orr r0, r0, #(1 << 8)  /* START */
    str r0, [r7, #I2C_CR1]
    
    /* Wait for SB flag with timeout */
    ldr r0, =10000
wait_sb:
    ldr r1, [r7, #I2C_SR1]
    tst r1, #(1 << 0)
    bne sb_ready
    subs r0, r0, #1
    bne wait_sb
    /* Timeout - return error */
    mov r0, #0xFF
    b i2c_write_exit
sb_ready:
    
    /* Send device address (write) */
    lsl r4, r4, #1
    str r4, [r7, #I2C_DR]
    
    /* Wait for ADDR flag with timeout */
    ldr r0, =10000
wait_addr:
    ldr r1, [r7, #I2C_SR1]
    tst r1, #(1 << 1)
    bne addr_ready
    subs r0, r0, #1
    bne wait_addr
    mov r0, #0xFF
    b i2c_write_exit
addr_ready:
    
    /* Clear ADDR by reading SR2 */
    ldr r0, [r7, #I2C_SR2]
    
    /* Send register address */
    str r5, [r7, #I2C_DR]
    
    /* Wait for TXE with timeout */
    ldr r0, =10000
wait_txe1:
    ldr r1, [r7, #I2C_SR1]
    tst r1, #(1 << 7)
    bne txe1_ready
    subs r0, r0, #1
    bne wait_txe1
    mov r0, #0xFF
    b i2c_write_exit
txe1_ready:
    
    /* Send data */
    str r6, [r7, #I2C_DR]
    
    /* Wait for TXE with timeout */
    ldr r0, =10000
wait_txe2:
    ldr r1, [r7, #I2C_SR1]
    tst r1, #(1 << 7)
    bne txe2_ready
    subs r0, r0, #1
    bne wait_txe2
    mov r0, #0xFF
    b i2c_write_exit
txe2_ready:
    
    /* Generate STOP */
    ldr r0, [r7, #I2C_CR1]
    orr r0, r0, #(1 << 9)  /* STOP */
    str r0, [r7, #I2C_CR1]
    
    mov r0, #0  /* Success */
i2c_write_exit:
    pop {r4-r7, pc}
.size i2c_write_reg, .-i2c_write_reg

/* I2C read register */
.section .text.i2c_read_reg
.global i2c_read_reg
.type i2c_read_reg, %function
i2c_read_reg:
    /* r0 = device address, r1 = register */
    /* Returns: r0 = value */
    push {r4-r7, lr}
    
    mov r4, r0
    mov r5, r1
    ldr r7, =I2C1_BASE
    
    /* Generate START */
    ldr r0, [r7, #I2C_CR1]
    orr r0, r0, #(1 << 8)  /* START */
    str r0, [r7, #I2C_CR1]
    
    /* Wait for SB */
wait_sb_read:
    ldr r0, [r7, #I2C_SR1]
    tst r0, #(1 << 0)
    beq wait_sb_read
    
    /* Send device address (write) */
    lsl r4, r4, #1
    str r4, [r7, #I2C_DR]
    
    /* Wait for ADDR */
wait_addr_read:
    ldr r0, [r7, #I2C_SR1]
    tst r0, #(1 << 1)
    beq wait_addr_read
    
    /* Clear ADDR */
    ldr r0, [r7, #I2C_SR2]
    
    /* Send register address */
    str r5, [r7, #I2C_DR]
    
    /* Wait for TXE */
wait_txe_read:
    ldr r0, [r7, #I2C_SR1]
    tst r0, #(1 << 7)
    beq wait_txe_read
    
    /* Generate repeated START */
    ldr r0, [r7, #I2C_CR1]
    orr r0, r0, #(1 << 8)  /* START */
    str r0, [r7, #I2C_CR1]
    
    /* Wait for SB */
wait_sb_read2:
    ldr r0, [r7, #I2C_SR1]
    tst r0, #(1 << 0)
    beq wait_sb_read2
    
    /* Send device address (read) */
    lsr r4, r4, #1
    lsl r4, r4, #1
    orr r4, r4, #1
    str r4, [r7, #I2C_DR]
    
    /* Wait for ADDR */
wait_addr_read2:
    ldr r0, [r7, #I2C_SR1]
    tst r0, #(1 << 1)
    beq wait_addr_read2
    
    /* Disable ACK */
    ldr r0, [r7, #I2C_CR1]
    bic r0, r0, #(1 << 10)
    str r0, [r7, #I2C_CR1]
    
    /* Clear ADDR */
    ldr r0, [r7, #I2C_SR2]
    
    /* Generate STOP */
    ldr r0, [r7, #I2C_CR1]
    orr r0, r0, #(1 << 9)  /* STOP */
    str r0, [r7, #I2C_CR1]
    
    /* Wait for RXNE with timeout */
    ldr r0, =10000
wait_rxne:
    ldr r1, [r7, #I2C_SR1]
    tst r1, #(1 << 6)
    bne rxne_ready
    subs r0, r0, #1
    bne wait_rxne
    mov r0, #0xFF
    b i2c_read_exit
rxne_ready:
    
    /* Read data */
    ldr r0, [r7, #I2C_DR]
    
    /* Re-enable ACK */
    ldr r1, [r7, #I2C_CR1]
    orr r1, r1, #(1 << 10)
    str r1, [r7, #I2C_CR1]
    
    mov r0, #0  /* Success */
i2c_read_exit:
    pop {r4-r7, pc}
.size i2c_read_reg, .-i2c_read_reg

/* I2C read multiple bytes */
.section .text.i2c_read_bytes
.global i2c_read_bytes
.type i2c_read_bytes, %function
i2c_read_bytes:
    /* r0 = device address, r1 = register, r2 = buffer, r3 = count */
    push {r4-r8, lr}
    
    mov r4, r0  /* Device address */
    mov r5, r1  /* Register */
    mov r6, r2  /* Buffer */
    mov r7, r3  /* Count */
    ldr r8, =I2C1_BASE
    
    /* Generate START */
    ldr r0, [r8, #I2C_CR1]
    orr r0, r0, #(1 << 8)
    str r0, [r8, #I2C_CR1]
    
    /* Wait for SB */
wait_sb_multi:
    ldr r0, [r8, #I2C_SR1]
    tst r0, #(1 << 0)
    beq wait_sb_multi
    
    /* Send device address (write) */
    lsl r4, r4, #1
    str r4, [r8, #I2C_DR]
    
    /* Wait for ADDR */
wait_addr_multi:
    ldr r0, [r8, #I2C_SR1]
    tst r0, #(1 << 1)
    beq wait_addr_multi
    ldr r0, [r8, #I2C_SR2]
    
    /* Send register */
    str r5, [r8, #I2C_DR]
    
    /* Wait for TXE */
wait_txe_multi:
    ldr r0, [r8, #I2C_SR1]
    tst r0, #(1 << 7)
    beq wait_txe_multi
    
    /* Repeated START */
    ldr r0, [r8, #I2C_CR1]
    orr r0, r0, #(1 << 8)
    str r0, [r8, #I2C_CR1]
    
    /* Wait for SB */
wait_sb_multi2:
    ldr r0, [r8, #I2C_SR1]
    tst r0, #(1 << 0)
    beq wait_sb_multi2
    
    /* Send device address (read) */
    lsr r4, r4, #1
    lsl r4, r4, #1
    orr r4, r4, #1
    str r4, [r8, #I2C_DR]
    
    /* Wait for ADDR */
wait_addr_multi2:
    ldr r0, [r8, #I2C_SR1]
    tst r0, #(1 << 1)
    beq wait_addr_multi2
    
    /* Enable ACK */
    ldr r0, [r8, #I2C_CR1]
    orr r0, r0, #(1 << 10)
    str r0, [r8, #I2C_CR1]
    
    /* Clear ADDR */
    ldr r0, [r8, #I2C_SR2]
    
    /* Read bytes */
    mov r5, #0
read_byte_loop:
    /* Check if last byte */
    add r0, r5, #1
    cmp r0, r7
    bne not_last_byte
    
    /* Last byte: disable ACK and generate STOP */
    ldr r0, [r8, #I2C_CR1]
    bic r0, r0, #(1 << 10)
    orr r0, r0, #(1 << 9)
    str r0, [r8, #I2C_CR1]
    
not_last_byte:
    /* Wait for RXNE */
wait_rxne_multi:
    ldr r0, [r8, #I2C_SR1]
    tst r0, #(1 << 6)
    beq wait_rxne_multi
    
    /* Read data */
    ldr r0, [r8, #I2C_DR]
    strb r0, [r6, r5]
    
    add r5, r5, #1
    cmp r5, r7
    blt read_byte_loop
    
    pop {r4-r8, pc}
.size i2c_read_bytes, .-i2c_read_bytes
