/* MS5611 Barometer/Depth Sensor Driver (I2C) */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/stm32f427.inc"

/* MS5611 I2C Address - will try both */
.equ MS5611_ADDR_CSB_LOW,   0x76
.equ MS5611_ADDR_CSB_HIGH,  0x77

/* Detected address storage */
.section .bss
.align 4
ms5611_addr:    .space 4

/* MS5611 Commands */
.equ MS5611_RESET,      0x1E
.equ MS5611_CONV_D1,    0x48  /* Convert pressure (OSR=4096) */
.equ MS5611_CONV_D2,    0x58  /* Convert temperature (OSR=4096) */
.equ MS5611_ADC_READ,   0x00
.equ MS5611_PROM_READ,  0xA0

/* Calibration data storage */
.section .bss
.align 4
ms5611_c1:      .space 4  /* Pressure sensitivity */
ms5611_c2:      .space 4  /* Pressure offset */
ms5611_c3:      .space 4  /* Temp coeff of pressure sensitivity */
ms5611_c4:      .space 4  /* Temp coeff of pressure offset */
ms5611_c5:      .space 4  /* Reference temperature */
ms5611_c6:      .space 4  /* Temp coeff of temperature */

.section .data
.align 4
current_pressure:   .word 0
current_temperature: .word 0
current_depth:      .float 0.0

.section .text.ms5611_init
.global ms5611_init
.type ms5611_init, %function
ms5611_init:
    push {r4-r6, lr}

    /* Try address 0x77 first (CSB high) */
    ldr r0, =MS5611_ADDR_CSB_HIGH
    ldr r1, =MS5611_RESET
    mov r2, #0
    bl i2c_write_reg
    
    cmp r0, #0
    beq ms5611_found_77
    
    /* Try address 0x76 (CSB low) */
    ldr r0, =MS5611_ADDR_CSB_LOW
    ldr r1, =MS5611_RESET
    mov r2, #0
    bl i2c_write_reg
    
    cmp r0, #0
    beq ms5611_found_76
    
    /* Neither address worked */
    ldr r0, =ms5611_fail_msg
    bl log_string
    b ms5611_init_exit
    
ms5611_found_77:
    ldr r0, =ms5611_addr
    ldr r1, =MS5611_ADDR_CSB_HIGH
    str r1, [r0]
    b ms5611_reset_done
    
ms5611_found_76:
    ldr r0, =ms5611_addr
    ldr r1, =MS5611_ADDR_CSB_LOW
    str r1, [r0]
    
ms5611_reset_done:
    /* Wait 10ms for reset */
    ldr r0, =10
    bl delay_ms
    
    /* Read calibration coefficients from PROM */
    ldr r4, =ms5611_c1
    mov r5, #1
    
read_prom_loop:
    ldr r0, =ms5611_addr
    ldr r0, [r0]
    ldr r1, =MS5611_PROM_READ
    add r1, r1, r5, lsl #1
    bl i2c_read_reg
    str r0, [r4], #4
    add r5, r5, #1
    cmp r5, #7
    blt read_prom_loop

ms5611_init_exit:
    pop {r4-r6, pc}
.size ms5611_init, .-ms5611_init

.section .text.ms5611_read
.global ms5611_read
.type ms5611_read, %function
ms5611_read:
    push {r4-r8, lr}

    /* Use detected address */
    ldr r0, =ms5611_addr
    ldr r7, [r0]

    /* Start pressure conversion */
    mov r0, r7
    ldr r1, =MS5611_CONV_D1
    mov r2, #0
    bl i2c_write_reg
    
    /* Wait 10ms for conversion */
    ldr r0, =10
    bl delay_ms
    
    /* Read pressure ADC (24-bit, 3 bytes) */
    mov r0, r7
    ldr r1, =MS5611_ADC_READ
    sub sp, sp, #4
    mov r2, sp
    mov r3, #3
    bl i2c_read_bytes
    
    /* Combine 3 bytes into 32-bit value */
    ldrb r4, [sp]
    ldrb r0, [sp, #1]
    lsl r4, r4, #8
    orr r4, r4, r0
    ldrb r0, [sp, #2]
    lsl r4, r4, #8
    orr r4, r4, r0
    add sp, sp, #4
    
    /* Start temperature conversion */
    mov r0, r7
    ldr r1, =MS5611_CONV_D2
    mov r2, #0
    bl i2c_write_reg
    
    /* Wait 10ms */
    ldr r0, =10
    bl delay_ms
    
    /* Read temperature ADC (24-bit, 3 bytes) */
    mov r0, r7
    ldr r1, =MS5611_ADC_READ
    sub sp, sp, #4
    mov r2, sp
    mov r3, #3
    bl i2c_read_bytes
    
    /* Combine 3 bytes */
    ldrb r5, [sp]
    ldrb r0, [sp, #1]
    lsl r5, r5, #8
    orr r5, r5, r0
    ldrb r0, [sp, #2]
    lsl r5, r5, #8
    orr r5, r5, r0
    add sp, sp, #4
    
    /* Calculate compensated temperature */
    /* dT = D2 - C5 * 2^8 */
    ldr r0, =ms5611_c5
    ldr r0, [r0]
    lsl r0, r0, #8
    sub r6, r5, r0  /* dT */
    
    /* TEMP = 2000 + dT * C6 / 2^23 */
    ldr r0, =ms5611_c6
    ldr r0, [r0]
    smull r0, r1, r6, r0
    asr r0, r0, #23
    add r7, r0, #2000  /* Temperature in 0.01°C */
    
    /* Calculate compensated pressure */
    /* OFF = C2 * 2^16 + (C4 * dT) / 2^7 */
    ldr r0, =ms5611_c2
    ldr r0, [r0]
    lsl r0, r0, #16
    ldr r1, =ms5611_c4
    ldr r1, [r1]
    smull r1, r2, r6, r1
    asr r1, r1, #7
    add r0, r0, r1  /* OFF */
    mov r8, r0
    
    /* SENS = C1 * 2^15 + (C3 * dT) / 2^8 */
    ldr r0, =ms5611_c1
    ldr r0, [r0]
    lsl r0, r0, #15
    ldr r1, =ms5611_c3
    ldr r1, [r1]
    smull r1, r2, r6, r1
    asr r1, r1, #8
    add r0, r0, r1  /* SENS */
    
    /* P = (D1 * SENS / 2^21 - OFF) / 2^15 */
    smull r1, r2, r4, r0
    asr r1, r1, #21
    sub r1, r1, r8
    asr r1, r1, #15  /* Pressure in Pa */
    
    /* Store values */
    ldr r0, =current_pressure
    str r1, [r0]
    ldr r0, =current_temperature
    str r7, [r0]
    
    /* Convert pressure to depth */
    /* depth (m) = (P - 101325) / (ρ * g) where ρ=1000 kg/m³, g=9.81 */
    vmov s0, r1
    vcvt.f32.s32 s0, s0
    ldr r0, =0x47C5C100  /* 101325.0 */
    vmov s1, r0
    vsub.f32 s0, s0, s1
    ldr r0, =0x461C4000  /* 10000.0 (ρ*g) */
    vmov s1, r0
    vdiv.f32 s0, s0, s1
    
    ldr r0, =current_depth
    vstr.32 s0, [r0]

    pop {r4-r8, pc}
.size ms5611_read, .-ms5611_read

/* Get current depth in meters */
.section .text.get_depth
.global get_depth
.type get_depth, %function
get_depth:
    /* Returns: s0 = depth in meters */
    ldr r0, =current_depth
    vldr.32 s0, [r0]
    bx lr
.size get_depth, .-get_depth

.section .rodata
ms5611_fail_msg:    .asciz "ERROR: MS5611 not found at 0x76 or 0x77!\r\n"

