/* Main firmware loop */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/stm32f427.inc"

.section .text.main
.global main
.type main, %function
main:
    push {r4-r7, lr}

    /* Initialize peripherals */
    bl gpio_init
    bl uart_init
    bl usb_init
    bl i2c_init
    bl spi_init
    bl pwm_init
    
    /* Initialize sensors */
    bl ms5611_init
    bl mpu6000_init
    
    /* Initialize protocol */
    bl poaslink_init
    
    /* Initialize PID controllers */
    bl pid_init
    
    /* Initialize debug logging */
    bl log_init

    /* Main control loop */
main_loop:
    /* Safety checks */
    bl safety_check
    
    /* Process incoming commands */
    bl poaslink_update
    
    /* Read sensors */
    bl read_sensors
    
    /* Process control logic */
    bl control_loop
    
    /* Update actuators */
    bl update_thrusters
    
    /* Send telemetry */
    bl poaslink_send_heartbeat
    bl poaslink_send_attitude
    bl poaslink_send_depth
    
    /* Debug logging every 100 loops (~1 second) */
    ldr r0, =heartbeat_counter
    ldr r0, [r0]
    and r0, r0, #0x3F  /* Every 64 loops */
    cmp r0, #0
    bne skip_log
    
    bl log_status
    bl log_sensors
    bl log_motors
    
skip_log:
    /* Small delay */
    ldr r0, =10000
    bl delay
    
    b main_loop

.size main, .-main

/* Simple delay function */
.section .text.delay
.type delay, %function
delay:
    subs r0, r0, #1
    bne delay
    bx lr
.size delay, .-delay
