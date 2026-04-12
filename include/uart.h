#ifndef UART_H
#define UART_H

#include <stdint.h>
#include <stddef.h>

/* UART initialization and communication functions */

/**
 * Initialize UART1 for telemetry communication
 * Configures PA9 (TX) and PA10 (RX) at 115200 baud, 8N1
 * 
 * @return 0 on success, -1 on failure
 */
int uart_init(void);

/**
 * Send a single byte via UART
 * Blocks until transmit buffer is ready
 * 
 * @param data Byte to send
 * @return 0 on success, -1 on timeout
 */
int uart_send_byte(uint8_t data);

/**
 * Send multiple bytes via UART
 * 
 * @param data Pointer to data buffer
 * @param length Number of bytes to send
 * @return Number of bytes sent, or -1 on error
 */
int uart_send(const uint8_t* data, uint32_t length);

/**
 * Send a null-terminated string via UART
 * 
 * @param str String to send
 * @return Number of bytes sent, or -1 on error
 */
int uart_send_string(const char* str);

/**
 * Receive a single byte from UART with timeout
 * 
 * @param data Pointer to store received byte
 * @param timeout_ms Timeout in milliseconds (0 = no timeout)
 * @return 0 on success, -1 on timeout or error
 */
int uart_receive_byte(uint8_t* data, uint32_t timeout_ms);

/**
 * Receive multiple bytes from UART with timeout
 * 
 * @param buffer Pointer to receive buffer
 * @param max_length Maximum number of bytes to receive
 * @param timeout_ms Timeout in milliseconds
 * @return Number of bytes received, or -1 on error
 */
int uart_receive(uint8_t* buffer, uint32_t max_length, uint32_t timeout_ms);

/**
 * Check if UART transmit buffer is ready
 * 
 * @return 1 if ready, 0 if not ready
 */
int uart_tx_ready(void);

/**
 * Check if UART has received data available
 * 
 * @return 1 if data available, 0 if not
 */
int uart_rx_available(void);

#endif // UART_H
