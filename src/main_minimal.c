/**
 * Minimal test firmware - just blink LED
 */

#include <stdint.h>

#define RCC_AHB1ENR  (*(volatile uint32_t*)0x40023830)
#define GPIOE_MODER  (*(volatile uint32_t*)0x40021000)
#define GPIOE_ODR    (*(volatile uint32_t*)0x40021014)
#define IWDG_KR      (*(volatile uint32_t*)0x40003000)

void delay_ms(uint32_t ms) {
    for (uint32_t i = 0; i < ms * 8000; i++) {
        __asm__ volatile ("nop");
    }
}

int main(void) {
    // Kick watchdog
    IWDG_KR = 0xAAAA;
    
    // Enable GPIOE clock
    RCC_AHB1ENR |= (1 << 4);
    
    // Configure PE12 as output (red LED)
    GPIOE_MODER &= ~(3 << 24);
    GPIOE_MODER |= (1 << 24);
    
    // Blink forever
    while (1) {
        IWDG_KR = 0xAAAA;  // Kick watchdog
        GPIOE_ODR |= (1 << 12);   // LED on
        delay_ms(500);
        
        IWDG_KR = 0xAAAA;  // Kick watchdog
        GPIOE_ODR &= ~(1 << 12);  // LED off
        delay_ms(500);
    }
    
    return 0;
}
