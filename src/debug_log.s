/* Debug logging via UART */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.section .bss
.align 4
log_buffer:     .space 256

.section .text.log_init
.global log_init
.type log_init, %function
log_init:
    /* UART already initialized, just send banner */
    push {r4, lr}
    
    ldr r0, =log_banner
    bl log_string
    
    pop {r4, pc}
.size log_init, .-log_init

/* Send string to UART */
.section .text.log_string
.global log_string
.type log_string, %function
log_string:
    /* r0 = null-terminated string pointer */
    push {r4-r5, lr}
    
    mov r4, r0
    
log_str_loop:
    ldrb r0, [r4], #1
    cmp r0, #0
    beq log_str_done
    bl uart_send_byte
    b log_str_loop
    
log_str_done:
    pop {r4-r5, pc}
.size log_string, .-log_string

/* Log formatted sensor data */
.section .text.log_sensors
.global log_sensors
.type log_sensors, %function
log_sensors:
    push {r4-r6, lr}
    
    /* Get depth */
    bl get_depth
    vmov r4, s0
    
    /* Get attitude */
    bl get_attitude
    vmov r5, s0  /* roll */
    vmov r6, s1  /* pitch */
    
    /* Format: "D:%.2f R:%.2f P:%.2f\n" */
    ldr r0, =log_sensor_fmt
    bl log_string
    
    /* Send depth value */
    vmov s0, r4
    bl log_float
    
    ldr r0, =log_space
    bl log_string
    
    /* Send roll */
    vmov s0, r5
    bl log_float
    
    ldr r0, =log_space
    bl log_string
    
    /* Send pitch */
    vmov s0, r6
    bl log_float
    
    ldr r0, =log_newline
    bl log_string
    
    pop {r4-r6, pc}
.size log_sensors, .-log_sensors

/* Log motor status */
.section .text.log_motors
.global log_motors
.type log_motors, %function
log_motors:
    push {r4-r5, lr}
    
    ldr r0, =log_motor_fmt
    bl log_string
    
    ldr r4, =motor_pwm
    mov r5, #0
    
log_motor_loop:
    ldr r0, [r4, r5, lsl #2]
    bl log_uint16
    
    ldr r0, =log_space
    bl log_string
    
    add r5, r5, #1
    cmp r5, #8
    blt log_motor_loop
    
    ldr r0, =log_newline
    bl log_string
    
    pop {r4-r5, pc}
.size log_motors, .-log_motors

/* Log vehicle status */
.section .text.log_status
.global log_status
.type log_status, %function
log_status:
    push {r4-r5, lr}
    
    ldr r0, =log_status_fmt
    bl log_string
    
    /* Mode */
    ldr r0, =vehicle_mode
    ldr r0, [r0]
    add r0, r0, #'0'
    bl uart_send_byte
    
    ldr r0, =log_space
    bl log_string
    
    /* Armed */
    ldr r0, =armed
    ldr r0, [r0]
    cmp r0, #0
    beq log_disarmed
    
    ldr r0, =log_armed_str
    bl log_string
    b log_status_done
    
log_disarmed:
    ldr r0, =log_disarmed_str
    bl log_string
    
log_status_done:
    ldr r0, =log_newline
    bl log_string
    
    pop {r4-r5, pc}
.size log_status, .-log_status

/* Log float value (simplified) */
.section .text.log_float
.type log_float, %function
log_float:
    /* s0 = float value */
    push {r4-r6, lr}
    
    /* Convert to integer part */
    vcvt.s32.f32 s1, s0
    vmov r4, s1
    
    /* Check if negative */
    cmp r4, #0
    bge log_float_positive
    
    mov r0, #'-'
    bl uart_send_byte
    neg r4, r4
    
log_float_positive:
    /* Send integer part */
    mov r0, r4
    bl log_uint16
    
    /* Send decimal point */
    mov r0, #'.'
    bl uart_send_byte
    
    /* Get fractional part (2 digits) */
    vcvt.s32.f32 s1, s0
    vcvt.f32.s32 s1, s1
    vsub.f32 s2, s0, s1
    vabs.f32 s2, s2
    ldr r0, =0x42C80000  /* 100.0 */
    vmov s3, r0
    vmul.f32 s2, s2, s3
    vcvt.u32.f32 s2, s2
    vmov r0, s2
    bl log_uint16
    
    pop {r4-r6, pc}
.size log_float, .-log_float

/* Log uint16 value */
.section .text.log_uint16
.type log_uint16, %function
log_uint16:
    /* r0 = value */
    push {r4-r6, lr}
    
    mov r4, r0
    ldr r5, =log_buffer
    mov r6, #0
    
    /* Convert to ASCII digits */
convert_loop:
    mov r1, #10
    udiv r2, r4, r1
    mul r3, r2, r1
    sub r3, r4, r3
    add r3, r3, #'0'
    strb r3, [r5, r6]
    add r6, r6, #1
    mov r4, r2
    cmp r4, #0
    bne convert_loop
    
    /* Send digits in reverse */
send_digits:
    sub r6, r6, #1
    ldrb r0, [r5, r6]
    bl uart_send_byte
    cmp r6, #0
    bgt send_digits
    
    pop {r4-r6, pc}
.size log_uint16, .-log_uint16

/* String constants */
.section .rodata
log_banner:         .asciz "\r\n=== POASLink Firmware v1.0 ===\r\n"
log_sensor_fmt:     .asciz "SENS: D:"
log_motor_fmt:      .asciz "MOTORS: "
log_status_fmt:     .asciz "STATUS: Mode:"
log_armed_str:      .asciz "ARMED"
log_disarmed_str:   .asciz "DISARMED"
log_space:          .asciz " "
log_newline:        .asciz "\r\n"
