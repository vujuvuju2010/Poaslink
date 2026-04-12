# Low-Level Design Document: Firmware Stability and C Migration

## Overview

This design document provides detailed low-level implementation specifications for migrating the STM32F427 flight controller firmware from assembly to a mixed C/assembly architecture. The migration addresses critical stability issues while preserving performance-critical code paths in assembly.

The design focuses on:
- Extended watchdog timeout with strategic kick points throughout initialization
- Graceful error handling for peripheral initialization failures
- Systematic migration of non-performance-critical code to C
- Clear C/assembly interface boundaries with proper calling conventions
- Peripheral status tracking for degraded mode operation

### Design Philosophy

1. **Stability First**: All peripherals must handle initialization failures gracefully
2. **Performance Preservation**: Keep sensor reading, USB, and low-level drivers in assembly
3. **Maintainability**: Migrate control logic, initialization sequences, and protocol handling to C
4. **Compatibility**: Maintain bootloader compatibility and existing functionality

## Architecture

### High-Level Component Organization

```
┌─────────────────────────────────────────────────────────────┐
│                    Application Layer (C)                     │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │  Main Loop   │  │   Control    │  │   Safety     │      │
│  │   (main.c)   │  │  (control.c) │  │  (safety.c)  │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │     PID      │  │  POASLink    │  │ Calibration  │      │
│  │   (pid.c)    │  │ (poaslink.c) │  │(calibration.c)│     │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                  Hardware Abstraction (C)                    │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │   Watchdog   │  │     GPIO     │  │     UART     │      │
│  │ (watchdog.c) │  │   (gpio.c)   │  │   (uart.c)   │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │     PWM      │  │    Timer     │  │  Debug Log   │      │
│  │   (pwm.c)    │  │  (timer.c)   │  │(debug_log.c) │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│            Performance-Critical Drivers (Assembly)           │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │     USB      │  │     SPI      │  │     I2C      │      │
│  │   (usb.s)    │  │   (spi.s)    │  │   (i2c.s)    │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │   MPU6000    │  │   MS5611     │  │   Sensors    │      │
│  │ (mpu6000.s)  │  │  (ms5611.s)  │  │ (sensors.s)  │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│  ┌──────────────┐  ┌──────────────┐                        │
│  │ Sensor Fusion│  │   Madgwick   │                        │
│  │(sensor_fusion.s)│ (madgwick.s) │                        │
│  └──────────────┘  └──────────────┘                        │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                System Layer (Assembly)                       │
│  ┌──────────────┐  ┌──────────────┐                        │
│  │   Startup    │  │    System    │                        │
│  │  (startup.s) │  │  (system.s)  │                        │
│  └──────────────┘  └──────────────┘                        │
└─────────────────────────────────────────────────────────────┘
```

### Initialization Sequence Flow

```mermaid
graph TD
    A[Reset] --> B[startup.s: Vector Table Setup]
    B --> C[startup.s: Clock Init 168MHz]
    C --> D[startup.s: FPU Enable]
    D --> E[main: Watchdog Kick]
    E --> F[main: GPIO Init]
    F --> G{GPIO Success?}
    G -->|Yes| H[Watchdog Kick]
    G -->|No| I[Set gpio_unavailable flag]
    I --> H
    H --> J[UART Init]
    J --> K{UART Success?}
    K -->|Yes| L[Watchdog Kick]
    K -->|No| M[Set uart_unavailable flag]
    M --> L
    L --> N[USB Init]
    N --> O[Wait USB Enumeration 500ms]
    O --> P[Watchdog Kick]
    P --> Q[SPI Init]
    Q --> R[I2C Init]
    R --> S[PWM Init]
    S --> T[IMU Init]
    T --> U{IMU Success?}
    U -->|Yes| V[Watchdog Kick]
    U -->|No| W[Set imu_unavailable flag]
    W --> X[Log Error]
    X --> V
    V --> Y[Barometer Init]
    Y --> Z[Calibration]
    Z --> AA[Watchdog Init 15s]
    AA --> AB[Enter Main Loop]
```

## Components and Interfaces

### 1. Peripheral Status Tracking

#### Data Structure: `peripheral_status_t`

```c
// include/peripheral_status.h

#ifndef PERIPHERAL_STATUS_H
#define PERIPHERAL_STATUS_H

#include <stdint.h>
#include <stdbool.h>

typedef enum {
    PERIPH_STATUS_UNINITIALIZED = 0,
    PERIPH_STATUS_INITIALIZING  = 1,
    PERIPH_STATUS_OK            = 2,
    PERIPH_STATUS_FAILED        = 3,
    PERIPH_STATUS_DEGRADED      = 4
} peripheral_status_enum_t;

typedef struct {
    peripheral_status_enum_t gpio;
    peripheral_status_enum_t uart;
    peripheral_status_enum_t usb;
    peripheral_status_enum_t spi;
    peripheral_status_enum_t i2c;
    peripheral_status_enum_t pwm;
    peripheral_status_enum_t imu;
    peripheral_status_enum_t barometer;
    peripheral_status_enum_t timer;
    
    // Error counters for diagnostics
    uint32_t gpio_error_count;
    uint32_t uart_error_count;
    uint32_t usb_error_count;
    uint32_t spi_error_count;
    uint32_t i2c_error_count;
    uint32_t pwm_error_count;
    uint32_t imu_error_count;
    uint32_t barometer_error_count;
    
    // Timestamp of last successful operation (in milliseconds)
    uint32_t gpio_last_ok;
    uint32_t uart_last_ok;
    uint32_t usb_last_ok;
    uint32_t spi_last_ok;
    uint32_t i2c_last_ok;
    uint32_t pwm_last_ok;
    uint32_t imu_last_ok;
    uint32_t barometer_last_ok;
} peripheral_status_t;

// Global peripheral status instance
extern peripheral_status_t g_peripheral_status;

// Status query functions
bool is_peripheral_available(peripheral_status_enum_t status);
const char* peripheral_status_string(peripheral_status_enum_t status);

#endif // PERIPHERAL_STATUS_H
```

#### Implementation: `src/peripheral_status.c`

```c
#include "peripheral_status.h"
#include <string.h>

peripheral_status_t g_peripheral_status = {0};

bool is_peripheral_available(peripheral_status_enum_t status) {
    return (status == PERIPH_STATUS_OK || status == PERIPH_STATUS_DEGRADED);
}

const char* peripheral_status_string(peripheral_status_enum_t status) {
    switch (status) {
        case PERIPH_STATUS_UNINITIALIZED: return "UNINITIALIZED";
        case PERIPH_STATUS_INITIALIZING:  return "INITIALIZING";
        case PERIPH_STATUS_OK:            return "OK";
        case PERIPH_STATUS_FAILED:        return "FAILED";
        case PERIPH_STATUS_DEGRADED:      return "DEGRADED";
        default:                          return "UNKNOWN";
    }
}
```

### 2. Watchdog Management (C Migration)

#### Header: `include/watchdog.h`

```c
#ifndef WATCHDOG_H
#define WATCHDOG_H

#include <stdint.h>

// Watchdog timeout configuration
#define WATCHDOG_TIMEOUT_MS     15000  // 15 seconds
#define WATCHDOG_PRESCALER      6      // Divider = 256
#define WATCHDOG_RELOAD_VALUE   1875   // For 15s at 32kHz LSI

// IWDG register addresses
#define IWDG_BASE               0x40003000
#define IWDG_KR                 (*(volatile uint32_t*)(IWDG_BASE + 0x00))
#define IWDG_PR                 (*(volatile uint32_t*)(IWDG_BASE + 0x04))
#define IWDG_RLR                (*(volatile uint32_t*)(IWDG_BASE + 0x08))
#define IWDG_SR                 (*(volatile uint32_t*)(IWDG_BASE + 0x0C))

// IWDG key values
#define IWDG_KEY_RELOAD         0xAAAA
#define IWDG_KEY_ENABLE         0xCCCC
#define IWDG_KEY_WRITE          0x5555

/**
 * Initialize the independent watchdog timer with 15-second timeout
 * 
 * This function configures the IWDG with:
 * - Prescaler: 256 (LSI/256 ≈ 125Hz)
 * - Reload value: 1875 (15 seconds at 125Hz)
 * 
 * The watchdog must be kicked periodically via watchdog_kick() to prevent reset.
 * 
 * @return 0 on success, -1 on timeout waiting for register update
 */
int watchdog_init(void);

/**
 * Kick (reload) the watchdog timer to prevent system reset
 * 
 * This function must be called at least once every 15 seconds after
 * watchdog_init() has been called. It resets the countdown timer.
 * 
 * This function is safe to call from both C and assembly code.
 * It is safe to call from interrupt context.
 */
void watchdog_kick(void);

/**
 * Get the current watchdog status register value
 * 
 * @return IWDG_SR register value (0 = ready, non-zero = busy)
 */
uint32_t watchdog_get_status(void);

#endif // WATCHDOG_H
```

#### Implementation: `src/watchdog.c`

```c
#include "watchdog.h"
#include "peripheral_status.h"

int watchdog_init(void) {
    uint32_t timeout = 100000;  // Timeout counter for register updates
    
    // Enable write access to IWDG_PR and IWDG_RLR
    IWDG_KR = IWDG_KEY_WRITE;
    
    // Set prescaler to 256 (PR = 6)
    IWDG_PR = WATCHDOG_PRESCALER;
    
    // Set reload value for 15 seconds
    // LSI ≈ 32kHz, after /256 prescaler = 125Hz
    // 15 seconds * 125Hz = 1875 counts
    IWDG_RLR = WATCHDOG_RELOAD_VALUE;
    
    // Wait for registers to update (PVU and RVU bits in SR must be 0)
    while ((IWDG_SR != 0) && (timeout > 0)) {
        timeout--;
    }
    
    if (timeout == 0) {
        return -1;  // Timeout error
    }
    
    // Reload counter to initial value
    IWDG_KR = IWDG_KEY_RELOAD;
    
    // Start the watchdog
    IWDG_KR = IWDG_KEY_ENABLE;
    
    return 0;  // Success
}

void watchdog_kick(void) {
    IWDG_KR = IWDG_KEY_RELOAD;
}

uint32_t watchdog_get_status(void) {
    return IWDG_SR;
}
```

### 3. GPIO Management (C Migration)

#### Header: `include/gpio.h`

```c
#ifndef GPIO_H
#define GPIO_H

#include <stdint.h>
#include <stdbool.h>

// GPIO register base addresses
#define GPIOA_BASE  0x40020000
#define GPIOB_BASE  0x40020400
#define GPIOC_BASE  0x40020800
#define GPIOD_BASE  0x40020C00
#define GPIOE_BASE  0x40021000

// GPIO register offsets
#define GPIO_MODER      0x00
#define GPIO_OTYPER     0x04
#define GPIO_OSPEEDR    0x08
#define GPIO_PUPDR      0x0C
#define GPIO_IDR        0x10
#define GPIO_ODR        0x14
#define GPIO_BSRR       0x18

// LED pin definitions (Pixhawk 2.4.8)
#define LED_GREEN_PIN   1   // PB1
#define LED_BLUE_PIN    3   // PB3
#define LED_RED_PIN     11  // PB11

typedef enum {
    LED_GREEN = LED_GREEN_PIN,
    LED_BLUE  = LED_BLUE_PIN,
    LED_RED   = LED_RED_PIN
} led_t;

/**
 * Initialize GPIO pins for LED control
 * 
 * Configures PB1 (Green), PB3 (Blue), and PB11 (Red) as:
 * - Output mode
 * - Push-pull
 * - High speed
 * - No pull-up/pull-down
 * 
 * Initial state: Red LED ON (boot indicator), others OFF
 * 
 * @return 0 on success, -1 on failure
 */
int gpio_init(void);

/**
 * Set LED state
 * 
 * @param led LED identifier (LED_GREEN, LED_BLUE, or LED_RED)
 * @param state true = ON, false = OFF
 */
void gpio_set_led(led_t led, bool state);

/**
 * Toggle LED state
 * 
 * @param led LED identifier
 */
void gpio_toggle_led(led_t led);

/**
 * Get LED state
 * 
 * @param led LED identifier
 * @return true if LED is ON, false if OFF
 */
bool gpio_get_led(led_t led);

/**
 * Set all LEDs to a specific pattern
 * 
 * @param green Green LED state
 * @param blue Blue LED state
 * @param red Red LED state
 */
void gpio_set_led_pattern(bool green, bool blue, bool red);

#endif // GPIO_H
```


#### Implementation: `src/gpio.c`

```c
#include "gpio.h"
#include "peripheral_status.h"

// Helper macro to access GPIO registers
#define GPIO_REG(base, offset) (*(volatile uint32_t*)((base) + (offset)))

int gpio_init(void) {
    g_peripheral_status.gpio = PERIPH_STATUS_INITIALIZING;
    
    // Configure LED pins on GPIOB
    volatile uint32_t* moder = (volatile uint32_t*)(GPIOB_BASE + GPIO_MODER);
    volatile uint32_t* otyper = (volatile uint32_t*)(GPIOB_BASE + GPIO_OTYPER);
    volatile uint32_t* ospeedr = (volatile uint32_t*)(GPIOB_BASE + GPIO_OSPEEDR);
    volatile uint32_t* odr = (volatile uint32_t*)(GPIOB_BASE + GPIO_ODR);
    
    uint32_t temp;
    
    // Set PB1, PB3, PB11 as outputs
    temp = *moder;
    temp &= ~((0x3 << (LED_GREEN_PIN * 2)) | 
              (0x3 << (LED_BLUE_PIN * 2)) | 
              (0x3 << (LED_RED_PIN * 2)));
    temp |= ((0x1 << (LED_GREEN_PIN * 2)) | 
             (0x1 << (LED_BLUE_PIN * 2)) | 
             (0x1 << (LED_RED_PIN * 2)));
    *moder = temp;
    
    // Set output type to push-pull (clear bits)
    temp = *otyper;
    temp &= ~((1 << LED_GREEN_PIN) | (1 << LED_BLUE_PIN) | (1 << LED_RED_PIN));
    *otyper = temp;
    
    // Set speed to high
    temp = *ospeedr;
    temp |= ((0x3 << (LED_GREEN_PIN * 2)) | 
             (0x3 << (LED_BLUE_PIN * 2)) | 
             (0x3 << (LED_RED_PIN * 2)));
    *ospeedr = temp;
    
    // Initial state: Red LED ON (boot indicator)
    temp = *odr;
    temp |= (1 << LED_RED_PIN);
    temp &= ~((1 << LED_GREEN_PIN) | (1 << LED_BLUE_PIN));
    *odr = temp;
    
    g_peripheral_status.gpio = PERIPH_STATUS_OK;
    return 0;
}

void gpio_set_led(led_t led, bool state) {
    volatile uint32_t* odr = (volatile uint32_t*)(GPIOB_BASE + GPIO_ODR);
    uint32_t temp = *odr;
    
    if (state) {
        temp |= (1 << led);
    } else {
        temp &= ~(1 << led);
    }
    
    *odr = temp;
}

void gpio_toggle_led(led_t led) {
    volatile uint32_t* odr = (volatile uint32_t*)(GPIOB_BASE + GPIO_ODR);
    *odr ^= (1 << led);
}

bool gpio_get_led(led_t led) {
    volatile uint32_t* odr = (volatile uint32_t*)(GPIOB_BASE + GPIO_ODR);
    return (*odr & (1 << led)) != 0;
}

void gpio_set_led_pattern(bool green, bool blue, bool red) {
    volatile uint32_t* odr = (volatile uint32_t*)(GPIOB_BASE + GPIO_ODR);
    uint32_t temp = *odr;
    
    // Clear all LED bits
    temp &= ~((1 << LED_GREEN_PIN) | (1 << LED_BLUE_PIN) | (1 << LED_RED_PIN));
    
    // Set requested LEDs
    if (green) temp |= (1 << LED_GREEN_PIN);
    if (blue)  temp |= (1 << LED_BLUE_PIN);
    if (red)   temp |= (1 << LED_RED_PIN);
    
    *odr = temp;
}
```

### 4. UART Communication (C Migration)

#### Header: `include/uart.h`

```c
#ifndef UART_H
#define UART_H

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

// USART1 register addresses
#define USART1_BASE     0x40011000
#define USART_SR        0x00
#define USART_DR        0x04
#define USART_BRR       0x08
#define USART_CR1       0x0C

// USART status register bits
#define USART_SR_TXE    (1 << 7)  // Transmit data register empty
#define USART_SR_RXNE   (1 << 5)  // Read data register not empty
#define USART_SR_TC     (1 << 6)  // Transmission complete

// USART control register bits
#define USART_CR1_UE    (1 << 13) // USART enable
#define USART_CR1_TE    (1 << 3)  // Transmitter enable
#define USART_CR1_RE    (1 << 2)  // Receiver enable

// Configuration
#define UART_BAUD_RATE  115200
#define UART_TIMEOUT_MS 100

/**
 * Initialize USART1 for debug logging
 * 
 * Configuration:
 * - Baud rate: 115200
 * - Data bits: 8
 * - Stop bits: 1
 * - Parity: None
 * - Flow control: None
 * 
 * Pins: PA9 (TX), PA10 (RX)
 * 
 * @return 0 on success, -1 on failure
 */
int uart_init(void);

/**
 * Send a single byte via UART
 * 
 * @param data Byte to send
 * @return 0 on success, -1 on timeout
 */
int uart_send_byte(uint8_t data);

/**
 * Send a buffer via UART
 * 
 * @param data Pointer to data buffer
 * @param length Number of bytes to send
 * @return Number of bytes sent, or -1 on error
 */
int uart_send(const uint8_t* data, size_t length);

/**
 * Send a null-terminated string via UART
 * 
 * @param str Null-terminated string
 * @return Number of bytes sent, or -1 on error
 */
int uart_send_string(const char* str);

/**
 * Receive a single byte from UART (non-blocking)
 * 
 * @param data Pointer to store received byte
 * @return 0 on success, -1 if no data available
 */
int uart_receive_byte(uint8_t* data);

/**
 * Receive data from UART with timeout
 * 
 * @param buffer Buffer to store received data
 * @param length Maximum number of bytes to receive
 * @param timeout_ms Timeout in milliseconds
 * @return Number of bytes received, or -1 on error
 */
int uart_receive(uint8_t* buffer, size_t length, uint32_t timeout_ms);

/**
 * Check if UART transmit buffer is empty
 * 
 * @return true if ready to transmit, false otherwise
 */
bool uart_tx_ready(void);

/**
 * Check if UART has received data available
 * 
 * @return true if data available, false otherwise
 */
bool uart_rx_available(void);

#endif // UART_H
```

#### Implementation: `src/uart.c`

```c
#include "uart.h"
#include "peripheral_status.h"
#include <string.h>

// Helper macros
#define USART1_REG(offset) (*(volatile uint32_t*)(USART1_BASE + (offset)))

// RCC register for clock enable
#define RCC_APB2ENR (*(volatile uint32_t*)0x40023844)
#define RCC_APB2ENR_USART1EN (1 << 4)

// GPIO configuration for USART1 pins (PA9, PA10)
#define GPIOA_MODER   (*(volatile uint32_t*)0x40020000)
#define GPIOA_AFRH    (*(volatile uint32_t*)0x40020024)

int uart_init(void) {
    g_peripheral_status.uart = PERIPH_STATUS_INITIALIZING;
    
    // Enable USART1 clock
    RCC_APB2ENR |= RCC_APB2ENR_USART1EN;
    
    // Configure PA9 (TX) and PA10 (RX) as alternate function
    uint32_t temp = GPIOA_MODER;
    temp &= ~((0x3 << 18) | (0x3 << 20));  // Clear PA9, PA10
    temp |= ((0x2 << 18) | (0x2 << 20));   // Set alternate function
    GPIOA_MODER = temp;
    
    // Set alternate function 7 (USART1) for PA9 and PA10
    temp = GPIOA_AFRH;
    temp &= ~((0xF << 4) | (0xF << 8));    // Clear AF for PA9, PA10
    temp |= ((0x7 << 4) | (0x7 << 8));     // AF7 for both
    GPIOA_AFRH = temp;
    
    // Configure USART1
    // Baud rate = fCK / (16 * USARTDIV)
    // For 168MHz APB2 clock and 115200 baud:
    // USARTDIV = 168000000 / (16 * 115200) = 91.145833
    // BRR = 91 + 0.145833*16 = 91 + 2.333 ≈ 91.2 = 0x5B2
    USART1_REG(USART_BRR) = 0x5B2;
    
    // Enable USART, transmitter, and receiver
    USART1_REG(USART_CR1) = USART_CR1_UE | USART_CR1_TE | USART_CR1_RE;
    
    g_peripheral_status.uart = PERIPH_STATUS_OK;
    return 0;
}

int uart_send_byte(uint8_t data) {
    uint32_t timeout = 100000;
    
    // Wait for transmit buffer to be empty
    while (!(USART1_REG(USART_SR) & USART_SR_TXE) && timeout > 0) {
        timeout--;
    }
    
    if (timeout == 0) {
        g_peripheral_status.uart_error_count++;
        return -1;
    }
    
    // Send data
    USART1_REG(USART_DR) = data;
    
    return 0;
}

int uart_send(const uint8_t* data, size_t length) {
    if (!is_peripheral_available(g_peripheral_status.uart)) {
        return -1;
    }
    
    for (size_t i = 0; i < length; i++) {
        if (uart_send_byte(data[i]) != 0) {
            return i;  // Return number of bytes sent before error
        }
    }
    
    return length;
}

int uart_send_string(const char* str) {
    return uart_send((const uint8_t*)str, strlen(str));
}

int uart_receive_byte(uint8_t* data) {
    if (USART1_REG(USART_SR) & USART_SR_RXNE) {
        *data = USART1_REG(USART_DR) & 0xFF;
        return 0;
    }
    return -1;
}

int uart_receive(uint8_t* buffer, size_t length, uint32_t timeout_ms) {
    if (!is_peripheral_available(g_peripheral_status.uart)) {
        return -1;
    }
    
    size_t received = 0;
    uint32_t timeout = timeout_ms * 1000;  // Approximate conversion
    
    while (received < length && timeout > 0) {
        if (uart_receive_byte(&buffer[received]) == 0) {
            received++;
        }
        timeout--;
    }
    
    return received;
}

bool uart_tx_ready(void) {
    return (USART1_REG(USART_SR) & USART_SR_TXE) != 0;
}

bool uart_rx_available(void) {
    return (USART1_REG(USART_SR) & USART_SR_RXNE) != 0;
}
```

### 5. Timer Management (C Migration)

#### Header: `include/timer.h`

```c
#ifndef TIMER_H
#define TIMER_H

#include <stdint.h>
#include <stdbool.h>

// Timer base addresses
#define TIM7_BASE       0x40001400

// Timer register offsets
#define TIM_CR1         0x00
#define TIM_DIER        0x0C
#define TIM_SR          0x10
#define TIM_CNT         0x24
#define TIM_PSC         0x28
#define TIM_ARR         0x2C

// Control loop timing
#define CONTROL_LOOP_FREQ_HZ    100
#define CONTROL_LOOP_PERIOD_MS  10

/**
 * Initialize system timers
 * 
 * Configures TIM7 for 100Hz control loop timing
 * 
 * @return 0 on success, -1 on failure
 */
int timer_init(void);

/**
 * Delay for specified milliseconds (blocking)
 * 
 * Uses cycle counting for approximate delay.
 * Not suitable for precise timing.
 * 
 * @param ms Milliseconds to delay
 */
void delay_ms(uint32_t ms);

/**
 * Delay for specified microseconds (blocking)
 * 
 * @param us Microseconds to delay
 */
void delay_us(uint32_t us);

/**
 * Get system uptime in milliseconds
 * 
 * @return Milliseconds since timer_init() was called
 */
uint32_t get_uptime_ms(void);

/**
 * Wait for next control loop tick (100Hz)
 * 
 * Blocks until the next 10ms control period begins.
 * Used to maintain precise 100Hz loop timing.
 */
void wait_control_tick(void);

/**
 * Check if control tick is ready (non-blocking)
 * 
 * @return true if 10ms period has elapsed, false otherwise
 */
bool is_control_tick_ready(void);

#endif // TIMER_H
```

#### Implementation: `src/timer.c`

```c
#include "timer.h"
#include "peripheral_status.h"

// RCC register for timer clock enable
#define RCC_APB1ENR (*(volatile uint32_t*)0x40023840)
#define RCC_APB1ENR_TIM7EN (1 << 5)

// System tick counter (incremented by TIM7 interrupt)
static volatile uint32_t system_tick_ms = 0;
static volatile bool control_tick_flag = false;

int timer_init(void) {
    g_peripheral_status.timer = PERIPH_STATUS_INITIALIZING;
    
    // Enable TIM7 clock
    RCC_APB1ENR |= RCC_APB1ENR_TIM7EN;
    
    // Configure TIM7 for 1kHz (1ms) tick
    // APB1 clock = 84MHz (assuming 168MHz system clock with APB1 prescaler /2)
    // Prescaler = 84000 - 1 (84MHz / 84000 = 1kHz)
    volatile uint32_t* tim7_psc = (volatile uint32_t*)(TIM7_BASE + TIM_PSC);
    volatile uint32_t* tim7_arr = (volatile uint32_t*)(TIM7_BASE + TIM_ARR);
    volatile uint32_t* tim7_cr1 = (volatile uint32_t*)(TIM7_BASE + TIM_CR1);
    volatile uint32_t* tim7_dier = (volatile uint32_t*)(TIM7_BASE + TIM_DIER);
    
    *tim7_psc = 84000 - 1;  // 1kHz tick rate
    *tim7_arr = 1 - 1;      // Interrupt every 1ms
    
    // Enable update interrupt
    *tim7_dier = 0x01;
    
    // Enable timer
    *tim7_cr1 = 0x01;
    
    // Enable TIM7 interrupt in NVIC (IRQ 55)
    volatile uint32_t* nvic_iser1 = (volatile uint32_t*)0xE000E104;
    *nvic_iser1 = (1 << (55 - 32));
    
    g_peripheral_status.timer = PERIPH_STATUS_OK;
    return 0;
}

void delay_ms(uint32_t ms) {
    // Approximate delay using cycle counting
    // At 168MHz, ~42000 cycles per millisecond
    volatile uint32_t cycles = ms * 42000;
    while (cycles--) {
        __asm__ volatile ("nop");
    }
}

void delay_us(uint32_t us) {
    // Approximate delay: 168 cycles per microsecond
    volatile uint32_t cycles = us * 42;
    while (cycles--) {
        __asm__ volatile ("nop");
    }
}

uint32_t get_uptime_ms(void) {
    return system_tick_ms;
}

void wait_control_tick(void) {
    while (!control_tick_flag) {
        __asm__ volatile ("wfi");  // Wait for interrupt
    }
    control_tick_flag = false;
}

bool is_control_tick_ready(void) {
    if (control_tick_flag) {
        control_tick_flag = false;
        return true;
    }
    return false;
}

// TIM7 interrupt handler (called every 1ms)
void TIM7_IRQHandler(void) {
    volatile uint32_t* tim7_sr = (volatile uint32_t*)(TIM7_BASE + TIM_SR);
    
    // Clear update interrupt flag
    *tim7_sr = 0;
    
    // Increment system tick
    system_tick_ms++;
    
    // Set control tick flag every 10ms (100Hz)
    if ((system_tick_ms % CONTROL_LOOP_PERIOD_MS) == 0) {
        control_tick_flag = true;
    }
}
```

### 6. Debug Logging (C Migration)

#### Header: `include/debug_log.h`

```c
#ifndef DEBUG_LOG_H
#define DEBUG_LOG_H

#include <stdint.h>
#include <stdarg.h>

typedef enum {
    LOG_LEVEL_DEBUG = 0,
    LOG_LEVEL_INFO  = 1,
    LOG_LEVEL_WARN  = 2,
    LOG_LEVEL_ERROR = 3
} log_level_t;

/**
 * Initialize debug logging system
 * 
 * @return 0 on success, -1 on failure
 */
int debug_log_init(void);

/**
 * Log a string message
 * 
 * Sends message to all available channels (UART, USB)
 * 
 * @param str Null-terminated string
 */
void log_string(const char* str);

/**
 * Log a formatted message with level
 * 
 * @param level Log level
 * @param format Printf-style format string
 * @param ... Variable arguments
 */
void log_message(log_level_t level, const char* format, ...);

/**
 * Log debug message (convenience wrapper)
 */
void log_debug(const char* format, ...);

/**
 * Log info message (convenience wrapper)
 */
void log_info(const char* format, ...);

/**
 * Log warning message (convenience wrapper)
 */
void log_warn(const char* format, ...);

/**
 * Log error message (convenience wrapper)
 */
void log_error(const char* format, ...);

/**
 * Log peripheral status
 */
void log_peripheral_status(void);

/**
 * Log sensor data
 */
void log_sensors(void);

/**
 * Log motor status
 */
void log_motors(void);

/**
 * Log vehicle status
 */
void log_status(void);

#endif // DEBUG_LOG_H
```


#### Implementation: `src/debug_log.c`

```c
#include "debug_log.h"
#include "uart.h"
#include "peripheral_status.h"
#include <stdio.h>
#include <string.h>

// Assembly function declarations for USB logging
extern int usb_send_string(const char* str);
extern int usb_is_ready(void);

// Log buffer for formatting
static char log_buffer[256];

int debug_log_init(void) {
    // Nothing to initialize - uses UART and USB
    return 0;
}

void log_string(const char* str) {
    // Try UART first
    if (is_peripheral_available(g_peripheral_status.uart)) {
        uart_send_string(str);
    }
    
    // Try USB if available
    if (is_peripheral_available(g_peripheral_status.usb) && usb_is_ready()) {
        usb_send_string(str);
    }
}

static const char* level_strings[] = {
    "[DEBUG] ",
    "[INFO]  ",
    "[WARN]  ",
    "[ERROR] "
};

void log_message(log_level_t level, const char* format, ...) {
    va_list args;
    
    // Add level prefix
    strcpy(log_buffer, level_strings[level]);
    size_t prefix_len = strlen(log_buffer);
    
    // Format message
    va_start(args, format);
    vsnprintf(log_buffer + prefix_len, sizeof(log_buffer) - prefix_len - 3, format, args);
    va_end(args);
    
    // Add newline
    strcat(log_buffer, "\r\n");
    
    // Send to log
    log_string(log_buffer);
}

void log_debug(const char* format, ...) {
    va_list args;
    va_start(args, format);
    vsnprintf(log_buffer, sizeof(log_buffer) - 3, format, args);
    va_end(args);
    strcat(log_buffer, "\r\n");
    log_string(log_buffer);
}

void log_info(const char* format, ...) {
    va_list args;
    va_start(args, format);
    log_message(LOG_LEVEL_INFO, format, args);
    va_end(args);
}

void log_warn(const char* format, ...) {
    va_list args;
    va_start(args, format);
    log_message(LOG_LEVEL_WARN, format, args);
    va_end(args);
}

void log_error(const char* format, ...) {
    va_list args;
    va_start(args, format);
    log_message(LOG_LEVEL_ERROR, format, args);
    va_end(args);
}

void log_peripheral_status(void) {
    log_info("=== Peripheral Status ===");
    log_info("GPIO:      %s", peripheral_status_string(g_peripheral_status.gpio));
    log_info("UART:      %s", peripheral_status_string(g_peripheral_status.uart));
    log_info("USB:       %s", peripheral_status_string(g_peripheral_status.usb));
    log_info("SPI:       %s", peripheral_status_string(g_peripheral_status.spi));
    log_info("I2C:       %s", peripheral_status_string(g_peripheral_status.i2c));
    log_info("PWM:       %s", peripheral_status_string(g_peripheral_status.pwm));
    log_info("IMU:       %s", peripheral_status_string(g_peripheral_status.imu));
    log_info("Barometer: %s", peripheral_status_string(g_peripheral_status.barometer));
}

// Assembly function declarations for sensor data access
extern void get_attitude(float* roll, float* pitch, float* yaw);
extern void get_velocity(float* vx, float* vy, float* vz);

void log_sensors(void) {
    float roll, pitch, yaw;
    float vx, vy, vz;
    
    if (is_peripheral_available(g_peripheral_status.imu)) {
        get_attitude(&roll, &pitch, &yaw);
        log_debug("Attitude: R=%.2f P=%.2f Y=%.2f", roll, pitch, yaw);
        
        get_velocity(&vx, &vy, &vz);
        log_debug("Velocity: X=%.2f Y=%.2f Z=%.2f", vx, vy, vz);
    }
}

// Assembly function declarations for motor status
extern void get_motor_pwm(uint16_t* pwm_values);

void log_motors(void) {
    if (is_peripheral_available(g_peripheral_status.pwm)) {
        uint16_t pwm[8];
        get_motor_pwm(pwm);
        log_debug("Motors: [%d %d %d %d %d %d %d %d]", 
                  pwm[0], pwm[1], pwm[2], pwm[3],
                  pwm[4], pwm[5], pwm[6], pwm[7]);
    }
}

// Assembly function declarations for vehicle status
extern uint8_t is_armed(void);
extern uint8_t get_flight_mode(void);

void log_status(void) {
    log_debug("Armed: %s, Mode: %d, Uptime: %lu ms",
              is_armed() ? "YES" : "NO",
              get_flight_mode(),
              get_uptime_ms());
}
```

### 7. PWM Motor Control (C Migration)

#### Header: `include/pwm.h`

```c
#ifndef PWM_H
#define PWM_H

#include <stdint.h>
#include <stdbool.h>

// Motor configuration
#define NUM_MOTORS          8
#define PWM_FREQUENCY_HZ    50
#define PWM_MIN_US          1000
#define PWM_NEUTRAL_US      1500
#define PWM_MAX_US          2000

// Motor indices
typedef enum {
    MOTOR_FL_VERT = 0,  // Front-Left Vertical
    MOTOR_FR_VERT = 1,  // Front-Right Vertical
    MOTOR_RL_VERT = 2,  // Rear-Left Vertical
    MOTOR_RR_VERT = 3,  // Rear-Right Vertical
    MOTOR_FL_HORZ = 4,  // Front-Left Horizontal
    MOTOR_FR_HORZ = 5,  // Front-Right Horizontal
    MOTOR_RL_HORZ = 6,  // Rear-Left Horizontal
    MOTOR_RR_HORZ = 7   // Rear-Right Horizontal
} motor_id_t;

/**
 * Initialize PWM for motor control
 * 
 * Configures TIM1 and TIM2 for 50Hz PWM output
 * All motors initialized to neutral (1500μs)
 * 
 * @return 0 on success, -1 on failure
 */
int pwm_init(void);

/**
 * Set motor PWM value in microseconds
 * 
 * @param motor Motor index (0-7)
 * @param pulse_us Pulse width in microseconds (1000-2000)
 * @return 0 on success, -1 on invalid parameters
 */
int pwm_set_motor(motor_id_t motor, uint16_t pulse_us);

/**
 * Set all motors to neutral (1500μs)
 */
void pwm_motors_neutral(void);

/**
 * Set all motors to minimum (1000μs)
 */
void pwm_motors_min(void);

/**
 * Get current motor PWM value
 * 
 * @param motor Motor index
 * @return Current pulse width in microseconds
 */
uint16_t pwm_get_motor(motor_id_t motor);

/**
 * Get all motor PWM values
 * 
 * @param pwm_values Array of 8 uint16_t to store values
 */
void pwm_get_all_motors(uint16_t* pwm_values);

/**
 * Enable/disable motor outputs
 * 
 * @param enable true to enable, false to disable (sets all to neutral)
 */
void pwm_enable_motors(bool enable);

#endif // PWM_H
```

#### Implementation: `src/pwm.c`

```c
#include "pwm.h"
#include "peripheral_status.h"

// Timer base addresses
#define TIM1_BASE   0x40010000
#define TIM2_BASE   0x40000000

// Timer register offsets
#define TIM_CR1     0x00
#define TIM_PSC     0x28
#define TIM_ARR     0x2C
#define TIM_CCR1    0x34
#define TIM_CCR2    0x38
#define TIM_CCR3    0x3C
#define TIM_CCR4    0x40
#define TIM_CCMR1   0x18
#define TIM_CCMR2   0x1C
#define TIM_CCER    0x20
#define TIM_BDTR    0x44

// RCC clock enable
#define RCC_APB2ENR (*(volatile uint32_t*)0x40023844)
#define RCC_APB1ENR (*(volatile uint32_t*)0x40023840)

// Current motor PWM values
static uint16_t motor_pwm[NUM_MOTORS];
static bool motors_enabled = false;

int pwm_init(void) {
    g_peripheral_status.pwm = PERIPH_STATUS_INITIALIZING;
    
    // Enable TIM1 and TIM2 clocks
    RCC_APB2ENR |= (1 << 0);  // TIM1
    RCC_APB1ENR |= (1 << 0);  // TIM2
    
    // Configure TIM1 for 50Hz PWM (motors 0-3)
    // APB2 timer clock = 168MHz
    // Prescaler = 168 - 1 (1MHz tick rate)
    // ARR = 20000 - 1 (50Hz = 20ms period)
    volatile uint32_t* tim1_psc = (volatile uint32_t*)(TIM1_BASE + TIM_PSC);
    volatile uint32_t* tim1_arr = (volatile uint32_t*)(TIM1_BASE + TIM_ARR);
    volatile uint32_t* tim1_ccmr1 = (volatile uint32_t*)(TIM1_BASE + TIM_CCMR1);
    volatile uint32_t* tim1_ccmr2 = (volatile uint32_t*)(TIM1_BASE + TIM_CCMR2);
    volatile uint32_t* tim1_ccer = (volatile uint32_t*)(TIM1_BASE + TIM_CCER);
    volatile uint32_t* tim1_bdtr = (volatile uint32_t*)(TIM1_BASE + TIM_BDTR);
    volatile uint32_t* tim1_cr1 = (volatile uint32_t*)(TIM1_BASE + TIM_CR1);
    
    *tim1_psc = 168 - 1;
    *tim1_arr = 20000 - 1;
    
    // Configure all 4 channels as PWM mode 1
    *tim1_ccmr1 = 0x6868;  // OC1M=110, OC2M=110 (PWM mode 1)
    *tim1_ccmr2 = 0x6868;  // OC3M=110, OC4M=110
    
    // Enable all 4 channels
    *tim1_ccer = 0x1111;
    
    // Enable main output (required for TIM1)
    *tim1_bdtr = 0x8000;
    
    // Configure TIM2 for 50Hz PWM (motors 4-7)
    // APB1 timer clock = 84MHz
    // Prescaler = 84 - 1 (1MHz tick rate)
    volatile uint32_t* tim2_psc = (volatile uint32_t*)(TIM2_BASE + TIM_PSC);
    volatile uint32_t* tim2_arr = (volatile uint32_t*)(TIM2_BASE + TIM_ARR);
    volatile uint32_t* tim2_ccmr1 = (volatile uint32_t*)(TIM2_BASE + TIM_CCMR1);
    volatile uint32_t* tim2_ccmr2 = (volatile uint32_t*)(TIM2_BASE + TIM_CCMR2);
    volatile uint32_t* tim2_ccer = (volatile uint32_t*)(TIM2_BASE + TIM_CCER);
    volatile uint32_t* tim2_cr1 = (volatile uint32_t*)(TIM2_BASE + TIM_CR1);
    
    *tim2_psc = 84 - 1;
    *tim2_arr = 20000 - 1;
    *tim2_ccmr1 = 0x6868;
    *tim2_ccmr2 = 0x6868;
    *tim2_ccer = 0x1111;
    
    // Set all motors to neutral
    pwm_motors_neutral();
    
    // Start timers
    *tim1_cr1 = 0x01;
    *tim2_cr1 = 0x01;
    
    motors_enabled = true;
    g_peripheral_status.pwm = PERIPH_STATUS_OK;
    return 0;
}

int pwm_set_motor(motor_id_t motor, uint16_t pulse_us) {
    if (motor >= NUM_MOTORS) {
        return -1;
    }
    
    // Clamp to valid range
    if (pulse_us < PWM_MIN_US) pulse_us = PWM_MIN_US;
    if (pulse_us > PWM_MAX_US) pulse_us = PWM_MAX_US;
    
    motor_pwm[motor] = pulse_us;
    
    if (!motors_enabled) {
        return 0;  // Don't update hardware if disabled
    }
    
    // Update appropriate timer channel
    volatile uint32_t* ccr;
    if (motor < 4) {
        // TIM1 channels 1-4
        ccr = (volatile uint32_t*)(TIM1_BASE + TIM_CCR1 + (motor * 4));
    } else {
        // TIM2 channels 1-4
        ccr = (volatile uint32_t*)(TIM2_BASE + TIM_CCR1 + ((motor - 4) * 4));
    }
    
    *ccr = pulse_us;
    return 0;
}

void pwm_motors_neutral(void) {
    for (int i = 0; i < NUM_MOTORS; i++) {
        pwm_set_motor(i, PWM_NEUTRAL_US);
    }
}

void pwm_motors_min(void) {
    for (int i = 0; i < NUM_MOTORS; i++) {
        pwm_set_motor(i, PWM_MIN_US);
    }
}

uint16_t pwm_get_motor(motor_id_t motor) {
    if (motor >= NUM_MOTORS) {
        return 0;
    }
    return motor_pwm[motor];
}

void pwm_get_all_motors(uint16_t* pwm_values) {
    for (int i = 0; i < NUM_MOTORS; i++) {
        pwm_values[i] = motor_pwm[i];
    }
}

void pwm_enable_motors(bool enable) {
    motors_enabled = enable;
    if (!enable) {
        pwm_motors_neutral();
    }
}
```

## Data Models

### Peripheral Status Structure

The `peripheral_status_t` structure tracks the initialization and runtime status of all hardware peripherals. This enables graceful degradation when components fail.

```c
typedef struct {
    // Status enums for each peripheral
    peripheral_status_enum_t gpio;
    peripheral_status_enum_t uart;
    peripheral_status_enum_t usb;
    peripheral_status_enum_t spi;
    peripheral_status_enum_t i2c;
    peripheral_status_enum_t pwm;
    peripheral_status_enum_t imu;
    peripheral_status_enum_t barometer;
    peripheral_status_enum_t timer;
    
    // Error counters
    uint32_t gpio_error_count;
    uint32_t uart_error_count;
    uint32_t usb_error_count;
    uint32_t spi_error_count;
    uint32_t i2c_error_count;
    uint32_t pwm_error_count;
    uint32_t imu_error_count;
    uint32_t barometer_error_count;
    
    // Last successful operation timestamps
    uint32_t gpio_last_ok;
    uint32_t uart_last_ok;
    uint32_t usb_last_ok;
    uint32_t spi_last_ok;
    uint32_t i2c_last_ok;
    uint32_t pwm_last_ok;
    uint32_t imu_last_ok;
    uint32_t barometer_last_ok;
} peripheral_status_t;
```

### Sensor Data Structures

Sensor data remains in assembly-accessible memory regions:

```c
// In assembly .bss section
extern int32_t accel_x, accel_y, accel_z;  // Raw accelerometer (scaled to float)
extern int32_t gyro_x, gyro_y, gyro_z;     // Raw gyroscope (scaled to float)

// In assembly .data section
extern float roll, pitch, yaw;              // Attitude estimates (radians)
extern float velocity_x, velocity_y, velocity_z;  // Velocity estimates (m/s)
```

### Motor Control Data

```c
// PWM values for 8 motors (microseconds)
static uint16_t motor_pwm[8];

// Motor enable state
static bool motors_enabled;
```

## Calling Conventions Between C and Assembly

### ARM EABI Calling Convention

The firmware uses the ARM Embedded ABI (EABI) calling convention:

**Register Usage:**
- `r0-r3`: Argument passing and return values
- `r4-r11`: Callee-saved (must be preserved)
- `r12 (ip)`: Intra-procedure-call scratch register
- `r13 (sp)`: Stack pointer (must be preserved)
- `r14 (lr)`: Link register (return address)
- `r15 (pc)`: Program counter

**Floating Point:**
- `s0-s15`: Argument passing and return values (not preserved)
- `s16-s31`: Callee-saved (must be preserved)
- `d0-d7`: Double-precision argument passing
- `d8-d15`: Callee-saved doubles

**Stack Alignment:**
- Stack must be 8-byte aligned at public interfaces
- 4-byte alignment acceptable within functions

### C to Assembly Interface

#### Declaring Assembly Functions in C Headers

```c
// include/assembly_interfaces.h

#ifndef ASSEMBLY_INTERFACES_H
#define ASSEMBLY_INTERFACES_H

#include <stdint.h>

// USB driver functions (usb.s)
extern int usb_init(void);
extern int usb_send_string(const char* str);
extern int usb_send_data(const uint8_t* data, uint32_t length);
extern int usb_is_ready(void);

// SPI driver functions (spi.s)
extern int spi_init(void);
extern uint8_t spi_transfer(uint8_t data);
extern void spi_cs_low(void);
extern void spi_cs_high(void);

// I2C driver functions (i2c.s)
extern int i2c_init(void);
extern int i2c_write(uint8_t addr, const uint8_t* data, uint32_t length);
extern int i2c_read(uint8_t addr, uint8_t* data, uint32_t length);

// Sensor driver functions (mpu6000.s, ms5611.s)
extern int mpu6000_init(void);
extern void mpu6000_read_all(void);
extern int ms5611_init(void);
extern void ms5611_read(void);

// Sensor fusion functions (sensors.s, sensor_fusion.s)
extern void read_sensors(void);
extern void update_attitude(void);
extern void update_velocity(void);

// Madgwick filter (madgwick.s)
extern void madgwick_init(void);
extern void madgwick_update(float gx, float gy, float gz,
                            float ax, float ay, float az,
                            float dt);

// System functions (system.s)
extern void system_init(void);
extern uint32_t get_system_clock(void);

// Accessor functions for assembly data
extern void get_attitude(float* roll, float* pitch, float* yaw);
extern void get_velocity(float* vx, float* vy, float* vz);
extern void get_motor_pwm(uint16_t* pwm_values);
extern uint8_t is_armed(void);
extern uint8_t get_flight_mode(void);

#endif // ASSEMBLY_INTERFACES_H
```

### Assembly to C Interface

Assembly code can call C functions directly. The C compiler handles the calling convention automatically.

#### Example: Calling C from Assembly

```assembly
.syntax unified
.cpu cortex-m4
.thumb

.section .text
.global some_assembly_function
.type some_assembly_function, %function
some_assembly_function:
    push {r4, lr}
    
    // Call C function: int gpio_init(void)
    bl gpio_init
    
    // Check return value in r0
    cmp r0, #0
    bne init_failed
    
    // Call C function with parameters: void log_string(const char* str)
    ldr r0, =success_msg
    bl log_string
    
    pop {r4, pc}

init_failed:
    ldr r0, =fail_msg
    bl log_string
    pop {r4, pc}

.section .rodata
success_msg: .asciz "GPIO initialized\r\n"
fail_msg:    .asciz "GPIO init failed\r\n"
```


### Main Loop Implementation (C Migration)

#### Header: `include/main.h`

```c
#ifndef MAIN_H
#define MAIN_H

#include <stdint.h>

/**
 * Main firmware entry point
 * 
 * Performs complete initialization sequence with error handling,
 * then enters the main control loop running at 100Hz.
 * 
 * @return Never returns (infinite loop)
 */
int main(void);

/**
 * Perform complete system initialization
 * 
 * Initializes all peripherals in sequence with watchdog kicks
 * and error handling. Sets peripheral status flags appropriately.
 * 
 * @return 0 on success, -1 if critical peripherals failed
 */
int system_initialize(void);

/**
 * Emergency stop - disarm and zero all motors
 * 
 * Called on critical errors or hard faults
 */
void emergency_stop(void);

#endif // MAIN_H
```

#### Implementation: `src/main.c`

```c
#include "main.h"
#include "watchdog.h"
#include "gpio.h"
#include "uart.h"
#include "timer.h"
#include "pwm.h"
#include "debug_log.h"
#include "peripheral_status.h"
#include "assembly_interfaces.h"
#include "control.h"
#include "safety.h"
#include "poaslink.h"
#include "calibration.h"

// Loop counters
static uint32_t loop_counter = 0;
static uint32_t sensor_counter = 0;
static uint32_t control_counter = 0;
static uint32_t telemetry_counter = 0;
static uint32_t heartbeat_counter = 0;

int system_initialize(void) {
    int result;
    
    // Kick watchdog immediately (bootloader may have started it)
    watchdog_kick();
    
    log_string("\r\n=== POASLink Flight Controller v2.0 ===\r\n");
    log_string("Starting initialization sequence...\r\n");
    
    // 1. GPIO - LEDs and basic I/O
    log_string("Initializing GPIO...\r\n");
    watchdog_kick();
    result = gpio_init();
    if (result != 0) {
        g_peripheral_status.gpio = PERIPH_STATUS_FAILED;
        log_error("GPIO initialization failed!");
    } else {
        gpio_set_led(LED_RED, true);  // Red LED = boot in progress
    }
    
    // 2. UART - Debug logging
    log_string("Initializing UART...\r\n");
    watchdog_kick();
    result = uart_init();
    if (result != 0) {
        g_peripheral_status.uart = PERIPH_STATUS_FAILED;
        // Can't log via UART if it failed
    } else {
        log_string("UART initialized successfully\r\n");
    }
    
    // 3. Timer - System timing
    log_string("Initializing Timer...\r\n");
    watchdog_kick();
    result = timer_init();
    if (result != 0) {
        g_peripheral_status.timer = PERIPH_STATUS_FAILED;
        log_error("Timer initialization failed!");
    }
    
    // 4. USB - Computer communication
    log_string("Initializing USB...\r\n");
    watchdog_kick();
    result = usb_init();
    if (result != 0) {
        g_peripheral_status.usb = PERIPH_STATUS_FAILED;
        log_error("USB initialization failed!");
    } else {
        // Wait for USB enumeration (up to 500ms)
        log_string("Waiting for USB enumeration...\r\n");
        uint32_t start_time = get_uptime_ms();
        while (!usb_is_ready() && (get_uptime_ms() - start_time) < 500) {
            watchdog_kick();
            delay_ms(10);
        }
        
        if (usb_is_ready()) {
            g_peripheral_status.usb = PERIPH_STATUS_OK;
            log_string("USB enumerated successfully\r\n");
        } else {
            g_peripheral_status.usb = PERIPH_STATUS_DEGRADED;
            log_warn("USB enumeration timeout - continuing anyway");
        }
    }
    watchdog_kick();
    
    // 5. SPI - IMU communication
    log_string("Initializing SPI...\r\n");
    watchdog_kick();
    result = spi_init();
    if (result != 0) {
        g_peripheral_status.spi = PERIPH_STATUS_FAILED;
        log_error("SPI initialization failed!");
    }
    
    // 6. I2C - Barometer communication
    log_string("Initializing I2C...\r\n");
    watchdog_kick();
    result = i2c_init();
    if (result != 0) {
        g_peripheral_status.i2c = PERIPH_STATUS_FAILED;
        log_error("I2C initialization failed!");
    }
    
    // 7. PWM - Motor control
    log_string("Initializing PWM...\r\n");
    watchdog_kick();
    result = pwm_init();
    if (result != 0) {
        g_peripheral_status.pwm = PERIPH_STATUS_FAILED;
        log_error("PWM initialization failed!");
    } else {
        pwm_motors_neutral();  // Ensure motors at neutral
    }
    
    // 8. IMU (MPU6000) - Critical sensor
    log_string("Initializing IMU (MPU6000)...\r\n");
    watchdog_kick();
    result = mpu6000_init();
    if (result != 0) {
        g_peripheral_status.imu = PERIPH_STATUS_FAILED;
        g_peripheral_status.imu_error_count++;
        log_error("IMU initialization failed - continuing without IMU");
        log_error("Sensor fusion and attitude control will be unavailable");
    } else {
        g_peripheral_status.imu = PERIPH_STATUS_OK;
        log_string("IMU initialized successfully\r\n");
    }
    watchdog_kick();
    
    // 9. Barometer (MS5611) - Depth sensor
    log_string("Initializing Barometer (MS5611)...\r\n");
    watchdog_kick();
    result = ms5611_init();
    if (result != 0) {
        g_peripheral_status.barometer = PERIPH_STATUS_FAILED;
        g_peripheral_status.barometer_error_count++;
        log_error("Barometer initialization failed - continuing without depth sensor");
    } else {
        g_peripheral_status.barometer = PERIPH_STATUS_OK;
        log_string("Barometer initialized successfully\r\n");
    }
    watchdog_kick();
    
    // 10. Madgwick Filter - Sensor fusion
    if (is_peripheral_available(g_peripheral_status.imu)) {
        log_string("Initializing Madgwick filter...\r\n");
        madgwick_init();
    }
    watchdog_kick();
    
    // 11. Sensor Calibration
    if (is_peripheral_available(g_peripheral_status.imu)) {
        log_string("Starting sensor calibration...\r\n");
        log_string("Keep vehicle stationary!\r\n");
        
        result = calibrate_gyro();
        if (result != 0) {
            log_warn("Gyro calibration failed");
        }
        watchdog_kick();
        
        result = calibrate_accel();
        if (result != 0) {
            log_warn("Accelerometer calibration failed");
        }
        watchdog_kick();
        
        log_string("Calibration complete\r\n");
    } else {
        log_warn("Skipping calibration - IMU unavailable");
    }
    
    // 12. Control System
    log_string("Initializing control system...\r\n");
    watchdog_kick();
    result = control_init();
    if (result != 0) {
        log_error("Control system initialization failed!");
    }
    
    // 13. POASLink Protocol
    log_string("Initializing POASLink protocol...\r\n");
    watchdog_kick();
    result = poaslink_init();
    if (result != 0) {
        log_error("POASLink initialization failed!");
    }
    
    // 14. Watchdog - Must be last!
    log_string("Starting watchdog (15 second timeout)...\r\n");
    result = watchdog_init();
    if (result != 0) {
        log_error("Watchdog initialization failed!");
        return -1;  // Critical failure
    }
    
    // Initialization complete
    log_string("Initialization complete! Ready to fly.\r\n");
    log_peripheral_status();
    
    // Update LED status
    gpio_set_led(LED_RED, false);
    gpio_set_led(LED_GREEN, true);
    
    return 0;
}

void emergency_stop(void) {
    // Disarm system
    control_disarm();
    
    // Set all motors to neutral
    if (is_peripheral_available(g_peripheral_status.pwm)) {
        pwm_motors_neutral();
    }
    
    // Set LED pattern: Red ON, others OFF
    if (is_peripheral_available(g_peripheral_status.gpio)) {
        gpio_set_led_pattern(false, false, true);
    }
    
    // Log emergency stop
    log_error("EMERGENCY STOP ACTIVATED");
}

int main(void) {
    // Perform system initialization
    int init_result = system_initialize();
    
    if (init_result != 0) {
        log_error("Critical initialization failure - entering safe mode");
        
        // Enter safe mode: blink red LED rapidly
        while (1) {
            watchdog_kick();
            if (is_peripheral_available(g_peripheral_status.gpio)) {
                gpio_toggle_led(LED_RED);
            }
            delay_ms(100);
        }
    }
    
    log_string("Entering main loop...\r\n");
    
    // Main control loop (100Hz)
    while (1) {
        // CRITICAL: Kick watchdog first!
        watchdog_kick();
        
        // Increment loop counter
        loop_counter++;
        
        // 1. COMMUNICATION (every loop)
        // Process incoming POASLink commands from USB
        if (is_peripheral_available(g_peripheral_status.usb)) {
            poaslink_update();
        }
        
        // 2. SENSOR READING (every loop = 100Hz)
        sensor_counter++;
        if (is_peripheral_available(g_peripheral_status.imu) ||
            is_peripheral_available(g_peripheral_status.barometer)) {
            read_sensors();  // Assembly function
        }
        
        // 3. CONTROL LOOP (every loop = 100Hz)
        control_counter++;
        control_loop();  // C function
        
        // 4. SAFETY CHECKS (every loop)
        safety_check();  // C function
        
        // 5. MOTOR UPDATES (every loop)
        if (is_peripheral_available(g_peripheral_status.pwm)) {
            update_thrusters();  // Assembly function
        }
        
        // 6. TELEMETRY (10Hz = every 10 loops)
        if ((loop_counter % 10) == 0) {
            telemetry_counter++;
            if (is_peripheral_available(g_peripheral_status.usb)) {
                poaslink_send_attitude();
                poaslink_send_depth();
            }
        }
        
        // 7. HEARTBEAT (1Hz = every 100 loops)
        if ((loop_counter % 100) == 0) {
            heartbeat_counter++;
            if (is_peripheral_available(g_peripheral_status.usb)) {
                poaslink_send_heartbeat();
            }
            
            // Toggle green LED to show alive
            if (is_peripheral_available(g_peripheral_status.gpio)) {
                gpio_toggle_led(LED_GREEN);
            }
        }
        
        // 8. DEBUG LOGGING (5Hz = every 20 loops)
        if ((loop_counter % 20) == 0) {
            log_sensors();
            log_motors();
            log_status();
        }
        
        // 9. TIMING - Wait for next cycle
        wait_control_tick();  // Blocks until next 10ms period
    }
    
    return 0;  // Never reached
}

// Interrupt handlers
void HardFault_Handler(void) {
    emergency_stop();
    
    log_error("HARD FAULT - System halted");
    
    // Infinite loop with watchdog kicks and LED blink
    while (1) {
        watchdog_kick();
        if (is_peripheral_available(g_peripheral_status.gpio)) {
            gpio_toggle_led(LED_RED);
        }
        delay_ms(200);
    }
}

void SysTick_Handler(void) {
    // Kick watchdog in interrupt
    watchdog_kick();
}
```

## Algorithms and Pseudocode

### 1. Initialization Sequence Algorithm

```
ALGORITHM: system_initialize()
INPUT: None
OUTPUT: 0 on success, -1 on critical failure

BEGIN
    // Immediate watchdog kick
    watchdog_kick()
    
    // Initialize each peripheral with error handling
    FOR EACH peripheral IN [GPIO, UART, Timer, USB, SPI, I2C, PWM, IMU, Barometer]:
        log("Initializing {peripheral}...")
        watchdog_kick()
        
        result ← peripheral.init()
        
        IF result != SUCCESS THEN
            peripheral_status[peripheral] ← FAILED
            error_count[peripheral] ← error_count[peripheral] + 1
            log_error("{peripheral} initialization failed")
            
            IF peripheral IS_CRITICAL THEN
                RETURN -1
            END IF
            
            // Continue with next peripheral
            CONTINUE
        ELSE
            peripheral_status[peripheral] ← OK
            log("{peripheral} initialized successfully")
        END IF
        
        // Special handling for USB enumeration
        IF peripheral == USB THEN
            start_time ← get_uptime_ms()
            WHILE NOT usb_is_ready() AND (get_uptime_ms() - start_time) < 500:
                watchdog_kick()
                delay_ms(10)
            END WHILE
            
            IF NOT usb_is_ready() THEN
                peripheral_status[USB] ← DEGRADED
                log_warn("USB enumeration timeout")
            END IF
        END IF
    END FOR
    
    // Sensor calibration (only if IMU available)
    IF peripheral_status[IMU] == OK THEN
        watchdog_kick()
        calibrate_gyro()
        watchdog_kick()
        calibrate_accel()
        watchdog_kick()
    END IF
    
    // Initialize watchdog last
    watchdog_kick()
    result ← watchdog_init()
    IF result != SUCCESS THEN
        RETURN -1  // Critical failure
    END IF
    
    // Update LED status
    gpio_set_led(RED, OFF)
    gpio_set_led(GREEN, ON)
    
    RETURN 0
END
```

### 2. Watchdog Management Algorithm

```
ALGORITHM: watchdog_init()
INPUT: None
OUTPUT: 0 on success, -1 on timeout

BEGIN
    timeout_counter ← 100000
    
    // Enable write access to watchdog registers
    IWDG_KR ← IWDG_KEY_WRITE
    
    // Configure prescaler for 256 divider
    IWDG_PR ← 6
    
    // Configure reload value for 15 seconds
    // LSI ≈ 32kHz, after /256 = 125Hz
    // 15 seconds × 125Hz = 1875 counts
    IWDG_RLR ← 1875
    
    // Wait for registers to update
    WHILE IWDG_SR != 0 AND timeout_counter > 0:
        timeout_counter ← timeout_counter - 1
    END WHILE
    
    IF timeout_counter == 0 THEN
        RETURN -1  // Timeout error
    END IF
    
    // Reload counter
    IWDG_KR ← IWDG_KEY_RELOAD
    
    // Start watchdog
    IWDG_KR ← IWDG_KEY_ENABLE
    
    RETURN 0
END

ALGORITHM: watchdog_kick()
INPUT: None
OUTPUT: None

BEGIN
    IWDG_KR ← IWDG_KEY_RELOAD
END
```

### 3. USB Enumeration Wait Algorithm

```
ALGORITHM: wait_for_usb_enumeration()
INPUT: timeout_ms (maximum wait time in milliseconds)
OUTPUT: true if enumerated, false if timeout

BEGIN
    start_time ← get_uptime_ms()
    
    WHILE NOT usb_is_ready():
        current_time ← get_uptime_ms()
        elapsed ← current_time - start_time
        
        IF elapsed >= timeout_ms THEN
            RETURN false  // Timeout
        END IF
        
        // Kick watchdog during wait
        watchdog_kick()
        
        // Small delay to avoid busy-waiting
        delay_ms(10)
    END WHILE
    
    RETURN true  // Successfully enumerated
END
```

### 4. Peripheral Status Check Algorithm

```
ALGORITHM: is_peripheral_available(status)
INPUT: peripheral_status_enum_t status
OUTPUT: true if peripheral can be used, false otherwise

BEGIN
    IF status == OK OR status == DEGRADED THEN
        RETURN true
    ELSE
        RETURN false
    END IF
END
```

### 5. Error Recovery Algorithm

```
ALGORITHM: handle_peripheral_error(peripheral, error_code)
INPUT: peripheral identifier, error code
OUTPUT: None

BEGIN
    // Update status
    peripheral_status[peripheral] ← FAILED
    error_count[peripheral] ← error_count[peripheral] + 1
    
    // Log error
    log_error("{peripheral} error: {error_code}")
    
    // Attempt recovery based on peripheral type
    SWITCH peripheral:
        CASE IMU:
            // Disable sensor fusion
            disable_attitude_estimation()
            log_warn("Operating without attitude control")
            
        CASE BAROMETER:
            // Disable depth control
            disable_depth_control()
            log_warn("Operating without depth control")
            
        CASE USB:
            // Fall back to UART only
            log_warn("USB unavailable - using UART only")
            
        CASE PWM:
            // Critical - enter safe mode
            emergency_stop()
            log_error("PWM failure - EMERGENCY STOP")
            
        DEFAULT:
            log_warn("Continuing with degraded functionality")
    END SWITCH
    
    // Update last error timestamp
    last_error_time[peripheral] ← get_uptime_ms()
END
```

### 6. Main Loop Timing Algorithm

```
ALGORITHM: main_control_loop()
INPUT: None
OUTPUT: Never returns

BEGIN
    loop_counter ← 0
    
    LOOP FOREVER:
        // CRITICAL: Kick watchdog first
        watchdog_kick()
        
        loop_counter ← loop_counter + 1
        
        // Communication (every loop = 100Hz)
        IF usb_available THEN
            poaslink_update()
        END IF
        
        // Sensor reading (every loop = 100Hz)
        IF imu_available OR barometer_available THEN
            read_sensors()
        END IF
        
        // Control loop (every loop = 100Hz)
        control_loop()
        safety_check()
        
        IF pwm_available THEN
            update_thrusters()
        END IF
        
        // Telemetry (10Hz = every 10 loops)
        IF (loop_counter MOD 10) == 0 THEN
            IF usb_available THEN
                poaslink_send_attitude()
                poaslink_send_depth()
            END IF
        END IF
        
        // Heartbeat (1Hz = every 100 loops)
        IF (loop_counter MOD 100) == 0 THEN
            IF usb_available THEN
                poaslink_send_heartbeat()
            END IF
            gpio_toggle_led(GREEN)
        END IF
        
        // Debug logging (5Hz = every 20 loops)
        IF (loop_counter MOD 20) == 0 THEN
            log_sensors()
            log_motors()
            log_status()
        END IF
        
        // Wait for next 10ms tick
        wait_control_tick()
    END LOOP
END
```

## Error Handling

### Error Handling Strategy

The firmware implements a multi-layered error handling approach:

1. **Initialization Errors**: Non-critical peripherals can fail without preventing boot
2. **Runtime Errors**: Detected and logged, with graceful degradation
3. **Critical Errors**: Trigger emergency stop and safe mode
4. **Watchdog Protection**: Prevents system lockup

### Error Categories

```c
typedef enum {
    ERROR_NONE = 0,
    ERROR_TIMEOUT,
    ERROR_INVALID_PARAM,
    ERROR_HARDWARE_FAULT,
    ERROR_COMMUNICATION,
    ERROR_SENSOR_FAULT,
    ERROR_CALIBRATION_FAILED
} error_code_t;
```

### Error Handling Patterns

#### Pattern 1: Initialization Error Handling

```c
int peripheral_init(void) {
    peripheral_status.peripheral = PERIPH_STATUS_INITIALIZING;
    
    // Attempt initialization
    int result = hardware_init();
    
    if (result != 0) {
        peripheral_status.peripheral = PERIPH_STATUS_FAILED;
        peripheral_status.peripheral_error_count++;
        log_error("Peripheral initialization failed: %d", result);
        return -1;
    }
    
    peripheral_status.peripheral = PERIPH_STATUS_OK;
    peripheral_status.peripheral_last_ok = get_uptime_ms();
    return 0;
}
```

#### Pattern 2: Runtime Error Handling

```c
int peripheral_operation(void) {
    // Check if peripheral is available
    if (!is_peripheral_available(g_peripheral_status.peripheral)) {
        return -1;  // Silently fail if unavailable
    }
    
    // Attempt operation with timeout
    uint32_t timeout = 1000;
    while (!operation_complete() && timeout > 0) {
        timeout--;
    }
    
    if (timeout == 0) {
        g_peripheral_status.peripheral_error_count++;
        log_warn("Peripheral operation timeout");
        return -1;
    }
    
    g_peripheral_status.peripheral_last_ok = get_uptime_ms();
    return 0;
}
```

#### Pattern 3: Critical Error Handling

```c
void critical_error_handler(const char* message) {
    // Immediate emergency stop
    emergency_stop();
    
    // Log error
    log_error("CRITICAL ERROR: %s", message);
    
    // Enter safe mode
    while (1) {
        watchdog_kick();
        gpio_toggle_led(LED_RED);
        delay_ms(200);
    }
}
```


## Build System Changes

### Makefile Modifications

The build system must support compiling both C and assembly files, linking them together, and maintaining bootloader compatibility.

#### Updated Makefile Structure

```makefile
# Toolchain
CC = arm-none-eabi-gcc
AS = arm-none-eabi-as
LD = arm-none-eabi-ld
OBJCOPY = arm-none-eabi-objcopy
SIZE = arm-none-eabi-size

# Target
TARGET = firmware

# Directories
SRC_DIR = src
INC_DIR = include
BUILD_DIR = build
LINKER_DIR = linker

# Compiler flags for C
CFLAGS = -mcpu=cortex-m4 \
         -mthumb \
         -mfloat-abi=hard \
         -mfpu=fpv4-sp-d16 \
         -O2 \
         -Wall \
         -Wextra \
         -ffunction-sections \
         -fdata-sections \
         -I$(INC_DIR) \
         -DSTM32F427xx

# Assembler flags
ASFLAGS = -mcpu=cortex-m4 \
          -mthumb \
          -mfloat-abi=hard \
          -mfpu=fpv4-sp-d16

# Linker flags
LDFLAGS = -T$(LINKER_DIR)/stm32f427.ld \
          -Wl,--gc-sections \
          -Wl,-Map=$(BUILD_DIR)/$(TARGET).map \
          --specs=nosys.specs

# C source files (migrated from assembly)
C_SOURCES = \
    $(SRC_DIR)/main.c \
    $(SRC_DIR)/watchdog.c \
    $(SRC_DIR)/gpio.c \
    $(SRC_DIR)/uart.c \
    $(SRC_DIR)/timer.c \
    $(SRC_DIR)/pwm.c \
    $(SRC_DIR)/debug_log.c \
    $(SRC_DIR)/peripheral_status.c \
    $(SRC_DIR)/control.c \
    $(SRC_DIR)/pid.c \
    $(SRC_DIR)/safety.c \
    $(SRC_DIR)/calibration.c \
    $(SRC_DIR)/poaslink.c \
    $(SRC_DIR)/crc16.c

# Assembly source files (performance-critical)
ASM_SOURCES = \
    $(SRC_DIR)/startup.s \
    $(SRC_DIR)/system.s \
    $(SRC_DIR)/usb.s \
    $(SRC_DIR)/usb_descriptors.s \
    $(SRC_DIR)/spi.s \
    $(SRC_DIR)/i2c.s \
    $(SRC_DIR)/mpu6000.s \
    $(SRC_DIR)/ms5611.s \
    $(SRC_DIR)/sensors.s \
    $(SRC_DIR)/sensor_fusion.s \
    $(SRC_DIR)/madgwick.s

# Object files
C_OBJECTS = $(C_SOURCES:$(SRC_DIR)/%.c=$(BUILD_DIR)/%.o)
ASM_OBJECTS = $(ASM_SOURCES:$(SRC_DIR)/%.s=$(BUILD_DIR)/%.o)
OBJECTS = $(C_OBJECTS) $(ASM_OBJECTS)

# Default target
all: $(BUILD_DIR)/$(TARGET).bin size

# Create build directory
$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

# Compile C files
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c | $(BUILD_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

# Assemble assembly files
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.s | $(BUILD_DIR)
	$(AS) $(ASFLAGS) $< -o $@

# Link
$(BUILD_DIR)/$(TARGET).elf: $(OBJECTS)
	$(CC) $(CFLAGS) $(LDFLAGS) $(OBJECTS) -o $@

# Create binary
$(BUILD_DIR)/$(TARGET).bin: $(BUILD_DIR)/$(TARGET).elf
	$(OBJCOPY) -O binary $< $@

# Check size
size: $(BUILD_DIR)/$(TARGET).elf
	@echo "=== Firmware Size ==="
	$(SIZE) $<
	@echo ""
	@echo "Checking flash usage..."
	@FLASH_SIZE=$$($(SIZE) $< | tail -1 | awk '{print $$1}'); \
	MAX_FLASH=$$((2048 * 1024 - 16384)); \
	echo "Used: $$FLASH_SIZE bytes"; \
	echo "Available: $$MAX_FLASH bytes (after bootloader)"; \
	if [ $$FLASH_SIZE -gt $$MAX_FLASH ]; then \
		echo "ERROR: Firmware too large!"; \
		exit 1; \
	else \
		echo "OK: Firmware fits in flash"; \
	fi

# Clean
clean:
	rm -rf $(BUILD_DIR)

# Flash to target
flash: $(BUILD_DIR)/$(TARGET).bin
	st-flash write $< 0x08004000

.PHONY: all clean flash size
```

### Linker Script Considerations

The linker script must preserve the firmware descriptor at offset 0x19C and maintain bootloader compatibility:

```ld
/* linker/stm32f427.ld */

MEMORY
{
    /* Bootloader region: 0x08000000 - 0x08004000 (16KB) */
    FLASH (rx) : ORIGIN = 0x08004000, LENGTH = 2032K
    RAM (rwx)  : ORIGIN = 0x20000000, LENGTH = 192K
    CCRAM (rw) : ORIGIN = 0x10000000, LENGTH = 64K
}

SECTIONS
{
    /* Vector table at start of application flash */
    .isr_vector :
    {
        . = ALIGN(4);
        KEEP(*(.isr_vector))
        . = ALIGN(4);
    } > FLASH
    
    /* Firmware descriptor at offset 0x19C from application start */
    .firmware_descriptor 0x0800419C :
    {
        KEEP(*(.firmware_descriptor))
    } > FLASH
    
    /* Program code */
    .text :
    {
        . = ALIGN(4);
        *(.text)
        *(.text*)
        *(.rodata)
        *(.rodata*)
        . = ALIGN(4);
    } > FLASH
    
    /* Initialized data */
    .data :
    {
        . = ALIGN(4);
        _sdata = .;
        *(.data)
        *(.data*)
        . = ALIGN(4);
        _edata = .;
    } > RAM AT> FLASH
    
    /* Uninitialized data */
    .bss :
    {
        . = ALIGN(4);
        _sbss = .;
        *(.bss)
        *(.bss*)
        *(COMMON)
        . = ALIGN(4);
        _ebss = .;
    } > RAM
    
    /* Stack */
    ._stack :
    {
        . = ALIGN(8);
        . = . + 16K;
        _estack = .;
    } > RAM
}
```

### Header File Organization

```
include/
├── stm32f427.h          # STM32 register definitions (converted from .inc)
├── peripheral_status.h  # Peripheral status tracking
├── watchdog.h           # Watchdog management
├── gpio.h               # GPIO control
├── uart.h               # UART communication
├── timer.h              # Timer management
├── pwm.h                # PWM motor control
├── debug_log.h          # Debug logging
├── control.h            # Control algorithms
├── pid.h                # PID controllers
├── safety.h             # Safety checks
├── calibration.h        # Sensor calibration
├── poaslink.h           # POASLink protocol
├── crc16.h              # CRC calculation
├── assembly_interfaces.h # Assembly function declarations
└── main.h               # Main loop
```

### Memory Layout

```
Flash Memory Layout (2MB total):
┌─────────────────────────────────────┐ 0x08000000
│                                     │
│  PX4 Bootloader (16KB)              │
│                                     │
├─────────────────────────────────────┤ 0x08004000
│  Vector Table                       │
│  (startup.s)                        │
├─────────────────────────────────────┤ 0x0800419C
│  Firmware Descriptor                │
│  (required by bootloader)           │
├─────────────────────────────────────┤
│                                     │
│  Application Code                   │
│  (.text section)                    │
│  - C code                           │
│  - Assembly code                    │
│                                     │
├─────────────────────────────────────┤
│  Read-only Data                     │
│  (.rodata section)                  │
│  - String constants                 │
│  - Lookup tables                    │
│                                     │
└─────────────────────────────────────┘ 0x08200000

RAM Memory Layout (192KB):
┌─────────────────────────────────────┐ 0x20000000
│  Initialized Data                   │
│  (.data section)                    │
│  - Global variables                 │
│  - Static variables                 │
├─────────────────────────────────────┤
│  Uninitialized Data                 │
│  (.bss section)                     │
│  - Zero-initialized globals         │
├─────────────────────────────────────┤
│  Heap (if needed)                   │
│                                     │
├─────────────────────────────────────┤
│  Stack (16KB)                       │
│  (grows downward)                   │
└─────────────────────────────────────┘ 0x20030000

CCRAM (64KB) - Optional for time-critical data:
┌─────────────────────────────────────┐ 0x10000000
│  Sensor data buffers                │
│  Control loop variables             │
│  (fast access, no DMA)              │
└─────────────────────────────────────┘ 0x10010000
```

## Testing Strategy

### Dual Testing Approach

The firmware requires both unit testing and property-based testing for comprehensive validation:

**Unit Tests:**
- Specific examples and edge cases
- Integration points between C and assembly
- Error conditions and recovery
- Hardware abstraction layer functionality

**Property-Based Tests:**
- Universal properties across all inputs
- Initialization sequence correctness
- Error handling consistency
- Peripheral status tracking
- Watchdog timing requirements

### Property-Based Testing Configuration

**Library Selection:** Use **Theft** for C property-based testing
- Lightweight, designed for embedded systems
- Supports custom generators
- Configurable iteration counts
- Good integration with existing test frameworks

**Test Configuration:**
- Minimum 100 iterations per property test
- Each test tagged with design document property reference
- Tag format: `/* Feature: firmware-stability-and-c-migration, Property N: <text> */`

**Example Property Test Structure:**

```c
#include "theft.h"
#include "peripheral_status.h"

/* Feature: firmware-stability-and-c-migration, Property 1: Peripheral status tracking */
enum theft_trial_res prop_peripheral_status_tracking(struct theft* t, void* arg1) {
    peripheral_status_t* status = (peripheral_status_t*)arg1;
    
    // Property: After setting a peripheral to FAILED, is_peripheral_available returns false
    status->gpio = PERIPH_STATUS_FAILED;
    if (is_peripheral_available(status->gpio)) {
        return THEFT_TRIAL_FAIL;
    }
    
    // Property: After setting to OK, is_peripheral_available returns true
    status->gpio = PERIPH_STATUS_OK;
    if (!is_peripheral_available(status->gpio)) {
        return THEFT_TRIAL_FAIL;
    }
    
    return THEFT_TRIAL_PASS;
}

struct theft_run_config config = {
    .name = "peripheral_status_tracking",
    .prop1 = prop_peripheral_status_tracking,
    .type_info = { &peripheral_status_type_info },
    .trials = 100
};
```

### Unit Test Examples

```c
// Test watchdog initialization
void test_watchdog_init(void) {
    int result = watchdog_init();
    assert(result == 0);
    
    // Verify prescaler is set correctly
    assert(IWDG_PR == 6);
    
    // Verify reload value for 15 seconds
    assert(IWDG_RLR == 1875);
}

// Test GPIO LED control
void test_gpio_led_control(void) {
    gpio_init();
    
    // Test setting LED on
    gpio_set_led(LED_RED, true);
    assert(gpio_get_led(LED_RED) == true);
    
    // Test setting LED off
    gpio_set_led(LED_RED, false);
    assert(gpio_get_led(LED_RED) == false);
}

// Test peripheral status after initialization failure
void test_peripheral_failure_handling(void) {
    // Simulate IMU initialization failure
    g_peripheral_status.imu = PERIPH_STATUS_FAILED;
    
    // Verify system continues initialization
    int result = system_initialize();
    assert(result == 0);  // Should succeed despite IMU failure
    
    // Verify IMU is marked as unavailable
    assert(!is_peripheral_available(g_peripheral_status.imu));
}
```

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system—essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

After analyzing the acceptance criteria, I've identified the following testable properties. Note that many requirements relate to code organization (C migration) rather than functional behavior, so they are not included as properties.

### Property 1: Watchdog Kick After Each Peripheral Initialization

*For any* peripheral initialization function that completes (successfully or with failure), the watchdog must be kicked immediately after that initialization completes.

**Validates: Requirements 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 1.10, 1.11, 1.12**

### Property 2: IMU Failure Sets Status Flag

*For any* IMU initialization that fails, the peripheral status structure must have the IMU status set to PERIPH_STATUS_FAILED and the error counter incremented.

**Validates: Requirements 2.1**

### Property 3: IMU Failure Continues Initialization

*For any* IMU initialization failure, the initialization sequence must continue and attempt to initialize all subsequent peripherals (barometer, calibration, etc.).

**Validates: Requirements 2.4, 2.8**

### Property 4: IMU Unavailable Skips Sensor Operations

*For any* sensor reading request when the IMU status is PERIPH_STATUS_FAILED, the sensor fusion and attitude estimation functions must not be called, and the function must return an error status.

**Validates: Requirements 2.5, 2.6, 2.7**

### Property 5: USB Enumeration Timeout Continues Boot

*For any* USB initialization where enumeration does not complete within 500ms, the system must set USB status to PERIPH_STATUS_DEGRADED and continue the initialization sequence.

**Validates: Requirements 3.4, 3.5, 3.6**

### Property 6: Peripheral Failure Logging and Continuation

*For any* peripheral initialization that fails, the system must log an error message (if UART or USB available), set the corresponding peripheral status flag to PERIPH_STATUS_FAILED, and continue initializing remaining peripherals.

**Validates: Requirements 4.1, 4.2, 4.3**

### Property 7: Peripheral Status Structure Consistency

*For any* peripheral, after initialization completes, the peripheral_status structure must accurately reflect the initialization result (OK for success, FAILED for failure), and the is_peripheral_available() function must return the correct availability based on that status.

**Validates: Requirements 4.4, 4.11**

### Property 8: Individual Peripheral Failure Flags

*For any* specific peripheral (GPIO, UART, SPI, I2C, PWM, Barometer) that fails initialization, the corresponding status flag must be set to PERIPH_STATUS_FAILED and initialization must continue.

**Validates: Requirements 4.5, 4.6, 4.7, 4.8, 4.9, 4.10**

### Property 9: CRC16 Calculation Equivalence

*For any* input data buffer, the C implementation of CRC16 must produce identical output to the original assembly implementation.

**Validates: Requirements 17.3**

### Property 10: POASLink Protocol Compatibility

*For any* valid POASLink protocol message, the C implementation must parse and respond identically to the original assembly implementation.

**Validates: Requirements 16.3, 16.4**

### Property 11: Interrupt Watchdog Kicks

*For any* interrupt service routine that executes for more than 1 second, the watchdog must be kicked within that ISR to prevent system reset.

**Validates: Requirements 22.5**

### Property 12: Functional Equivalence - Sensor Reading

*For any* sensor reading operation, the refactored firmware must produce sensor values within acceptable tolerance of the original assembly firmware.

**Validates: Requirements 23.6**

### Property 13: Functional Equivalence - Motor Control

*For any* motor command, the refactored firmware must produce identical PWM output values to the original assembly firmware.

**Validates: Requirements 23.5**

### Property 14: Functional Equivalence - USB Communication

*For any* USB command message, the refactored firmware must produce an identical response to the original assembly firmware.

**Validates: Requirements 23.3**

### Property 15: Functional Equivalence - UART Communication

*For any* UART command message, the refactored firmware must produce an identical response to the original assembly firmware.

**Validates: Requirements 23.4**

### Property 16: PWM Value Clamping

*For any* motor PWM set operation with a value outside the valid range (1000-2000μs), the actual PWM output must be clamped to the nearest valid boundary.

**Validates: Requirements 10.5**

### Property 17: Logging Handles Unavailable Channels

*For any* log message when UART or USB is unavailable (status FAILED), the logging function must not block or crash, and must attempt to send via any available channel.

**Validates: Requirements 14.4**


## Implementation Guidance

### Migration Order

The migration should proceed in the following order to minimize risk:

1. **Phase 1: Infrastructure (Week 1)**
   - Create header files for all assembly interfaces
   - Set up build system for mixed C/assembly compilation
   - Implement peripheral_status.c
   - Verify build system produces working binary

2. **Phase 2: Core Services (Week 2)**
   - Migrate watchdog.c
   - Migrate gpio.c
   - Migrate timer.c
   - Migrate debug_log.c
   - Test each component individually

3. **Phase 3: Communication (Week 3)**
   - Migrate uart.c
   - Migrate pwm.c
   - Test communication paths

4. **Phase 4: Application Logic (Week 4)**
   - Migrate crc16.c
   - Migrate poaslink.c
   - Migrate calibration.c
   - Test protocol handling

5. **Phase 5: Control System (Week 5)**
   - Migrate pid.c
   - Migrate control.c
   - Migrate safety.c
   - Test control loops

6. **Phase 6: Main Loop (Week 6)**
   - Migrate main.c
   - Integrate all components
   - Full system testing

7. **Phase 7: Validation (Week 7)**
   - Functional equivalence testing
   - Property-based testing
   - Hardware-in-the-loop testing
   - Performance validation

### Critical Implementation Notes

#### 1. Watchdog Timing

The 15-second watchdog timeout provides adequate margin for initialization:
- Typical initialization: ~2-3 seconds
- With sensor calibration: ~5-7 seconds
- Safety margin: 2x minimum required time

Watchdog kicks must occur:
- Before initialization starts
- After each peripheral initialization
- In the main loop (every 10ms)
- In long-running ISRs

#### 2. Peripheral Initialization Order

The order is critical for dependencies:
1. GPIO (needed for LED status indicators)
2. UART (needed for early debug logging)
3. Timer (needed for delays and timing)
4. USB (can take time to enumerate)
5. SPI (needed for IMU)
6. I2C (needed for barometer)
7. PWM (motors must be neutral before arming)
8. IMU (sensor data source)
9. Barometer (depth sensor)
10. Calibration (requires sensors)
11. Watchdog (must be last!)

#### 3. Error Recovery Strategies

**Non-Critical Peripheral Failures:**
- Log error
- Set status flag
- Continue initialization
- Operate with degraded functionality

**Critical Peripheral Failures:**
- Watchdog: Cannot continue (system would reset)
- PWM: Enter safe mode (cannot control motors)
- Timer: Cannot maintain loop timing

**Sensor Failures:**
- IMU: Disable attitude control, manual mode only
- Barometer: Disable depth control, manual depth only

#### 4. C/Assembly Interface Best Practices

**Calling Assembly from C:**
```c
// Declare in header with extern
extern int assembly_function(int param);

// Call normally
int result = assembly_function(42);
```

**Calling C from Assembly:**
```assembly
.extern c_function

// Call with parameters in r0-r3
mov r0, #42
bl c_function
// Result in r0
```

**Accessing Assembly Data from C:**
```c
// Declare external variables
extern int32_t accel_x;
extern float roll;

// Access normally
int32_t ax = accel_x;
float r = roll;
```

**Accessing C Data from Assembly:**
```assembly
.extern g_peripheral_status

ldr r0, =g_peripheral_status
ldr r1, [r0]  // Load first field
```

#### 5. Interrupt Safety

All interrupt handlers must:
- Be as short as possible
- Kick watchdog if execution > 1ms
- Not call blocking functions
- Use volatile for shared data

```c
void TIM7_IRQHandler(void) {
    // Clear interrupt flag
    TIM7->SR = 0;
    
    // Kick watchdog if needed
    watchdog_kick();
    
    // Minimal processing
    system_tick_ms++;
    
    // Set flag for main loop
    if ((system_tick_ms % 10) == 0) {
        control_tick_flag = true;
    }
}
```

#### 6. Memory Optimization

If binary size exceeds flash capacity:

**Optimization Level:**
- Try `-O2` first (good balance)
- Fall back to `-Os` if needed (size optimization)
- Avoid `-O3` (code size increase)

**Code Size Reduction Techniques:**
- Remove unused functions (`-ffunction-sections`, `-Wl,--gc-sections`)
- Reduce string constants
- Share common code paths
- Use function pointers for similar operations

**Size Monitoring:**
```bash
arm-none-eabi-size firmware.elf
# Check that text + data < 2031616 bytes (2MB - 16KB bootloader)
```

#### 7. Bootloader Compatibility

**Critical Requirements:**
- Vector table at 0x08004000
- Firmware descriptor at 0x0800419C
- Valid reset vector
- Proper stack pointer initialization

**Firmware Descriptor Structure:**
```c
typedef struct {
    uint32_t magic;           // 0x41504a46 ("FJPa")
    uint32_t board_id;        // Board identifier
    uint32_t board_revision;  // Board revision
    uint32_t fw_size;         // Firmware size in bytes
    uint32_t fw_crc;          // CRC32 of firmware
    uint8_t  reserved[8];     // Reserved for future use
} __attribute__((packed)) firmware_descriptor_t;

// Place in special section
__attribute__((section(".firmware_descriptor")))
const firmware_descriptor_t fw_descriptor = {
    .magic = 0x41504a46,
    .board_id = 9,  // Pixhawk 2.4.8
    .board_revision = 0,
    .fw_size = 0,   // Filled by build script
    .fw_crc = 0     // Filled by build script
};
```

#### 8. Testing Strategy

**Unit Tests (per component):**
```c
void test_watchdog_init(void);
void test_watchdog_kick(void);
void test_gpio_init(void);
void test_gpio_led_control(void);
void test_uart_send(void);
void test_uart_receive(void);
// ... etc
```

**Integration Tests:**
```c
void test_initialization_sequence(void);
void test_imu_failure_recovery(void);
void test_usb_enumeration_timeout(void);
void test_main_loop_timing(void);
```

**Property-Based Tests:**
```c
// Use Theft library
theft_run(&config_peripheral_status);
theft_run(&config_watchdog_timing);
theft_run(&config_error_handling);
theft_run(&config_functional_equivalence);
```

**Hardware-in-the-Loop Tests:**
- Boot sequence validation
- Sensor reading accuracy
- Motor control precision
- Communication protocol compliance
- Timing requirements
- Error recovery scenarios

### Debugging and Diagnostics

#### Debug Logging Levels

```c
// Use appropriate log level
log_debug("Detailed diagnostic info");     // Development only
log_info("Normal operational messages");   // Important events
log_warn("Recoverable issues");            // Degraded operation
log_error("Serious problems");             // Failures
```

#### Diagnostic Commands

Add diagnostic commands to POASLink protocol:
- `GET_PERIPHERAL_STATUS`: Query all peripheral states
- `GET_ERROR_COUNTS`: Query error counters
- `GET_UPTIME`: Query system uptime
- `GET_LOOP_STATS`: Query loop timing statistics

#### LED Status Indicators

```
Boot sequence:
- Red ON: Boot in progress
- Red + Green: Initialization
- Green ON: Normal operation
- Red blinking fast: Critical error
- Red blinking slow: Degraded mode
```

### Performance Considerations

#### Timing Requirements

**Main Loop:**
- Target: 100Hz (10ms period)
- Actual execution: ~2-3ms typical
- Margin: 7-8ms for variations

**Sensor Reading:**
- IMU read: ~500μs
- Barometer read: ~1ms
- Total: <2ms

**Control Loop:**
- PID calculations: ~100μs per axis
- Thruster mixing: ~50μs
- Total: <500μs

**Communication:**
- USB packet: ~100μs
- UART byte: ~87μs at 115200 baud
- Protocol parsing: ~200μs

#### Memory Usage

**Flash:**
- Assembly code: ~40KB
- C code (estimated): ~60KB
- Constants/strings: ~10KB
- Total: ~110KB (well within 2MB limit)

**RAM:**
- Stack: 16KB
- Global variables: ~8KB
- Sensor buffers: ~4KB
- Total: ~28KB (well within 192KB limit)

**CCRAM (optional):**
- Sensor data: 4KB
- Control variables: 2KB
- Fast access for time-critical data

### Migration Validation Checklist

Before considering migration complete, verify:

- [ ] All C files compile without warnings
- [ ] All assembly files assemble without errors
- [ ] Linker produces valid ELF file
- [ ] Binary size fits in flash
- [ ] Firmware descriptor at correct offset
- [ ] Vector table at correct address
- [ ] Bootloader can load firmware
- [ ] System boots successfully
- [ ] All peripherals initialize
- [ ] Watchdog operates correctly
- [ ] Main loop runs at 100Hz
- [ ] Sensors read correctly
- [ ] Motors respond to commands
- [ ] USB communication works
- [ ] UART communication works
- [ ] Error handling works
- [ ] IMU failure recovery works
- [ ] USB timeout recovery works
- [ ] All unit tests pass
- [ ] All property tests pass
- [ ] Functional equivalence verified
- [ ] Performance requirements met
- [ ] No memory leaks
- [ ] No stack overflows
- [ ] Hardware-in-the-loop tests pass

## Appendix A: Register Definitions

### Converting Assembly Include Files to C Headers

The `include/stm32f427.inc` file must be converted to C header format:

```c
// include/stm32f427.h

#ifndef STM32F427_H
#define STM32F427_H

#include <stdint.h>

// RCC - Reset and Clock Control
#define RCC_BASE            0x40023800
#define RCC_CR              (*(volatile uint32_t*)(RCC_BASE + 0x00))
#define RCC_PLLCFGR         (*(volatile uint32_t*)(RCC_BASE + 0x04))
#define RCC_CFGR            (*(volatile uint32_t*)(RCC_BASE + 0x08))
#define RCC_AHB1ENR         (*(volatile uint32_t*)(RCC_BASE + 0x30))
#define RCC_AHB2ENR         (*(volatile uint32_t*)(RCC_BASE + 0x34))
#define RCC_APB1ENR         (*(volatile uint32_t*)(RCC_BASE + 0x40))
#define RCC_APB2ENR         (*(volatile uint32_t*)(RCC_BASE + 0x44))

// GPIO
#define GPIOA_BASE          0x40020000
#define GPIOB_BASE          0x40020400
#define GPIOC_BASE          0x40020800
#define GPIOD_BASE          0x40020C00
#define GPIOE_BASE          0x40021000

// GPIO register structure
typedef struct {
    volatile uint32_t MODER;
    volatile uint32_t OTYPER;
    volatile uint32_t OSPEEDR;
    volatile uint32_t PUPDR;
    volatile uint32_t IDR;
    volatile uint32_t ODR;
    volatile uint32_t BSRR;
    volatile uint32_t LCKR;
    volatile uint32_t AFRL;
    volatile uint32_t AFRH;
} GPIO_TypeDef;

#define GPIOA ((GPIO_TypeDef*)GPIOA_BASE)
#define GPIOB ((GPIO_TypeDef*)GPIOB_BASE)
#define GPIOC ((GPIO_TypeDef*)GPIOC_BASE)
#define GPIOD ((GPIO_TypeDef*)GPIOD_BASE)
#define GPIOE ((GPIO_TypeDef*)GPIOE_BASE)

// USART
#define USART1_BASE         0x40011000

typedef struct {
    volatile uint32_t SR;
    volatile uint32_t DR;
    volatile uint32_t BRR;
    volatile uint32_t CR1;
    volatile uint32_t CR2;
    volatile uint32_t CR3;
    volatile uint32_t GTPR;
} USART_TypeDef;

#define USART1 ((USART_TypeDef*)USART1_BASE)

// I2C
#define I2C1_BASE           0x40005400
#define I2C2_BASE           0x40005800
#define I2C3_BASE           0x40005C00

// SPI
#define SPI1_BASE           0x40013000
#define SPI2_BASE           0x40003800
#define SPI3_BASE           0x40003C00

// TIM - Timers
#define TIM1_BASE           0x40010000
#define TIM2_BASE           0x40000000
#define TIM7_BASE           0x40001400

// IWDG - Independent Watchdog
#define IWDG_BASE           0x40003000

// NVIC - Nested Vectored Interrupt Controller
#define NVIC_ISER0          (*(volatile uint32_t*)0xE000E100)
#define NVIC_ISER1          (*(volatile uint32_t*)0xE000E104)
#define NVIC_ICER0          (*(volatile uint32_t*)0xE000E180)

// SCB - System Control Block
#define SCB_VTOR            (*(volatile uint32_t*)0xE000ED08)

// Flash Interface
#define FLASH_ACR           (*(volatile uint32_t*)0x40023C00)

#endif // STM32F427_H
```

## Appendix B: Example Migration - CRC16

This example shows the complete migration of CRC16 from assembly to C:

### Original Assembly (src/crc16.s)

```assembly
.syntax unified
.cpu cortex-m4
.thumb

.section .text.crc16_calculate
.global crc16_calculate
.type crc16_calculate, %function
crc16_calculate:
    /* r0 = data pointer, r1 = length */
    /* Returns: r0 = CRC16 value */
    push {r4-r6, lr}
    
    movw r2, #0xFFFF  /* Initial CRC value */
    
crc_loop:
    cmp r1, #0
    beq crc_done
    
    ldrb r3, [r0], #1  /* Load byte and increment */
    eor r2, r2, r3     /* XOR with CRC */
    
    mov r4, #8         /* 8 bits per byte */
bit_loop:
    lsr r5, r2, #1     /* Shift right */
    tst r2, #1         /* Test LSB */
    beq no_xor
    
    eor r5, r5, #0xA001  /* Polynomial */
    
no_xor:
    mov r2, r5
    subs r4, r4, #1
    bne bit_loop
    
    subs r1, r1, #1
    b crc_loop
    
crc_done:
    mov r0, r2
    pop {r4-r6, pc}
.size crc16_calculate, .-crc16_calculate
```

### Migrated C (src/crc16.c)

```c
#include "crc16.h"

uint16_t crc16_calculate(const uint8_t* data, size_t length) {
    uint16_t crc = 0xFFFF;
    
    for (size_t i = 0; i < length; i++) {
        crc ^= data[i];
        
        for (int bit = 0; bit < 8; bit++) {
            if (crc & 0x0001) {
                crc = (crc >> 1) ^ 0xA001;
            } else {
                crc = crc >> 1;
            }
        }
    }
    
    return crc;
}
```

### Header (include/crc16.h)

```c
#ifndef CRC16_H
#define CRC16_H

#include <stdint.h>
#include <stddef.h>

/**
 * Calculate CRC16 checksum (Modbus polynomial)
 * 
 * @param data Pointer to data buffer
 * @param length Number of bytes to process
 * @return CRC16 checksum value
 */
uint16_t crc16_calculate(const uint8_t* data, size_t length);

#endif // CRC16_H
```

### Property Test

```c
/* Feature: firmware-stability-and-c-migration, Property 9: CRC16 equivalence */
enum theft_trial_res prop_crc16_equivalence(struct theft* t, void* arg1) {
    uint8_t* data = (uint8_t*)arg1;
    size_t length = theft_random_bits(t, 10);  // 0-1023 bytes
    
    // Generate random data
    for (size_t i = 0; i < length; i++) {
        data[i] = theft_random_bits(t, 8);
    }
    
    // Calculate with C implementation
    uint16_t crc_c = crc16_calculate(data, length);
    
    // Calculate with assembly implementation (if still available for comparison)
    uint16_t crc_asm = crc16_calculate_asm(data, length);
    
    // Must produce identical results
    if (crc_c != crc_asm) {
        return THEFT_TRIAL_FAIL;
    }
    
    return THEFT_TRIAL_PASS;
}
```

## Summary

This low-level design provides comprehensive implementation guidance for migrating the STM32F427 flight controller firmware from assembly to a mixed C/assembly architecture. The design maintains performance-critical code in assembly while improving maintainability through C migration of control logic and peripheral management.

Key design elements:
- Detailed function signatures for all C components
- Peripheral status tracking for graceful degradation
- Extended watchdog timeout with strategic kick points
- Clear C/assembly interface boundaries
- Comprehensive error handling
- Build system supporting mixed-language compilation
- Property-based testing strategy
- Bootloader compatibility preservation

The migration follows a phased approach with validation at each step, ensuring functional equivalence while improving code maintainability and stability.

