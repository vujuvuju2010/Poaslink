#include "pwm.h"
#include "stm32f427.h"
#include <stddef.h>

/* Timer register offsets */
#define TIM_CR1     0x00
#define TIM_CCMR1   0x18
#define TIM_CCMR2   0x1C
#define TIM_CCER    0x20
#define TIM_PSC     0x28
#define TIM_ARR     0x2C
#define TIM_CCR1    0x34
#define TIM_CCR2    0x38
#define TIM_CCR3    0x3C
#define TIM_CCR4    0x40
#define TIM_BDTR    0x44

/* GPIO alternate function for timers */
#define GPIO_AF1_TIM1_TIM2  0x01

/* Motor PWM values storage (in microseconds) */
static uint16_t motor_pwm[8] = {
    PWM_NEUTRAL_US, PWM_NEUTRAL_US, PWM_NEUTRAL_US, PWM_NEUTRAL_US,
    PWM_NEUTRAL_US, PWM_NEUTRAL_US, PWM_NEUTRAL_US, PWM_NEUTRAL_US
};

/* Motor enable flag */
static uint8_t motors_enabled = 0;

int pwm_init(void) {
    volatile uint32_t* rcc_apb1enr = (volatile uint32_t*)(RCC_BASE + RCC_APB1ENR);
    volatile uint32_t* rcc_apb2enr = (volatile uint32_t*)(RCC_BASE + RCC_APB2ENR);
    uint32_t temp;
    
    /* Enable TIM1 and TIM2 clocks */
    *rcc_apb2enr |= (1 << 0);  /* TIM1EN */
    *rcc_apb1enr |= (1 << 0);  /* TIM2EN */
    
    /* Configure GPIO pins for TIM1 (motors 0-3) */
    /* PE9, PE11, PE13, PE14 */
    volatile uint32_t* gpioe_moder = (volatile uint32_t*)(GPIOE_BASE + GPIO_MODER);
    volatile uint32_t* gpioe_afrh = (volatile uint32_t*)(GPIOE_BASE + GPIO_AFRH);
    volatile uint32_t* gpioe_ospeedr = (volatile uint32_t*)(GPIOE_BASE + GPIO_OSPEEDR);
    
    /* Set alternate function mode for PE9, PE11, PE13, PE14 */
    temp = *gpioe_moder;
    temp &= ~((0x3 << 18) | (0x3 << 22) | (0x3 << 26) | (0x3 << 28));
    temp |= (0x2 << 18) | (0x2 << 22) | (0x2 << 26) | (0x2 << 28);
    *gpioe_moder = temp;
    
    /* Set AF1 (TIM1) for PE9, PE11, PE13, PE14 */
    temp = *gpioe_afrh;
    temp &= ~((0xF << 4) | (0xF << 12) | (0xF << 20) | (0xF << 24));
    temp |= (GPIO_AF1_TIM1_TIM2 << 4) | (GPIO_AF1_TIM1_TIM2 << 12) | 
            (GPIO_AF1_TIM1_TIM2 << 20) | (GPIO_AF1_TIM1_TIM2 << 24);
    *gpioe_afrh = temp;
    
    /* Set high speed */
    *gpioe_ospeedr |= (0x3 << 18) | (0x3 << 22) | (0x3 << 26) | (0x3 << 28);
    
    /* Configure GPIO pins for TIM2 (motors 4-7) */
    /* PA0, PA1, PA2, PA3 */
    volatile uint32_t* gpioa_moder = (volatile uint32_t*)(GPIOA_BASE + GPIO_MODER);
    volatile uint32_t* gpioa_afrl = (volatile uint32_t*)(GPIOA_BASE + GPIO_AFRL);
    volatile uint32_t* gpioa_ospeedr = (volatile uint32_t*)(GPIOA_BASE + GPIO_OSPEEDR);
    
    /* Set alternate function mode for PA0-3 */
    temp = *gpioa_moder;
    temp &= ~0xFF;
    temp |= 0xAA;  /* Alternate function for all 4 pins */
    *gpioa_moder = temp;
    
    /* Set AF1 (TIM2) for PA0-3 */
    temp = *gpioa_afrl;
    temp &= ~0xFFFF;
    temp |= 0x1111;
    *gpioa_afrl = temp;
    
    /* Set high speed */
    *gpioa_ospeedr |= 0xFF;
    
    /* Initialize TIM1 for 50Hz PWM (motors 0-3) */
    volatile uint32_t* tim1_psc = (volatile uint32_t*)(TIM1_BASE + TIM_PSC);
    volatile uint32_t* tim1_arr = (volatile uint32_t*)(TIM1_BASE + TIM_ARR);
    volatile uint32_t* tim1_ccr1 = (volatile uint32_t*)(TIM1_BASE + TIM_CCR1);
    volatile uint32_t* tim1_ccr2 = (volatile uint32_t*)(TIM1_BASE + TIM_CCR2);
    volatile uint32_t* tim1_ccr3 = (volatile uint32_t*)(TIM1_BASE + TIM_CCR3);
    volatile uint32_t* tim1_ccr4 = (volatile uint32_t*)(TIM1_BASE + TIM_CCR4);
    volatile uint32_t* tim1_ccmr1 = (volatile uint32_t*)(TIM1_BASE + TIM_CCMR1);
    volatile uint32_t* tim1_ccmr2 = (volatile uint32_t*)(TIM1_BASE + TIM_CCMR2);
    volatile uint32_t* tim1_ccer = (volatile uint32_t*)(TIM1_BASE + TIM_CCER);
    volatile uint32_t* tim1_bdtr = (volatile uint32_t*)(TIM1_BASE + TIM_BDTR);
    volatile uint32_t* tim1_cr1 = (volatile uint32_t*)(TIM1_BASE + TIM_CR1);
    
    /* Prescaler: 168MHz / 84 = 2MHz (0.5us per tick) */
    *tim1_psc = 83;
    
    /* ARR: 2MHz / 40000 = 50Hz (20ms period) */
    *tim1_arr = 39999;
    
    /* Set neutral position (1500us * 2 ticks/us = 3000) */
    *tim1_ccr1 = 3000;
    *tim1_ccr2 = 3000;
    *tim1_ccr3 = 3000;
    *tim1_ccr4 = 3000;
    
    /* Configure PWM mode 1 for all channels */
    /* OC1M=110 (PWM mode 1), OC1PE=1 (preload enable) */
    *tim1_ccmr1 = 0x6868;  /* CH1 and CH2 */
    *tim1_ccmr2 = 0x6868;  /* CH3 and CH4 */
    
    /* Enable outputs for all channels */
    *tim1_ccer = 0x1111;  /* CC1E, CC2E, CC3E, CC4E */
    
    /* Main output enable (TIM1 specific) */
    *tim1_bdtr |= (1 << 15);  /* MOE */
    
    /* Enable counter */
    *tim1_cr1 = 0x01;  /* CEN */
    
    /* Initialize TIM2 for 50Hz PWM (motors 4-7) */
    volatile uint32_t* tim2_psc = (volatile uint32_t*)(TIM2_BASE + TIM_PSC);
    volatile uint32_t* tim2_arr = (volatile uint32_t*)(TIM2_BASE + TIM_ARR);
    volatile uint32_t* tim2_ccr1 = (volatile uint32_t*)(TIM2_BASE + TIM_CCR1);
    volatile uint32_t* tim2_ccr2 = (volatile uint32_t*)(TIM2_BASE + TIM_CCR2);
    volatile uint32_t* tim2_ccr3 = (volatile uint32_t*)(TIM2_BASE + TIM_CCR3);
    volatile uint32_t* tim2_ccr4 = (volatile uint32_t*)(TIM2_BASE + TIM_CCR4);
    volatile uint32_t* tim2_ccmr1 = (volatile uint32_t*)(TIM2_BASE + TIM_CCMR1);
    volatile uint32_t* tim2_ccmr2 = (volatile uint32_t*)(TIM2_BASE + TIM_CCMR2);
    volatile uint32_t* tim2_ccer = (volatile uint32_t*)(TIM2_BASE + TIM_CCER);
    volatile uint32_t* tim2_cr1 = (volatile uint32_t*)(TIM2_BASE + TIM_CR1);
    
    *tim2_psc = 83;
    *tim2_arr = 39999;
    *tim2_ccr1 = 3000;
    *tim2_ccr2 = 3000;
    *tim2_ccr3 = 3000;
    *tim2_ccr4 = 3000;
    *tim2_ccmr1 = 0x6868;
    *tim2_ccmr2 = 0x6868;
    *tim2_ccer = 0x1111;
    *tim2_cr1 = 0x01;
    
    motors_enabled = 0;
    
    return 0;
}

int pwm_set_motor(uint8_t motor, uint16_t pulse_us) {
    if (motor >= 8) {
        return -1;
    }
    
    /* Clamp to valid range */
    if (pulse_us < PWM_MIN_US) {
        pulse_us = PWM_MIN_US;
    }
    if (pulse_us > PWM_MAX_US) {
        pulse_us = PWM_MAX_US;
    }
    
    /* Store value */
    motor_pwm[motor] = pulse_us;
    
    /* Convert microseconds to timer ticks (2 ticks per us) */
    uint32_t ticks = pulse_us * 2;
    
    /* Select timer and channel */
    volatile uint32_t* ccr;
    if (motor < 4) {
        /* TIM1 for motors 0-3 */
        ccr = (volatile uint32_t*)(TIM1_BASE + TIM_CCR1 + (motor * 4));
    } else {
        /* TIM2 for motors 4-7 */
        ccr = (volatile uint32_t*)(TIM2_BASE + TIM_CCR1 + ((motor - 4) * 4));
    }
    
    *ccr = ticks;
    
    return 0;
}

uint16_t pwm_get_motor(uint8_t motor) {
    if (motor >= 8) {
        return 0;
    }
    return motor_pwm[motor];
}

void pwm_get_all_motors(uint16_t* values) {
    if (values == NULL) {
        return;
    }
    
    for (int i = 0; i < 8; i++) {
        values[i] = motor_pwm[i];
    }
}

void pwm_motors_neutral(void) {
    for (uint8_t i = 0; i < 8; i++) {
        pwm_set_motor(i, PWM_NEUTRAL_US);
    }
}

void pwm_motors_min(void) {
    for (uint8_t i = 0; i < 8; i++) {
        pwm_set_motor(i, PWM_MIN_US);
    }
}

void pwm_enable_motors(void) {
    motors_enabled = 1;
}

void pwm_disable_motors(void) {
    motors_enabled = 0;
    pwm_motors_min();
}

/* Wrapper for assembly code compatibility */
/* Called from control.s: set_thruster_pwm(motor, pulse_us) */
void set_thruster_pwm(uint8_t motor, uint16_t pulse_us) {
    pwm_set_motor(motor, pulse_us);
}
