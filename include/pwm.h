#ifndef PWM_H
#define PWM_H

#include <stdint.h>

/* PWM motor control for 8 thrusters */

/* PWM pulse width range (microseconds) */
#define PWM_MIN_US  1000
#define PWM_MAX_US  2000
#define PWM_NEUTRAL_US 1500

/**
 * Initialize PWM for 8 motor channels
 * Configures TIM1 (motors 0-3) and TIM2 (motors 4-7) for 50Hz PWM
 * All motors start at neutral (1500us)
 * 
 * Motor mapping:
 * - Motors 0-3: TIM1 CH1-4 on PE9, PE11, PE13, PE14
 * - Motors 4-7: TIM2 CH1-4 on PA0, PA1, PA2, PA3
 * 
 * @return 0 on success, -1 on failure
 */
int pwm_init(void);

/**
 * Set PWM pulse width for a specific motor
 * Value is automatically clamped to 1000-2000us range
 * 
 * @param motor Motor number (0-7)
 * @param pulse_us Pulse width in microseconds (1000-2000)
 * @return 0 on success, -1 on invalid motor number
 */
int pwm_set_motor(uint8_t motor, uint16_t pulse_us);

/**
 * Get current PWM pulse width for a motor
 * 
 * @param motor Motor number (0-7)
 * @return Pulse width in microseconds, or 0 on invalid motor
 */
uint16_t pwm_get_motor(uint8_t motor);

/**
 * Get all motor PWM values
 * 
 * @param values Array to store 8 motor values
 */
void pwm_get_all_motors(uint16_t* values);

/**
 * Set all motors to neutral position (1500us)
 */
void pwm_motors_neutral(void);

/**
 * Set all motors to minimum position (1000us)
 * Used for arming/disarming
 */
void pwm_motors_min(void);

/**
 * Enable motor outputs
 * Must be called after initialization to allow motor control
 */
void pwm_enable_motors(void);

/**
 * Disable motor outputs
 * Sets all motors to minimum for safety
 */
void pwm_disable_motors(void);

#endif // PWM_H
