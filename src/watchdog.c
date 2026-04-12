/**
 * @file watchdog.c
 * @brief IWDG driver for STM32F427 (Pixhawk 2.4.8)
 *
 * LSI ≈ 32 kHz (RC, ±10% drift — do not use for timing)
 * Prescaler /256 → ~125 Hz tick
 * Reload 1875 → ~15 s timeout
 */

#include "watchdog.h"
#include <stdint.h>

/* --------------------------------------------------------------------------
 * Register poll helpers
 * -------------------------------------------------------------------------- */

/** Wait for PVU (bit 0) to clear before writing IWDG_PR */
static int wait_pvu_clear(void)
{
    uint32_t timeout = 100000u;
    while ((IWDG_SR & 0x1u) && (timeout > 0u))
        timeout--;
    return (timeout == 0u) ? -1 : 0;
}

/** Wait for RVU (bit 1) to clear before writing IWDG_RLR */
static int wait_rvu_clear(void)
{
    uint32_t timeout = 100000u;
    while ((IWDG_SR & 0x2u) && (timeout > 0u))
        timeout--;
    return (timeout == 0u) ? -1 : 0;
}

/* --------------------------------------------------------------------------
 * Public API
 * -------------------------------------------------------------------------- */

int watchdog_init(void)
{
    /* Unlock PR and RLR registers */
    IWDG_KR = IWDG_KEY_WRITE;

    /* Write prescaler — must wait for PVU first */
    if (wait_pvu_clear() != 0)
        return -1;
    IWDG_PR = WATCHDOG_PRESCALER;   /* 6 → /256 */

    /* Write reload — must wait for RVU first */
    if (wait_rvu_clear() != 0)
        return -1;
    IWDG_RLR = WATCHDOG_RELOAD_VALUE;   /* 1875 → ~15 s */

    /* Apply reload value immediately */
    IWDG_KR = IWDG_KEY_RELOAD;

    /* Start the watchdog — once set, cannot be stopped in hardware */
    IWDG_KR = IWDG_KEY_ENABLE;

    return 0;
}

void watchdog_kick(void)
{
    IWDG_KR = IWDG_KEY_RELOAD;
}

uint32_t watchdog_get_status(void)
{
    return IWDG_SR;
}