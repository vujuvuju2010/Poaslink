#include "debug_log.h"
#include "peripheral_status.h"
#include "assembly_interfaces.h"
#include "timer.h"
#include "uart.h"
#include "pwm.h"
#include <stdio.h>
#include <string.h>

// Wrapper functions for assembly USB functions
int usb_send_string(const char* str) {
    extern int usb_send(const uint8_t* data, uint32_t length);
    return usb_send((const uint8_t*)str, strlen(str));
}

int usb_is_ready(void) {
    extern int usb_is_connected(void);
    return usb_is_connected();
}

// Stubs for functions not yet migrated
uint8_t is_armed(void) {
    return 0;  // Not armed
}

uint8_t get_flight_mode(void) {
    return 0;  // Default mode
}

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
    
    // Format message without level prefix for debug
    vsnprintf(log_buffer, sizeof(log_buffer) - 3, format, args);
    va_end(args);
    
    // Add newline
    strcat(log_buffer, "\r\n");
    
    // Send to log
    log_string(log_buffer);
}

void log_info(const char* format, ...) {
    va_list args;
    
    // Add level prefix
    strcpy(log_buffer, level_strings[LOG_LEVEL_INFO]);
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

void log_warn(const char* format, ...) {
    va_list args;
    
    // Add level prefix
    strcpy(log_buffer, level_strings[LOG_LEVEL_WARN]);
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

void log_error(const char* format, ...) {
    va_list args;
    
    // Add level prefix
    strcpy(log_buffer, level_strings[LOG_LEVEL_ERROR]);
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

void log_motors(void) {
    if (is_peripheral_available(g_peripheral_status.pwm)) {
        uint16_t pwm[8];
        pwm_get_all_motors(pwm);
        log_debug("Motors: [%d %d %d %d %d %d %d %d]", 
                  pwm[0], pwm[1], pwm[2], pwm[3],
                  pwm[4], pwm[5], pwm[6], pwm[7]);
    }
}

void log_status(void) {
    log_debug("Armed: %s, Mode: %d, Uptime: %lu ms",
              is_armed() ? "YES" : "NO",
              get_flight_mode(),
              get_uptime_ms());
}
