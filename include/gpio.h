#ifndef GPIO_H
#define GPIO_H

#include <stdint.h>
#include <stdbool.h>
#include "stm32f427.h"

// LED pin definitions (Pixhawk 2.4.8)
#define LED_GREEN_PIN   1   // PB1
#define LED_BLUE_PIN    3   // PB3
#define LED_RED_PIN     11  // PB11 (also PE12 on some boards)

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
