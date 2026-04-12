/* POASLink Protocol Implementation */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/poaslink.inc"

/* Protocol state */
.section .bss
.align 4
rx_state:           .space 4    /* Parser state */
rx_buffer:          .space 512
rx_index:           .space 4
rx_msg_id:          .space 4
rx_payload_len:     .space 4
tx_buffer:          .space 512

.global vehicle_mode
.global armed
.global heartbeat_counter
vehicle_mode:       .space 4
armed:              .space 4
heartbeat_counter:  .space 4

.section .text.poaslink_init
.global poaslink_init
.type poaslink_init, %function
poaslink_init:
    push {r4, lr}
    
    /* Initialize state */
    ldr r0, =rx_state
    mov r1, #0
    str r1, [r0]
    
    ldr r0, =vehicle_mode
    ldr r1, =MODE_DISARMED
    str r1, [r0]
    
    ldr r0, =armed
    mov r1, #0
    str r1, [r0]
    
    ldr r0, =heartbeat_counter
    mov r1, #0
    str r1, [r0]
    
    pop {r4, pc}
.size poaslink_init, .-poaslink_init

/* Process received byte */
.section .text.poaslink_parse_byte
.global poaslink_parse_byte
.type poaslink_parse_byte, %function
poaslink_parse_byte:
    /* r0 = received byte */
    push {r4-r7, lr}
    
    mov r4, r0
    ldr r5, =rx_state
    ldr r6, [r5]
    
    /* State machine */
    cmp r6, #0
    beq state_wait_start1
    cmp r6, #1
    beq state_wait_start2
    cmp r6, #2
    beq state_get_length
    cmp r6, #3
    beq state_get_msgid
    cmp r6, #4
    beq state_get_payload
    b parse_exit
    
state_wait_start1:
    cmp r4, #POASLINK_START_BYTE1
    bne parse_exit
    mov r6, #1
    str r6, [r5]
    b parse_exit
    
state_wait_start2:
    cmp r4, #POASLINK_START_BYTE2
    bne reset_parser
    mov r6, #2
    str r6, [r5]
    b parse_exit
    
state_get_length:
    ldr r0, =rx_payload_len
    str r4, [r0]
    ldr r0, =rx_index
    mov r1, #0
    str r1, [r0]
    mov r6, #3
    str r6, [r5]
    b parse_exit
    
state_get_msgid:
    ldr r0, =rx_msg_id
    str r4, [r0]
    mov r6, #4
    str r6, [r5]
    b parse_exit
    
state_get_payload:
    /* Store payload byte */
    ldr r0, =rx_buffer
    ldr r1, =rx_index
    ldr r2, [r1]
    strb r4, [r0, r2]
    add r2, r2, #1
    str r2, [r1]
    
    /* Check if we need CRC bytes */
    ldr r0, =rx_payload_len
    ldr r0, [r0]
    add r0, r0, #2  /* payload + 2 CRC bytes */
    cmp r2, r0
    blt parse_exit
    
    /* Packet complete - verify CRC */
    ldr r0, =rx_buffer
    ldr r1, =rx_payload_len
    ldr r1, [r1]
    add r1, r1, #2  /* Include msg_id and length in CRC */
    bl crc16_calculate
    
    /* Compare with received CRC */
    ldr r1, =rx_buffer
    ldr r2, =rx_payload_len
    ldr r2, [r2]
    ldrb r3, [r1, r2]       /* CRC high byte */
    add r2, r2, #1
    ldrb r4, [r1, r2]       /* CRC low byte */
    lsl r3, r3, #8
    orr r3, r3, r4
    
    cmp r0, r3
    bne reset_parser  /* CRC mismatch - discard packet */
    
    /* CRC OK - process message */
    bl poaslink_process_message
    
reset_parser:
    mov r6, #0
    str r6, [r5]
    
parse_exit:
    pop {r4-r7, pc}
.size poaslink_parse_byte, .-poaslink_parse_byte

/* Process complete message */
.section .text.poaslink_process_message
.type poaslink_process_message, %function
poaslink_process_message:
    push {r4-r6, lr}
    
    ldr r4, =rx_msg_id
    ldr r4, [r4]
    ldr r5, =rx_buffer
    
    /* Dispatch based on message ID */
    cmp r4, #MSG_CMD_ARM
    beq cmd_arm
    cmp r4, #MSG_CMD_DISARM
    beq cmd_disarm
    cmp r4, #MSG_CMD_MANUAL_CONTROL
    beq cmd_manual_control
    cmp r4, #MSG_CMD_SET_MODE
    beq cmd_set_mode
    cmp r4, #MSG_CMD_SET_DEPTH
    beq cmd_set_depth
    cmp r4, #MSG_CMD_MOTOR_DIRECT
    beq cmd_motor_direct
    b process_exit
    
cmd_arm:
    ldr r0, =armed
    mov r1, #1
    str r1, [r0]
    
    /* Log arm event */
    ldr r0, =log_arm_msg
    bl log_string
    b process_exit
    
cmd_disarm:
    ldr r0, =armed
    mov r1, #0
    str r1, [r0]
    /* Set all motors to neutral */
    bl motors_neutral
    
    /* Log disarm event */
    ldr r0, =log_disarm_msg
    bl log_string
    b process_exit
    
cmd_manual_control:
    /* Payload: 6 floats (forward, lateral, vertical, roll, pitch, yaw) */
    ldr r0, =thrust_forward
    ldr r1, [r5]
    str r1, [r0]
    ldr r1, [r5, #4]
    str r1, [r0, #4]
    ldr r1, [r5, #8]
    str r1, [r0, #8]
    ldr r1, [r5, #12]
    str r1, [r0, #12]
    ldr r1, [r5, #16]
    str r1, [r0, #16]
    ldr r1, [r5, #20]
    str r1, [r0, #20]
    b process_exit
    
cmd_set_mode:
    ldrb r0, [r5]
    ldr r1, =vehicle_mode
    str r0, [r1]
    b process_exit
    
cmd_set_depth:
    /* Payload: float depth setpoint */
    ldr r0, =depth_setpoint
    ldr r1, [r5]
    str r1, [r0]
    b process_exit

cmd_motor_direct:
    /* Payload: 8 x uint16 PWM values (16 bytes) */
    /* Only allow in manual mode for safety */
    ldr r0, =vehicle_mode
    ldr r0, [r0]
    cmp r0, #MODE_MANUAL
    bne process_exit
    
    /* Set each motor directly */
    mov r6, #0
motor_direct_loop:
    /* Load uint16 PWM value */
    lsl r0, r6, #1
    ldrh r1, [r5, r0]
    
    /* Set motor */
    mov r0, r6
    bl set_thruster_pwm
    
    add r6, r6, #1
    cmp r6, #8
    blt motor_direct_loop
    b process_exit
    
process_exit:
    pop {r4-r6, pc}
.size poaslink_process_message, .-poaslink_process_message

/* Send heartbeat message */
.section .text.poaslink_send_heartbeat
.global poaslink_send_heartbeat
.type poaslink_send_heartbeat, %function
poaslink_send_heartbeat:
    push {r4-r6, lr}
    
    ldr r4, =tx_buffer
    
    /* Build packet */
    mov r0, #POASLINK_START_BYTE1
    strb r0, [r4]
    mov r0, #POASLINK_START_BYTE2
    strb r0, [r4, #1]
    mov r0, #8  /* Payload length */
    strb r0, [r4, #2]
    mov r0, #MSG_HEARTBEAT
    strb r0, [r4, #3]
    
    /* Payload: mode + armed + counter */
    ldr r0, =vehicle_mode
    ldr r0, [r0]
    strb r0, [r4, #4]
    
    ldr r0, =armed
    ldr r0, [r0]
    strb r0, [r4, #5]
    
    ldr r0, =heartbeat_counter
    ldr r1, [r0]
    add r1, r1, #1
    str r1, [r0]
    str r1, [r4, #6]
    
    /* Calculate CRC over LEN + MSG_ID + PAYLOAD */
    add r0, r4, #2  /* Start from LEN byte */
    mov r1, #8      /* LEN + MSG_ID + 8 bytes payload */
    bl crc16_calculate
    
    /* Store CRC (big-endian) */
    lsr r1, r0, #8
    strb r1, [r4, #10]  /* High byte */
    strb r0, [r4, #11]  /* Low byte */
    
    /* Send via USB */
    mov r0, r4
    mov r1, #12
    bl usb_send
    
    pop {r4-r6, pc}
.size poaslink_send_heartbeat, .-poaslink_send_heartbeat

/* Send attitude data */
.section .text.poaslink_send_attitude
.global poaslink_send_attitude
.type poaslink_send_attitude, %function
poaslink_send_attitude:
    push {r4-r6, lr}
    
    ldr r4, =tx_buffer
    
    /* Header */
    mov r0, #POASLINK_START_BYTE1
    strb r0, [r4]
    mov r0, #POASLINK_START_BYTE2
    strb r0, [r4, #1]
    mov r0, #12  /* 3 floats */
    strb r0, [r4, #2]
    mov r0, #MSG_ATTITUDE
    strb r0, [r4, #3]
    
    /* Payload: roll, pitch, yaw */
    bl get_attitude
    vstr.32 s0, [r4, #4]
    vstr.32 s1, [r4, #8]
    vstr.32 s2, [r4, #12]
    
    /* Calculate CRC */
    add r0, r4, #2
    mov r1, #14  /* LEN + MSG_ID + 12 bytes */
    bl crc16_calculate
    lsr r1, r0, #8
    strb r1, [r4, #16]
    strb r0, [r4, #17]
    
    /* Send */
    mov r0, r4
    mov r1, #18
    bl usb_send
    
    pop {r4-r6, pc}
.size poaslink_send_attitude, .-poaslink_send_attitude

/* Send depth data */
.section .text.poaslink_send_depth
.global poaslink_send_depth
.type poaslink_send_depth, %function
poaslink_send_depth:
    push {r4-r6, lr}
    
    ldr r4, =tx_buffer
    
    /* Header */
    mov r0, #POASLINK_START_BYTE1
    strb r0, [r4]
    mov r0, #POASLINK_START_BYTE2
    strb r0, [r4, #1]
    mov r0, #4  /* 1 float */
    strb r0, [r4, #2]
    mov r0, #MSG_DEPTH
    strb r0, [r4, #3]
    
    /* Payload: depth */
    bl get_depth
    vstr.32 s0, [r4, #4]
    
    /* Calculate CRC */
    add r0, r4, #2
    mov r1, #6  /* LEN + MSG_ID + 4 bytes */
    bl crc16_calculate
    lsr r1, r0, #8
    strb r1, [r4, #8]
    strb r0, [r4, #9]
    
    /* Send */
    mov r0, r4
    mov r1, #10
    bl usb_send
    
    pop {r4-r6, pc}
.size poaslink_send_depth, .-poaslink_send_depth

/* Set all motors to neutral */
.section .text.motors_neutral
.global motors_neutral
.type motors_neutral, %function
motors_neutral:
    push {r4-r5, lr}
    
    mov r4, #0
neutral_loop:
    mov r0, r4
    ldr r1, =1500
    bl set_thruster_pwm
    add r4, r4, #1
    cmp r4, #8
    blt neutral_loop
    
    pop {r4-r5, pc}
.size motors_neutral, .-motors_neutral

/* Process incoming POASLink data */
.section .text.poaslink_update
.global poaslink_update
.type poaslink_update, %function
poaslink_update:
    push {r4-r6, lr}
    
    /* Check for USB data */
    sub sp, sp, #64
    mov r0, sp
    mov r1, #64
    bl usb_receive
    
    mov r4, r0  /* Bytes received */
    cmp r4, #0
    beq no_usb_data
    
    /* Parse each byte */
    mov r5, #0
parse_loop:
    ldrb r0, [sp, r5]
    bl poaslink_parse_byte
    add r5, r5, #1
    cmp r5, r4
    blt parse_loop
    
no_usb_data:
    add sp, sp, #64
    pop {r4-r6, pc}
.size poaslink_update, .-poaslink_update


/* Log messages */
.section .rodata
log_arm_msg:        .asciz ">> ARMED\r\n"
log_disarm_msg:     .asciz ">> DISARMED\r\n"
log_mode_change:    .asciz ">> MODE CHANGED\r\n"
