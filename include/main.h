/**
 * @file main.h
 * @brief Main initialization and control loop declarations
 *
 * Declares the system initialization sequence and main entry point
 * for the STM32F427 flight controller firmware.
 */

#ifndef MAIN_H
#define MAIN_H

#include <stdint.h>

/**
 * Initialize all peripherals in the correct order.
 *
 * Sequence: GPIO → UART → USB → SPI → I2C → PWM → IMU → Barometer
 *           → Calibration → POASLink → Timer → Watchdog
 *
 * Each peripheral is initialized with error handling: failures set the
 * corresponding status flag and log an error, but initialization continues.
 * The watchdog is kicked after each peripheral to prevent timeout during boot.
 *
 * @return 0 on success, negative value if a critical peripheral failed
 */
int system_initialize(void);

/**
 * Emergency stop: disarm vehicle and zero all motor outputs.
 *
 * Safe to call from any context including fault handlers.
 * Turns on red LED and turns off green LED.
 */
void emergency_stop(void);

#endif /* MAIN_H */
