#include "timer.h"
#include "peripheral_status.h"
#include "stm32f427.h"

// System tick counter (incremented by TIM7 interrupt)
static volatile uint32_t system_tick_ms = 0;
static volatile bool control_tick_flag = false;

int timer_init(void) {
    g_peripheral_status.timer = PERIPH_STATUS_INITIALIZING;
    
    // Enable TIM7 clock
    RCC_APB1ENR |= (1 << 5);  // TIM7EN
    
    // Configure TIM7 for 1kHz (1ms) tick
    // APB1 clock = 84MHz (assuming 168MHz system clock with APB1 prescaler /2)
    // Prescaler = 84000 - 1 (84MHz / 84000 = 1kHz)
    volatile uint32_t* tim7_psc = (volatile uint32_t*)(TIM7_BASE + TIM_PSC);
    volatile uint32_t* tim7_arr = (volatile uint32_t*)(TIM7_BASE + TIM_ARR);
    volatile uint32_t* tim7_cr1 = (volatile uint32_t*)(TIM7_BASE + TIM_CR1);
    volatile uint32_t* tim7_dier = (volatile uint32_t*)(TIM7_BASE + TIM_DIER);
    
    *tim7_psc = 84000 - 1;  // 1kHz tick rate
    *tim7_arr = 1 - 1;      // Interrupt every 1ms
    
    // Enable update interrupt
    *tim7_dier = 0x01;
    
    // Enable timer
    *tim7_cr1 = 0x01;
    
    // Enable TIM7 interrupt in NVIC (IRQ 55)
    NVIC_ISER1 = (1 << (55 - 32));
    
    g_peripheral_status.timer = PERIPH_STATUS_OK;
    return 0;
}

void delay_ms(uint32_t ms) {
    // Approximate delay using cycle counting
    // At 168MHz, ~42000 cycles per millisecond
    volatile uint32_t cycles = ms * 42000;
    while (cycles--) {
        __asm__ volatile ("nop");
    }
}

void delay_us(uint32_t us) {
    // Approximate delay: 168 cycles per microsecond
    volatile uint32_t cycles = us * 42;
    while (cycles--) {
        __asm__ volatile ("nop");
    }
}

uint32_t get_uptime_ms(void) {
    return system_tick_ms;
}

void wait_control_tick(void) {
    extern void watchdog_kick(void);
    while (!control_tick_flag) {
        watchdog_kick();  // Kick watchdog while waiting
        __asm__ volatile ("wfi");  // Wait for interrupt
    }
    control_tick_flag = false;
}

bool is_control_tick_ready(void) {
    if (control_tick_flag) {
        control_tick_flag = false;
        return true;
    }
    return false;
}

// TIM7 interrupt handler (called every 1ms)
void TIM7_IRQHandler(void) {
    volatile uint32_t* tim7_sr = (volatile uint32_t*)(TIM7_BASE + TIM_SR);
    
    // Clear update interrupt flag
    *tim7_sr = 0;
    
    // Increment system tick
    system_tick_ms++;
    
    // Set control tick flag every 10ms (100Hz)
    if ((system_tick_ms % CONTROL_LOOP_PERIOD_MS) == 0) {
        control_tick_flag = true;
    }
}
