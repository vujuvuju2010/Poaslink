#include "gpio.h"
#include "peripheral_status.h"

int gpio_init(void) {
    g_peripheral_status.gpio = PERIPH_STATUS_INITIALIZING;
    
    // Configure LED pins on GPIOB
    uint32_t temp;
    
    // Set PB1, PB3, PB11 as outputs (mode = 01)
    temp = GPIOB->MODER;
    temp &= ~((0x3 << (LED_GREEN_PIN * 2)) | 
              (0x3 << (LED_BLUE_PIN * 2)) | 
              (0x3 << (LED_RED_PIN * 2)));
    temp |= ((0x1 << (LED_GREEN_PIN * 2)) | 
             (0x1 << (LED_BLUE_PIN * 2)) | 
             (0x1 << (LED_RED_PIN * 2)));
    GPIOB->MODER = temp;
    
    // Set output type to push-pull (clear bits = push-pull)
    temp = GPIOB->OTYPER;
    temp &= ~((1 << LED_GREEN_PIN) | (1 << LED_BLUE_PIN) | (1 << LED_RED_PIN));
    GPIOB->OTYPER = temp;
    
    // Set speed to high (11)
    temp = GPIOB->OSPEEDR;
    temp |= ((0x3 << (LED_GREEN_PIN * 2)) | 
             (0x3 << (LED_BLUE_PIN * 2)) | 
             (0x3 << (LED_RED_PIN * 2)));
    GPIOB->OSPEEDR = temp;
    
    // Initial state: Red LED ON (boot indicator), others OFF
    temp = GPIOB->ODR;
    temp |= (1 << LED_RED_PIN);
    temp &= ~((1 << LED_GREEN_PIN) | (1 << LED_BLUE_PIN));
    GPIOB->ODR = temp;
    
    g_peripheral_status.gpio = PERIPH_STATUS_OK;
    return 0;
}

void gpio_set_led(led_t led, bool state) {
    uint32_t temp = GPIOB->ODR;
    
    if (state) {
        temp |= (1 << led);
    } else {
        temp &= ~(1 << led);
    }
    
    GPIOB->ODR = temp;
}

void gpio_toggle_led(led_t led) {
    GPIOB->ODR ^= (1 << led);
}

bool gpio_get_led(led_t led) {
    return (GPIOB->ODR & (1 << led)) != 0;
}

void gpio_set_led_pattern(bool green, bool blue, bool red) {
    uint32_t temp = GPIOB->ODR;
    
    // Clear all LED bits
    temp &= ~((1 << LED_GREEN_PIN) | (1 << LED_BLUE_PIN) | (1 << LED_RED_PIN));
    
    // Set requested LEDs
    if (green) temp |= (1 << LED_GREEN_PIN);
    if (blue)  temp |= (1 << LED_BLUE_PIN);
    if (red)   temp |= (1 << LED_RED_PIN);
    
    GPIOB->ODR = temp;
}
