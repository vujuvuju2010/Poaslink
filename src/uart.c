#include "uart.h"
#include "stm32f427.h"
#include "timer.h"
#include <string.h>

/* USART1 register offsets */
#define USART_SR    0x00
#define USART_DR    0x04
#define USART_BRR   0x08
#define USART_CR1   0x0C

/* USART_SR flags */
#define USART_SR_TXE    (1 << 7)  /* Transmit data register empty */
#define USART_SR_RXNE   (1 << 5)  /* Read data register not empty */

/* USART_CR1 flags */
#define USART_CR1_UE    (1 << 13) /* USART enable */
#define USART_CR1_TE    (1 << 3)  /* Transmitter enable */
#define USART_CR1_RE    (1 << 2)  /* Receiver enable */

/* GPIO alternate function for USART1 */
#define GPIO_AF7_USART1 0x07

int uart_init(void) {
    volatile uint32_t* gpioa_moder = (volatile uint32_t*)(GPIOA_BASE + GPIO_MODER);
    volatile uint32_t* gpioa_afrh = (volatile uint32_t*)(GPIOA_BASE + GPIO_AFRH);
    volatile uint32_t* usart1_brr = (volatile uint32_t*)(USART1_BASE + USART_BRR);
    volatile uint32_t* usart1_cr1 = (volatile uint32_t*)(USART1_BASE + USART_CR1);
    
    uint32_t temp;
    
    /* Configure PA9 (TX) and PA10 (RX) as alternate function */
    temp = *gpioa_moder;
    temp &= ~(0xF << 18);  /* Clear PA9 and PA10 mode bits */
    temp |= (0xA << 18);   /* Set to alternate function mode (10b for each pin) */
    *gpioa_moder = temp;
    
    /* Set alternate function AF7 (USART1) for PA9 and PA10 */
    temp = *gpioa_afrh;
    temp &= ~(0xFF << 4);  /* Clear AF for PA9 and PA10 */
    temp |= (0x77 << 4);   /* Set AF7 for both pins */
    *gpioa_afrh = temp;
    
    /* Configure USART1 baud rate: 115200 baud
     * BRR = f_CK / baud_rate
     * f_CK = 168 MHz (APB2 clock)
     * BRR = 168000000 / 115200 = 1458 = 0x5B2
     */
    *usart1_brr = 0x5B2;
    
    /* Enable USART, transmitter, and receiver */
    *usart1_cr1 = USART_CR1_UE | USART_CR1_TE | USART_CR1_RE;
    
    return 0;
}

int uart_send_byte(uint8_t data) {
    volatile uint32_t* usart1_sr = (volatile uint32_t*)(USART1_BASE + USART_SR);
    volatile uint32_t* usart1_dr = (volatile uint32_t*)(USART1_BASE + USART_DR);
    
    /* Wait for transmit buffer to be empty */
    uint32_t timeout = 10000;  /* Approximately 1ms at 168MHz */
    while (!((*usart1_sr) & USART_SR_TXE)) {
        if (--timeout == 0) {
            return -1;  /* Timeout */
        }
    }
    
    /* Send data */
    *usart1_dr = data;
    
    return 0;
}

int uart_send(const uint8_t* data, uint32_t length) {
    if (data == NULL || length == 0) {
        return -1;
    }
    
    for (uint32_t i = 0; i < length; i++) {
        if (uart_send_byte(data[i]) != 0) {
            return -1;
        }
    }
    
    return (int)length;
}

int uart_send_string(const char* str) {
    if (str == NULL) {
        return -1;
    }
    
    size_t length = strlen(str);
    return uart_send((const uint8_t*)str, length);
}

int uart_receive_byte(uint8_t* data, uint32_t timeout_ms) {
    volatile uint32_t* usart1_sr = (volatile uint32_t*)(USART1_BASE + USART_SR);
    volatile uint32_t* usart1_dr = (volatile uint32_t*)(USART1_BASE + USART_DR);
    
    if (data == NULL) {
        return -1;
    }
    
    uint32_t start_time = get_uptime_ms();
    
    /* Wait for data to be available */
    while (!((*usart1_sr) & USART_SR_RXNE)) {
        if (timeout_ms > 0) {
            uint32_t elapsed = get_uptime_ms() - start_time;
            if (elapsed >= timeout_ms) {
                return -1;  /* Timeout */
            }
        }
    }
    
    /* Read data */
    *data = (uint8_t)(*usart1_dr);
    
    return 0;
}

int uart_receive(uint8_t* buffer, uint32_t max_length, uint32_t timeout_ms) {
    if (buffer == NULL || max_length == 0) {
        return -1;
    }
    
    uint32_t count = 0;
    uint32_t start_time = get_uptime_ms();
    
    while (count < max_length) {
        /* Check for timeout */
        if (timeout_ms > 0) {
            uint32_t elapsed = get_uptime_ms() - start_time;
            if (elapsed >= timeout_ms) {
                break;  /* Timeout - return what we have */
            }
        }
        
        /* Try to receive a byte with remaining timeout */
        uint32_t remaining_timeout = 0;
        if (timeout_ms > 0) {
            uint32_t elapsed = get_uptime_ms() - start_time;
            if (elapsed < timeout_ms) {
                remaining_timeout = timeout_ms - elapsed;
            }
        }
        
        if (uart_receive_byte(&buffer[count], remaining_timeout) == 0) {
            count++;
        } else {
            break;  /* Timeout or error */
        }
    }
    
    return (int)count;
}

int uart_tx_ready(void) {
    volatile uint32_t* usart1_sr = (volatile uint32_t*)(USART1_BASE + USART_SR);
    return ((*usart1_sr) & USART_SR_TXE) ? 1 : 0;
}

int uart_rx_available(void) {
    volatile uint32_t* usart1_sr = (volatile uint32_t*)(USART1_BASE + USART_SR);
    return ((*usart1_sr) & USART_SR_RXNE) ? 1 : 0;
}
