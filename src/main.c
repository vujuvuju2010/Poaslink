/**
 * @file main.c
 * @brief Main initialization sequence and control loop — STM32F427 / Pixhawk 2.4.8
 *
 * HardFault_Handler is defined HERE (C) only.
 * The startup.s version must be removed or the .weak alias used so the
 * linker picks this one — having two strong definitions will error at link time.
 *
 * Assembly convention note (mpu6000_init):
 *   Assembly routines return non-zero on SUCCESS, zero on FAILURE.
 *   This is the opposite of standard C errno convention.
 *   All call sites that use assembly returns are tagged [ASM_CONV].
 */

#include "main.h"
#include "peripheral_status.h"
#include "watchdog.h"
#include "gpio.h"
#include "uart.h"
#include "timer.h"
#include "pwm.h"
#include "debug_log.h"
#include "calibration.h"
#include "poaslink.h"
#include "control.h"
#include "safety.h"
#include "assembly_interfaces.h"

#include <stdint.h>

/* --------------------------------------------------------------------------
 * Main loop counters
 * uint32_t wraps at ~4B iterations (49 days at 100 Hz).
 * Modulo ops still work correctly after wraparound — no action needed.
 * -------------------------------------------------------------------------- */
static uint32_t loop_counter           = 0u;
static uint32_t telemetry_counter      = 0u;
static uint32_t heartbeat_counter_local = 0u;

/* --------------------------------------------------------------------------
 * system_initialize
 * -------------------------------------------------------------------------- */
int system_initialize(void)
{
    int ret;

    /* Kick watchdog immediately — PX4 bootloader starts IWDG before handoff */
    watchdog_kick();

    /* ---- 1. GPIO ----------------------------------------- */
    ret = gpio_init();
    if (ret != 0) {
        g_peripheral_status.gpio = PERIPH_STATUS_FAILED;
        g_peripheral_status.gpio_error_count++;
        /* UART not up yet — can't log */
    }
    watchdog_kick();

    /* Boot progress: red on, others off */
    gpio_set_led(LED_RED,   true);
    gpio_set_led(LED_GREEN, false);
    gpio_set_led(LED_BLUE,  false);

    /* ---- 2. UART ----------------------------------------- */
    ret = uart_init();
    if (ret != 0) {
        g_peripheral_status.uart = PERIPH_STATUS_FAILED;
        g_peripheral_status.uart_error_count++;
        /* UART failed — USB may still work after step 3 */
    }
    watchdog_kick();

    log_string("\r\n=== POASLink Flight Controller v1.0 ===\r\n");

    /* ---- 3. USB ------------------------------------------ */
    log_string("Initializing USB...\r\n");
    ret = usb_init();
    if (ret != 0) {
        g_peripheral_status.usb = PERIPH_STATUS_FAILED;
        g_peripheral_status.usb_error_count++;
        log_error("USB initialization failed (%d)", ret);
    } else {
        uint32_t usb_wait_start = get_uptime_ms();
        while (!usb_is_ready()) {
            watchdog_kick();    /* kick inside wait loop — can block >1 s */
            if ((get_uptime_ms() - usb_wait_start) >= 500u) {
                g_peripheral_status.usb = PERIPH_STATUS_DEGRADED;
                log_warn("USB enumeration timeout - continuing without USB");
                break;
            }
        }
    }
    watchdog_kick();

    /* ---- 4. SPI ------------------------------------------ */
    log_string("Initializing SPI...\r\n");
    ret = spi_init();
    if (ret != 0) {
        g_peripheral_status.spi = PERIPH_STATUS_FAILED;
        g_peripheral_status.spi_error_count++;
        log_error("SPI initialization failed (%d)", ret);
    }
    watchdog_kick();

    /* ---- 5. I2C ------------------------------------------ */
    log_string("Initializing I2C...\r\n");
    ret = i2c_init();
    if (ret != 0) {
        g_peripheral_status.i2c = PERIPH_STATUS_FAILED;
        g_peripheral_status.i2c_error_count++;
        log_error("I2C initialization failed (%d)", ret);
    }
    watchdog_kick();

    /* ---- 6. PWM ------------------------------------------ */
    log_string("Initializing PWM...\r\n");
    ret = pwm_init();
    if (ret != 0) {
        g_peripheral_status.pwm = PERIPH_STATUS_FAILED;
        g_peripheral_status.pwm_error_count++;
        log_error("PWM initialization failed (%d)", ret);
    }
    watchdog_kick();

    /* ---- 7. IMU (MPU6000) -------------------------------- */
    log_string("Initializing IMU (MPU6000)...\r\n");
    ret = mpu6000_init();
    /* [ASM_CONV] non-zero = success, zero = failure */
    if (ret != 0) {
        g_peripheral_status.imu = PERIPH_STATUS_OK;
    } else {
        g_peripheral_status.imu = PERIPH_STATUS_FAILED;
        g_peripheral_status.imu_error_count++;
        log_error("IMU initialization failed - continuing in degraded mode");
    }
    watchdog_kick();

    /* ---- 8. Barometer (MS5611) --------------------------- */
    log_string("Initializing Barometer (MS5611)...\r\n");
    ret = ms5611_init();
    if (ret != 0) {
        g_peripheral_status.barometer = PERIPH_STATUS_FAILED;
        g_peripheral_status.barometer_error_count++;
        log_error("Barometer initialization failed (%d)", ret);
    }
    watchdog_kick();

    /* ---- 9. Sensor calibration (skip if IMU unavailable) - */
    if (is_peripheral_available(g_peripheral_status.imu)) {
        log_string("Starting sensor calibration...\r\n");
        calibrate_gyro();
        watchdog_kick();    /* calibration can be slow */
        calibrate_accel();
    } else {
        log_warn("Skipping calibration - IMU unavailable");
    }
    watchdog_kick();

    /* ---- 10. Control + Safety ---------------------------- */
    control_init();
    safety_init();

    /* ---- 11. POASLink ------------------------------------ */
    log_string("Initializing POASLink protocol...\r\n");
    poaslink_init();

    /* ---- 12. Timer (100 Hz control tick) ----------------- */
    log_string("Starting 100Hz control timer...\r\n");
    ret = timer_init();
    if (ret != 0) {
        g_peripheral_status.timer = PERIPH_STATUS_FAILED;
        log_error("Timer initialization failed (%d)", ret);
    }

    /* ---- 13. Watchdog (must be last — cannot be stopped) - */
    log_string("Starting watchdog (15s timeout)...\r\n");
    ret = watchdog_init();
    if (ret != 0) {
        /* SR poll timed out — hardware issue, log and continue.
         * Watchdog may or may not have started; treat as degraded. */
        log_error("Watchdog init poll timeout - system may be unstable");
    }

    /* Boot complete */
    gpio_set_led(LED_RED,   false);
    gpio_set_led(LED_GREEN, true);

    log_string("Initialization complete! Ready to fly.\r\n");
    log_peripheral_status();

    return 0;
}

/* --------------------------------------------------------------------------
 * emergency_stop
 * -------------------------------------------------------------------------- */
void emergency_stop(void)
{
    safety_disarm();
    pwm_motors_neutral();
    gpio_set_led(LED_RED,   true);
    gpio_set_led(LED_GREEN, false);
    log_string("EMERGENCY STOP\r\n");
}

/* --------------------------------------------------------------------------
 * Interrupt handlers
 *
 * HardFault_Handler is defined here (C, strong symbol).
 * Remove the HardFault_Handler definition from startup.s — keep only the
 *   .weak alias there so this one wins at link time.
 * -------------------------------------------------------------------------- */

/**
 * HardFault_Handler — emergency stop, then blink red forever.
 * Kicks watchdog in the loop to prevent secondary reset masking the fault.
 *
 * NOTE: delay_ms() must be safe to call from fault context (no RTOS, no
 * interrupts required).  If it spins on SysTick, and SysTick is broken,
 * replace with a bare busy-wait loop here.
 */
void HardFault_Handler(void)
{
    emergency_stop();

    while (1) {
        watchdog_kick();
        gpio_toggle_led(LED_RED);
        delay_ms(200u);
    }
}

/**
 * SysTick_Handler — increment uptime tick, kick watchdog.
 */
void SysTick_Handler(void)
{
    watchdog_kick();
}

/* --------------------------------------------------------------------------
 * main
 * -------------------------------------------------------------------------- */
int main(void)
{
 
    volatile uint32_t *odr = (uint32_t *)0x40021014;  /* GPIOE_ODR */
    for (int i = 0; i < 3; i++) {
        *odr |=  (1 << 12);
        for (volatile int d = 0; d < 500000; d++);
        *odr &= ~(1 << 12);
        for (volatile int d = 0; d < 500000; d++);
    system_initialize();

    log_string("Entering main loop...\r\n");

    while (1) {
        /* Watchdog first — always */
        watchdog_kick();
        loop_counter++;

        /* 1. Communication (100 Hz) */
        poaslink_update();

        /* 2. Sensor read (100 Hz) */
        if (is_peripheral_available(g_peripheral_status.imu) ||
            is_peripheral_available(g_peripheral_status.barometer)) {
            read_sensors();
        }

        /* 3. Control loop (100 Hz) */
        control_loop();

        /* 4. Safety checks (100 Hz) */
        safety_check();

        /* 5. Motor outputs (100 Hz) */
        update_thrusters();

        /* 6. Telemetry (10 Hz — every 10 loops) */
        if ((loop_counter % 10u) == 0u) {
            telemetry_counter++;
            poaslink_send_attitude();
            poaslink_send_depth();
        }

        /* 7. Heartbeat + LED toggle (1 Hz — every 100 loops) */
        if ((loop_counter % 100u) == 0u) {
            heartbeat_counter_local++;
            poaslink_send_heartbeat();
            gpio_toggle_led(LED_GREEN);
        }

        /* 8. Debug logging (5 Hz — every 20 loops) */
        if ((loop_counter % 20u) == 0u) {
            log_sensors();
            log_motors();
            log_status();
        }

        /* 9. Wait for next 10 ms control tick
         *    wait_control_tick() must not block longer than ~14 s or the
         *    watchdog will fire.  If it can block, add watchdog_kick() inside. */
        wait_control_tick();
    }
    }
    /* Never reached */
    return 0;
}