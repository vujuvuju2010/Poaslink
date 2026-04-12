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
