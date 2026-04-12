/* im poasing my link ahhhhhh i just stm32ed lol STM32F427
 */

.syntax unified
.cpu cortex-m4
.fpu fpv4-sp-d16
.thumb

.include "include/stm32f427.inc"
.include "include/poaslink.inc"

/* Main loop timing */
.section .bss
.align 4
loop_counter:       .space 4
sensor_counter:     .space 4
control_counter:    .space 4
telemetry_counter:  .space 4
heartbeat_counter:  .space 4

.section .rodata
.align 4
startup_banner:     .asciz "\r\n=== POASLink Flight Controller v1.0 ===\r\n"
init_gpio_msg:      .asciz "Initializing GPIO...\r\n"
init_uart_msg:      .asciz "Initializing UART...\r\n"
init_usb_msg:       .asciz "Initializing USB...\r\n"
init_spi_msg:       .asciz "Initializing SPI...\r\n"
init_i2c_msg:       .asciz "Initializing I2C...\r\n"
init_pwm_msg:       .asciz "Initializing PWM...\r\n"
init_imu_msg:       .asciz "Initializing IMU (MPU6000)...\r\n"
init_baro_msg:      .asciz "Initializing Barometer (MS5611)...\r\n"
init_pid_msg:       .asciz "Initializing PID controllers...\r\n"
init_madgwick_msg:  .asciz "Initializing Madgwick filter...\r\n"
init_cal_msg:       .asciz "Starting sensor calibration...\r\n"
init_poaslink_msg:  .asciz "Initializing POASLink protocol...\r\n"
init_timer_msg:     .asciz "Starting 100Hz control timer...\r\n"
init_watchdog_msg:  .asciz "Starting watchdog...\r\n"
init_complete_msg:  .asciz "Initialization complete! Ready to fly.\r\n"
imu_fail_msg:       .asciz "ERROR: IMU initialization failed!\r\n"
main_loop_msg:      .asciz "Entering main loop...\r\n"

.section .text.main
.global main
.type main, %function
main:
    push {r4-r11, lr}
    
    /* Kick watchdog immediately - bootloader may have started it */
    bl watchdog_kick
    
    /* Initialize loop counters */
    ldr r0, =loop_counter
    mov r1, #0
    str r1, [r0]
    ldr r0, =sensor_counter
    str r1, [r0]
    ldr r0, =control_counter
    str r1, [r0]
    ldr r0, =telemetry_counter
    str r1, [r0]
    ldr r0, =heartbeat_counter
    str r1, [r0]
    
    /* ===== INITIALIZATION SEQUENCE ===== */
    
    /* 1. GPIO - LEDs and basic I/O */
    ldr r0, =init_gpio_msg
    bl log_string
    bl gpio_init
    
    /* Turn on red LED to show boot in progress */
    mov r0, #11  /* PB11 = Red LED */
    mov r1, #1
    bl gpio_set_led
    
    /* 2. UART - Debug logging */
    ldr r0, =init_uart_msg
    bl log_string
    bl uart_init
    
    /* Send startup banner */
    ldr r0, =startup_banner
    bl log_string
    
    /* 3. USB - Computer communication */
    ldr r0, =init_usb_msg
    bl log_string
    bl usb_init
    
    /* Small delay for USB to stabilize */
    ldr r0, =50
    bl delay_ms
    
    /* 4. SPI - IMU communication */
    ldr r0, =init_spi_msg
    bl log_string
    bl spi_init
    
    /* 5. I2C - Barometer communication */
    ldr r0, =init_i2c_msg
    bl log_string
    bl i2c_init
    
    /* 6. PWM - Motor control */
    ldr r0, =init_pwm_msg
    bl log_string
    bl pwm_init
    
    /* 7. IMU (MPU6000) */
    ldr r0, =init_imu_msg
    bl log_string
    bl mpu6000_init
    cmp r0, #0
    beq imu_init_failed
    
    /* 8. Barometer (MS5611) */
    ldr r0, =init_baro_msg
    bl log_string
    bl ms5611_init
    
    /* 9. PID Controllers */
    ldr r0, =init_pid_msg
    bl log_string
    bl pid_init
    
    /* 10. Madgwick Filter */
    ldr r0, =init_madgwick_msg
    bl log_string
    bl madgwick_init
    
    /* 11. Sensor Calibration */
    ldr r0, =init_cal_msg
    bl log_string
    bl calibrate_gyro
    bl calibrate_accel
    
    /* 12. POASLink Protocol */
    ldr r0, =init_poaslink_msg
    bl log_string
    bl poaslink_init
    
    /* 13. Control Loop Timer (100Hz) */
    ldr r0, =init_timer_msg
    bl log_string
    bl timer_init
    
    /* 14. Watchdog (must be last!) */
    ldr r0, =init_watchdog_msg
    bl log_string
    bl watchdog_init
    
    /* Initialization complete! */
    ldr r0, =init_complete_msg
    bl log_string
    
    /* Turn off red LED, turn on green LED */
    mov r0, #11
    mov r1, #0
    bl gpio_set_led
    mov r0, #1  /* PB1 = Green LED */
    mov r1, #1
    bl gpio_set_led
    
    /* Enter main loop */
    ldr r0, =main_loop_msg
    bl log_string
    b main_loop
    
imu_init_failed:
    ldr r0, =imu_fail_msg
    bl log_string
    
    /* Blink red LED rapidly to indicate error */
error_blink:
    bl watchdog_kick
    
    bl gpio_toggle_led
    ldr r0, =100
    bl delay_ms
    b error_blink

/* ===== MAIN CONTROL LOOP ===== */
/* Runs at 100Hz (10ms cycle time) */
main_loop:
    /* Kick watchdog FIRST - critical! */
    bl watchdog_kick
    
    /* Increment loop counter */
    ldr r4, =loop_counter
    ldr r0, [r4]
    add r0, r0, #1
    str r0, [r4]
    
    /* ===== 1. COMMUNICATION (every loop) ===== */
    /* Process incoming POASLink commands from USB */
    bl poaslink_update
    
    /* ===== 2. SENSOR READING (every loop = 100Hz) ===== */
    ldr r4, =sensor_counter
    ldr r0, [r4]
    add r0, r0, #1
    str r0, [r4]
    
    /* Read all sensors */
    bl read_sensors  /* Reads IMU + Barometer, updates attitude & velocity */
    
    /* ===== 3. CONTROL LOOP (every loop = 100Hz) ===== */
    ldr r4, =control_counter
    ldr r0, [r4]
    add r0, r0, #1
    str r0, [r4]
    
    /* Run control algorithms */
    bl control_loop  /* Computes thrust commands based on mode */
    
    /* Apply safety checks */
    bl safety_check
    
    /* Update motor outputs */
    bl update_thrusters  /* Converts thrust commands to PWM */
    
    /* ===== 4. TELEMETRY (10Hz = every 10 loops) ===== */
    ldr r4, =loop_counter
    ldr r0, [r4]
    
    /* Proper modulo 10 check */
    mov r1, #10
    udiv r2, r0, r1
    mul r2, r2, r1
    sub r2, r0, r2  /* r2 = loop_counter % 10 */
    cmp r2, #0
    bne skip_telemetry
    
    ldr r4, =telemetry_counter
    ldr r0, [r4]
    add r0, r0, #1
    str r0, [r4]
    
    /* Send telemetry data */
    bl poaslink_send_attitude
    bl poaslink_send_depth
    
skip_telemetry:
    
    /* ===== 5. HEARTBEAT (1Hz = every 100 loops) ===== */
    ldr r4, =loop_counter
    ldr r0, [r4]
    
    /* Proper modulo 100 check */
    mov r1, #100
    udiv r2, r0, r1
    mul r2, r2, r1
    sub r2, r0, r2  /* r2 = loop_counter % 100 */
    cmp r2, #0
    bne skip_heartbeat
    
    ldr r4, =heartbeat_counter
    ldr r0, [r4]
    add r0, r0, #1
    str r0, [r4]
    
    /* Send heartbeat */
    bl poaslink_send_heartbeat
    
    /* Toggle green LED to show alive */
    mov r0, #1
    mov r1, #1
    bl gpio_set_led
    
skip_heartbeat:
    
    /* ===== 6. DEBUG LOGGING (5Hz = every 20 loops) ===== */
    ldr r4, =loop_counter
    ldr r0, [r4]
    
    /* Proper modulo 20 check */
    mov r1, #20
    udiv r2, r0, r1
    mul r2, r2, r1
    sub r2, r0, r2  /* r2 = loop_counter % 20 */
    cmp r2, #0
    bne skip_debug
    
    /* Log sensor data to UART */
    bl log_sensors
    
    /* Log motor status */
    bl log_motors
    
    /* Log vehicle status */
    bl log_status
    
skip_debug:
    
    /* ===== 7. TIMING - Wait for next cycle ===== */
    /* Wait for timer interrupt (100Hz precise) */
    bl wait_control_tick
    
    /* Loop forever */
    b main_loop

.size main, .-main

/* ===== UTILITY FUNCTIONS ===== */

/* Emergency stop - disarm and zero all motors */
.section .text.emergency_stop
.global emergency_stop
.type emergency_stop, %function
emergency_stop:
    push {r4, lr}
    
    /* Disarm */
    ldr r0, =armed
    mov r1, #0
    str r1, [r0]
    
    /* Set all motors to neutral */
    bl pwm_motors_neutral
    
    /* Turn on red LED */
    mov r0, #11
    mov r1, #1
    bl gpio_set_led
    
    /* Turn off green LED */
    mov r0, #1
    mov r1, #0
    bl gpio_set_led
    
    /* Log emergency stop */
    ldr r0, =emergency_msg
    bl log_string
    
    pop {r4, pc}
.size emergency_stop, .-emergency_stop

.section .rodata
emergency_msg:      .asciz "ma boi gon drop dead\r\n"

/* ===== INTERRUPT HANDLERS ===== */

/* you fucked up didnt yee*/
.section .text.HardFault_Handler
.global HardFault_Handler
.type HardFault_Handler, %function
HardFault_Handler:
    /* Emergency stop */
    bl emergency_stop
    
hardfault_loop:
    /* Kick watchdog */
    bl watchdog_kick
    
    /* Blink red LED */
    bl gpio_toggle_led
    ldr r0, =200
    bl delay_ms
    b hardfault_loop
.size HardFault_Handler, .-HardFault_Handler



/*EFN*/
.section .text.SysTick_Handler
.global SysTick_Handler
.type SysTick_Handler, %function
SysTick_Handler:
    /* Kick watchdog in interrupt */
    push {r4, lr}
    bl watchdog_kick
    pop {r4, pc}
.size SysTick_Handler, .-SysTick_Handler

