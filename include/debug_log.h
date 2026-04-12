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
