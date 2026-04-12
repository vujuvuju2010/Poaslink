# Implementation Plan: Firmware Stability and C Migration

## Overview

This implementation plan migrates the STM32F427 flight controller firmware from assembly to a mixed C/assembly architecture while addressing critical stability issues. The migration follows a 7-phase approach: infrastructure setup, core services, communication, application logic, control system, main loop integration, and validation.

Key objectives:
- Extend watchdog timeout to 15 seconds with strategic kick points
- Implement graceful error handling for all peripheral initialization failures
- Migrate non-performance-critical code to C for maintainability
- Preserve performance-critical sensor and driver code in assembly
- Maintain bootloader compatibility and functional equivalence

## Tasks

- [x] 1. Phase 1: Infrastructure Setup
  - [x] 1.1 Create C header files for assembly interfaces
    - Create `include/assembly_interfaces.h` declaring all assembly functions (USB, SPI, I2C, sensors, fusion, system)
    - Create `include/stm32f427.h` converting register definitions from `.inc` format to C
    - Define proper function signatures with parameter types and return types
    - Use appropriate calling convention attributes for ARM EABI
    - _Requirements: 19.1, 19.2, 19.3, 19.4, 19.5, 19.6, 19.7, 19.8, 19.9_
  
  - [x] 1.2 Create peripheral status tracking infrastructure
    - Create `include/peripheral_status.h` with status enum and structure definitions
    - Implement `src/peripheral_status.c` with global status instance and query functions
    - Define `peripheral_status_t` structure with status fields, error counters, and timestamps
    - Implement `is_peripheral_available()` and `peripheral_status_string()` functions
    - _Requirements: 4.4, 4.11_
  
  - [x] 1.3 Update build system for mixed C/assembly compilation
    - Modify Makefile to compile C files with `arm-none-eabi-gcc`
    - Configure C compiler flags: `-mcpu=cortex-m4 -mthumb -mfloat-abi=hard -mfpu=fpv4-sp-d16 -O2`
    - Set up separate compilation for C and assembly source files
    - Configure linker to combine C and assembly object files
    - Add size checking to verify firmware fits in flash (< 2031616 bytes)
    - Preserve firmware descriptor at offset 0x19C
    - _Requirements: 20.1, 20.2, 20.3, 20.4, 20.5, 20.6, 20.7, 20.8, 21.1, 21.2, 24.1, 24.2, 24.3, 24.4_
  
  - [x] 1.4 Verify build system produces working binary
    - Build firmware with empty C stubs calling existing assembly code
    - Verify binary size and memory layout
    - Verify firmware descriptor location at 0x0800419C
    - Verify vector table at 0x08004000
    - Test bootloader can load the binary
    - _Requirements: 21.3, 21.4, 21.5_

- [-] 2. Phase 2: Core Services Migration
  - [x] 2.1 Migrate watchdog management to C
    - Create `include/watchdog.h` with function declarations and register definitions
    - Implement `src/watchdog.c` with `watchdog_init()` configuring 15-second timeout
    - Implement `watchdog_kick()` function callable from C and assembly
    - Configure IWDG prescaler to 256 and reload value to 1875 for 15s timeout
    - Implement `watchdog_get_status()` for diagnostics
    - _Requirements: 1.1, 6.1, 6.2, 6.3, 6.4, 6.5_
  
  - [ ]* 2.2 Write unit tests for watchdog
    - Test watchdog initialization sets correct prescaler and reload values
    - Test watchdog_kick() resets the counter
    - Test timeout behavior (if testable in simulation)
    - _Requirements: 6.1, 6.2, 6.3_
  
  - [x] 2.3 Migrate GPIO management to C
    - Create `include/gpio.h` with LED control function declarations
    - Implement `src/gpio.c` with `gpio_init()` configuring LED pins (PB1, PB3, PB11)
    - Implement LED control functions: `gpio_set_led()`, `gpio_toggle_led()`, `gpio_get_led()`
    - Implement `gpio_set_led_pattern()` for status indication
    - Return status codes from `gpio_init()` for error handling
    - _Requirements: 7.1, 7.2, 7.3, 7.4_
  
  - [ ]* 2.4 Write unit tests for GPIO
    - Test GPIO initialization configures pins correctly
    - Test LED control functions set correct register values
    - Test LED state query functions
    - _Requirements: 7.1, 7.2, 7.3_
  
  - [x] 2.5 Migrate timer management to C
    - Create `include/timer.h` with timing function declarations
    - Implement `src/timer.c` with `timer_init()` configuring TIM7 for 1kHz tick
    - Implement delay functions: `delay_ms()` and `delay_us()`
    - Implement `get_uptime_ms()` for system uptime tracking
    - Implement `wait_control_tick()` and `is_control_tick_ready()` for 100Hz loop timing
    - Implement TIM7 interrupt handler updating system tick counter
    - _Requirements: 9.1, 9.2, 9.3, 9.4_
  
  - [ ]* 2.6 Write unit tests for timer
    - Test timer initialization configures TIM7 correctly
    - Test delay functions provide approximate delays
    - Test uptime counter increments correctly
    - Test control tick timing (100Hz)
    - _Requirements: 9.1, 9.2, 9.3_
  
  - [x] 2.7 Migrate debug logging to C
    - Create `include/debug_log.h` with logging function declarations
    - Implement `src/debug_log.c` with multi-level logging functions
    - Implement `log_message()` with level-based formatting
    - Implement convenience wrappers: `log_debug()`, `log_info()`, `log_warn()`, `log_error()`
    - Handle logging when UART or USB unavailable (check peripheral status)
    - Implement diagnostic logging: `log_peripheral_status()`, `log_sensors()`, `log_motors()`
    - _Requirements: 14.1, 14.2, 14.3, 14.4, 14.5_
  
  - [ ]* 2.8 Write property test for logging with unavailable channels
    - **Property 17: Logging handles unavailable channels**
    - **Validates: Requirements 14.4**
    - Test that logging functions don't block or crash when UART/USB unavailable
    - Test that messages are sent via any available channel
    - _Requirements: 14.4_

- [ ] 3. Phase 3: Communication Migration
  - [x] 3.1 Migrate UART communication to C
    - Create `include/uart.h` with UART function declarations
    - Implement `src/uart.c` with `uart_init()` configuring USART1 at 115200 baud
    - Configure PA9 (TX) and PA10 (RX) as alternate function pins
    - Implement `uart_send_byte()`, `uart_send()`, and `uart_send_string()`
    - Implement `uart_receive_byte()` and `uart_receive()` with timeout
    - Implement status check functions: `uart_tx_ready()` and `uart_rx_available()`
    - Return status codes from all functions for error handling
    - _Requirements: 8.1, 8.2, 8.3, 8.4, 8.5_
  
  - [ ]* 3.2 Write unit tests for UART
    - Test UART initialization configures baud rate correctly
    - Test send functions transmit data
    - Test receive functions with timeout
    - Test error handling for transmission failures
    - _Requirements: 8.1, 8.2, 8.3, 8.4_
  
  - [x] 3.3 Migrate PWM motor control to C
    - Create `include/pwm.h` with motor control function declarations
    - Implement `src/pwm.c` with `pwm_init()` configuring TIM1 and TIM2 for 50Hz PWM
    - Configure 8 motor channels with 1000-2000μs pulse width range
    - Implement `pwm_set_motor()` with value clamping to valid range
    - Implement `pwm_motors_neutral()` and `pwm_motors_min()` for safety
    - Implement `pwm_get_motor()` and `pwm_get_all_motors()` for status queries
    - Implement `pwm_enable_motors()` for arming control
    - _Requirements: 10.1, 10.2, 10.3, 10.4, 10.5_
  
  - [ ]* 3.4 Write property test for PWM value clamping
    - **Property 16: PWM value clamping**
    - **Validates: Requirements 10.5**
    - Test that values below 1000μs are clamped to 1000μs
    - Test that values above 2000μs are clamped to 2000μs
    - Test that valid values (1000-2000μs) are not modified
    - _Requirements: 10.5_
  
  - [ ]* 3.5 Write unit tests for PWM
    - Test PWM initialization configures timers correctly
    - Test motor control functions set correct CCR values
    - Test neutral and minimum functions
    - Test motor enable/disable functionality
    - _Requirements: 10.1, 10.2, 10.3, 10.4_

- [x] 4. Checkpoint - Core functionality verification
  - Ensure all Phase 2 and 3 tests pass
  - Verify watchdog, GPIO, timer, UART, and PWM modules work independently
  - Ask the user if questions arise

- [ ] 5. Phase 4: Application Logic Migration
  - [x] 5.1 Migrate CRC16 calculation to C
    - Create `include/crc16.h` with CRC function declarations
    - Implement `src/crc16.c` with CRC16-CCITT calculation
    - Use lookup table or bitwise algorithm for efficiency
    - Ensure callable from both C and assembly code
    - _Requirements: 17.1, 17.2, 17.4_
  
  - [ ]* 5.2 Write property test for CRC16 equivalence
    - **Property 9: CRC16 calculation equivalence**
    - **Validates: Requirements 17.3**
    - Generate random byte sequences
    - Compare C implementation output with assembly implementation
    - Verify identical CRC values for all inputs
    - _Requirements: 17.3_
  
  - [x] 5.3 Migrate sensor calibration to C
    - Create `include/calibration.h` with calibration function declarations
    - Implement `src/calibration.c` with gyro and accelerometer calibration
    - Implement `calibrate_gyro()` collecting samples and computing bias
    - Implement `calibrate_accel()` for accelerometer calibration
    - Return status codes indicating calibration success or failure
    - Integrate with peripheral status (skip if IMU unavailable)
    - _Requirements: 15.1, 15.2, 15.3, 15.4_
  
  - [ ]* 5.4 Write unit tests for calibration
    - Test calibration functions with simulated sensor data
    - Test calibration skips when IMU unavailable
    - Test error handling for calibration failures
    - _Requirements: 15.1, 15.2, 15.3_
  
  - [x] 5.5 Migrate POASLink protocol handling to C
    - Create `include/poaslink.h` with protocol function declarations
    - Implement `src/poaslink.c` with protocol parsing and command handling
    - Implement `poaslink_init()` initializing protocol state
    - Implement `poaslink_update()` processing incoming messages
    - Implement telemetry functions: `poaslink_send_attitude()`, `poaslink_send_depth()`, `poaslink_send_heartbeat()`
    - Maintain protocol compatibility with existing clients
    - Use CRC16 for message validation
    - _Requirements: 16.1, 16.2, 16.3, 16.4_
  
  - [ ]* 5.6 Write property test for POASLink protocol compatibility
    - **Property 10: POASLink protocol compatibility**
    - **Validates: Requirements 16.3, 16.4**
    - Generate valid POASLink messages
    - Compare C implementation responses with assembly implementation
    - Verify identical parsing and response behavior
    - _Requirements: 16.3, 16.4_
  
  - [ ]* 5.7 Write unit tests for POASLink
    - Test message parsing with valid and invalid messages
    - Test CRC validation
    - Test command handling
    - Test telemetry message generation
    - _Requirements: 16.1, 16.2, 16.3_

- [x] 6. Phase 5: Control System Migration
  - [x] 6.1 Migrate PID controllers to C
    - Create `include/pid.h` with PID controller declarations
    - Implement `src/pid.c` with PID calculation functions
    - Implement PID state structure with integral and derivative terms
    - Implement `pid_init()`, `pid_update()`, and `pid_reset()` functions
    - Implement `pid_set_gains()` for runtime tuning
    - Maintain identical PID behavior to assembly implementation
    - _Requirements: 12.1, 12.2, 12.3, 12.4_
  
  - [ ]* 6.2 Write unit tests for PID
    - Test PID initialization
    - Test PID update with known inputs and expected outputs
    - Test integral windup limiting
    - Test derivative filtering
    - Test gain updates
    - _Requirements: 12.1, 12.2, 12.3_
  
  - [x] 6.3 Migrate safety checks to C
    - Create `include/safety.h` with safety function declarations
    - Implement `src/safety.c` with safety check functions
    - Implement `safety_check()` validating sensor data and system state
    - Implement arming/disarming logic with safety interlocks
    - Integrate with peripheral status for degraded mode operation
    - Implement emergency stop functionality
    - _Requirements: 13.1, 13.2, 13.3, 13.4_
  
  - [ ]* 6.4 Write unit tests for safety
    - Test safety checks with valid and invalid sensor data
    - Test arming conditions
    - Test emergency stop triggers
    - Test degraded mode operation
    - _Requirements: 13.1, 13.2, 13.3_
  
  - [x] 6.5 Migrate control algorithms to C
    - Create `include/control.h` with control function declarations
    - Implement `src/control.c` with main control loop logic
    - Implement `control_init()` initializing control state
    - Implement `control_loop()` executing attitude and depth control
    - Implement `update_thrusters()` computing motor commands from control outputs
    - Call assembly sensor fusion functions for attitude data
    - Integrate with PID controllers and safety checks
    - _Requirements: 11.1, 11.2, 11.3, 11.4_
  
  - [ ]* 6.5 Write unit tests for control
    - Test control initialization
    - Test control loop with simulated sensor data
    - Test thruster mixing calculations
    - Test control behavior with IMU unavailable
    - _Requirements: 11.1, 11.2, 11.3_

- [x] 7. Checkpoint - Control system verification
  - Ensure all Phase 5 tests pass
  - Verify PID, safety, and control modules work correctly
  - Test integration between control components
  - Ask the user if questions arise

- [x] 8. Phase 6: Main Loop Integration
  - [x] 8.1 Implement main initialization sequence
    - Create `include/main.h` with main function declarations
    - Implement `src/main.c` with `system_initialize()` function
    - Initialize peripherals in correct order: GPIO, UART, Timer, USB, SPI, I2C, PWM, IMU, Barometer
    - Add watchdog kick after each peripheral initialization
    - Implement error handling for each peripheral (set status flags, log errors, continue)
    - Implement USB enumeration wait with 500ms timeout
    - Implement sensor calibration (skip if IMU unavailable)
    - Initialize watchdog last with 15-second timeout
    - Update LED status indicators (Red during boot, Green when ready)
    - _Requirements: 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 1.10, 1.11, 1.12, 2.1, 2.2, 2.3, 2.4, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 4.1, 4.2, 4.3, 4.5, 4.6, 4.7, 4.8, 4.9, 4.10, 5.1, 5.2, 5.3, 5.4, 5.5, 5.6_
  
  - [ ]* 8.2 Write property test for watchdog kicks during initialization
    - **Property 1: Watchdog kick after each peripheral initialization**
    - **Validates: Requirements 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 1.10, 1.11, 1.12**
    - Instrument initialization sequence to track watchdog kicks
    - Verify watchdog is kicked after each peripheral initialization completes
    - _Requirements: 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 1.10, 1.11, 1.12_
  
  - [ ]* 8.3 Write property test for IMU failure handling
    - **Property 2: IMU failure sets status flag**
    - **Validates: Requirements 2.1**
    - Simulate IMU initialization failure
    - Verify peripheral status is set to PERIPH_STATUS_FAILED
    - Verify error counter is incremented
    - _Requirements: 2.1_
  
  - [ ]* 8.4 Write property test for IMU failure continuation
    - **Property 3: IMU failure continues initialization**
    - **Validates: Requirements 2.4, 2.8**
    - Simulate IMU initialization failure
    - Verify initialization continues and completes successfully
    - Verify subsequent peripherals are initialized
    - _Requirements: 2.4, 2.8_
  
  - [ ]* 8.5 Write property test for IMU unavailable skips operations
    - **Property 4: IMU unavailable skips sensor operations**
    - **Validates: Requirements 2.5, 2.6, 2.7**
    - Set IMU status to PERIPH_STATUS_FAILED
    - Request sensor reading
    - Verify sensor fusion functions are not called
    - Verify error status is returned
    - _Requirements: 2.5, 2.6, 2.7_
  
  - [ ]* 8.6 Write property test for USB enumeration timeout
    - **Property 5: USB enumeration timeout continues boot**
    - **Validates: Requirements 3.4, 3.5, 3.6**
    - Simulate USB enumeration timeout (>500ms)
    - Verify USB status is set to PERIPH_STATUS_DEGRADED
    - Verify initialization continues and completes
    - _Requirements: 3.4, 3.5, 3.6_
  
  - [ ]* 8.7 Write property test for peripheral failure logging
    - **Property 6: Peripheral failure logging and continuation**
    - **Validates: Requirements 4.1, 4.2, 4.3**
    - Simulate various peripheral initialization failures
    - Verify error is logged (if UART/USB available)
    - Verify status flag is set to PERIPH_STATUS_FAILED
    - Verify initialization continues
    - _Requirements: 4.1, 4.2, 4.3_
  
  - [ ]* 8.8 Write property test for peripheral status consistency
    - **Property 7: Peripheral status structure consistency**
    - **Validates: Requirements 4.4, 4.11**
    - Test all peripherals after initialization
    - Verify peripheral_status reflects actual initialization results
    - Verify is_peripheral_available() returns correct values
    - _Requirements: 4.4, 4.11_
  
  - [ ]* 8.9 Write property test for individual peripheral failure flags
    - **Property 8: Individual peripheral failure flags**
    - **Validates: Requirements 4.5, 4.6, 4.7, 4.8, 4.9, 4.10**
    - Simulate failure of each peripheral individually
    - Verify corresponding status flag is set to PERIPH_STATUS_FAILED
    - Verify initialization continues for each case
    - _Requirements: 4.5, 4.6, 4.7, 4.8, 4.9, 4.10_
  
  - [x] 8.10 Implement main control loop
    - Implement `main()` function with infinite control loop
    - Kick watchdog at start of each loop iteration
    - Process POASLink commands every loop (100Hz)
    - Read sensors every loop if available (100Hz)
    - Execute control loop every iteration (100Hz)
    - Execute safety checks every iteration (100Hz)
    - Update motor outputs every iteration (100Hz)
    - Send telemetry at 10Hz (every 10 loops)
    - Send heartbeat at 1Hz (every 100 loops)
    - Toggle green LED at 1Hz for alive indication
    - Log debug data at 5Hz (every 20 loops)
    - Wait for next 10ms control tick before next iteration
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5, 5.6_
  
  - [x] 8.11 Implement interrupt handlers
    - Implement `HardFault_Handler()` calling emergency_stop() and blinking red LED
    - Implement `SysTick_Handler()` kicking watchdog
    - Ensure watchdog is kicked in long-running ISRs
    - _Requirements: 22.1, 22.2, 22.3, 22.4, 22.5_
  
  - [ ]* 8.12 Write property test for interrupt watchdog kicks
    - **Property 11: Interrupt watchdog kicks**
    - **Validates: Requirements 22.5**
    - Simulate long-running ISR (>1 second)
    - Verify watchdog is kicked within the ISR
    - _Requirements: 22.5_
  
  - [ ]* 8.13 Write unit tests for main loop
    - Test initialization sequence completes successfully
    - Test main loop timing (100Hz)
    - Test telemetry timing (10Hz)
    - Test heartbeat timing (1Hz)
    - Test emergency stop functionality
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5_

- [x] 9. Checkpoint - Integration verification
  - Ensure all Phase 6 tests pass
  - Verify complete initialization sequence works
  - Verify main loop runs at correct frequency
  - Test error recovery scenarios
  - Ask the user if questions arise

- [-] 10. Phase 7: Validation and Testing
  - [x] 10.1 Verify bootloader compatibility
    - Test firmware loads via PX4 bootloader
    - Verify firmware descriptor at offset 0x19C
    - Verify vector table at 0x08004000
    - Verify reset vector and stack pointer initialization
    - Test firmware boots successfully after bootloader handoff
    - _Requirements: 21.1, 21.2, 21.3, 21.4, 21.5, 23.1_
  
  - [x] 10.2 Verify peripheral initialization
    - Test all peripherals initialize successfully on target hardware
    - Test error recovery when peripherals fail
    - Test system boots with IMU disconnected
    - Test system boots with USB not connected
    - Verify LED status indicators work correctly
    - _Requirements: 23.1, 23.2_
  
  - [ ]* 10.3 Write property test for sensor reading equivalence
    - **Property 12: Functional equivalence - Sensor reading**
    - **Validates: Requirements 23.6**
    - Compare sensor readings between original and refactored firmware
    - Verify values are within acceptable tolerance
    - Test with multiple sensor configurations
    - _Requirements: 23.6_
  
  - [ ]* 10.4 Write property test for motor control equivalence
    - **Property 13: Functional equivalence - Motor control**
    - **Validates: Requirements 23.5**
    - Compare motor PWM outputs between original and refactored firmware
    - Verify identical PWM values for same control inputs
    - Test with various motor command sequences
    - _Requirements: 23.5_
  
  - [ ]* 10.5 Write property test for USB communication equivalence
    - **Property 14: Functional equivalence - USB communication**
    - **Validates: Requirements 23.3**
    - Send identical USB commands to both firmware versions
    - Compare responses byte-by-byte
    - Test with all POASLink protocol commands
    - _Requirements: 23.3_
  
  - [ ]* 10.6 Write property test for UART communication equivalence
    - **Property 15: Functional equivalence - UART communication**
    - **Validates: Requirements 23.4**
    - Send identical UART commands to both firmware versions
    - Compare responses byte-by-byte
    - Test with various command sequences
    - _Requirements: 23.4_
  
  - [x] 10.7 Verify control algorithms
    - Test attitude control with IMU data
    - Test depth control with barometer data
    - Test motor mixing produces correct thruster commands
    - Verify control loop runs at 100Hz
    - Test PID controllers respond correctly to errors
    - _Requirements: 23.7_
  
  - [-] 10.8 Verify POASLink protocol
    - Test all POASLink commands work correctly
    - Test telemetry messages are sent at correct rates
    - Test heartbeat messages
    - Verify protocol compatibility with existing ground station software
    - _Requirements: 23.8_
  
  - [ ] 10.9 Verify flash memory constraints
    - Build firmware with -O2 optimization
    - Verify binary size fits in available flash (< 2031616 bytes)
    - If too large, rebuild with -Os optimization
    - Verify firmware descriptor and vector table locations preserved
    - _Requirements: 24.1, 24.2, 24.3, 24.4_
  
  - [ ] 10.10 Code quality and maintainability review
    - Review all C code for proper comments and documentation
    - Verify function header comments describe purpose, parameters, and return values
    - Verify descriptive variable and function names
    - Verify consistent coding style
    - Verify logical code organization with section comments
    - _Requirements: 25.1, 25.2, 25.3, 25.4, 25.5, 25.6_
  
  - [ ] 10.11 Hardware-in-the-loop testing
    - Test complete boot sequence on target hardware
    - Test sensor reading accuracy
    - Test motor control precision
    - Test USB and UART communication reliability
    - Test watchdog timeout and recovery
    - Test error recovery scenarios (IMU failure, USB timeout, etc.)
    - Test system stability over extended operation (>1 hour)
    - _Requirements: 23.1, 23.2, 23.3, 23.4, 23.5, 23.6, 23.7, 23.8_

- [ ] 11. Final checkpoint - Complete validation
  - Ensure all property-based tests pass
  - Ensure all unit tests pass
  - Ensure all integration tests pass
  - Verify functional equivalence with original firmware
  - Verify performance requirements met
  - Verify no memory leaks or stack overflows
  - Ask the user if questions arise

## Notes

- Tasks marked with `*` are optional testing tasks and can be skipped for faster MVP
- Each task references specific requirements for traceability
- Checkpoints ensure incremental validation and provide opportunities for user feedback
- Property tests validate universal correctness properties from the design document
- Unit tests validate specific examples and edge cases
- The migration preserves performance-critical code in assembly (USB, SPI, I2C, sensors, fusion)
- All C code must be compiled with appropriate ARM Cortex-M4 flags for hardware compatibility
- Watchdog management is critical - must be kicked regularly to prevent system reset
- Error handling allows graceful degradation when non-critical peripherals fail
- Bootloader compatibility must be maintained throughout the migration
