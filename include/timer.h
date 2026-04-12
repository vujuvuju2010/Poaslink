#ifndef TIMER_H
#define TIMER_H

#include <stdint.h>
#include <stdbool.h>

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
