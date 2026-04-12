#ifndef WATCHDOG_H
#define WATCHDOG_H

#include <stdint.h>
#include "stm32f427.h"

/* --------------------------------------------------------------------------
 * Timeout configuration
 * --------------------------------------------------------------------------
 * LSI ≈ 32 kHz (RC oscillator, ±10% drift)
 * IWDG_PR register value 6 → prescaler /256 → ~125 Hz tick
 * Reload = 1875 → ~15 s timeout
 *
 * NOTE: IWDG_PR register encodes prescaler as:
 *   0=/4  1=/8  2=/16  3=/32  4=/64  5=/128  6=/256
 *   This value goes directly into the register — it is NOT the divisor.
 * -------------------------------------------------------------------------- */
#define WATCHDOG_PR_REG_VALUE       6u       /* /256 — write this to IWDG_PR  */
#define WATCHDOG_PRESCALER          WATCHDOG_PR_REG_VALUE   /* alias           */
#define WATCHDOG_RELOAD_VALUE       1875u    /* 15 s at 125 Hz; max 4095       */
#define WATCHDOG_TIMEOUT_MS         15000u

/**
 * watchdog_init - Configure and start the IWDG.
 *
 * Polls PVU/RVU status bits individually before each register write as
 * required by the STM32F4 reference manual (RM0090 §22.3.2).
 *
 * Call this LAST in system_initialize() after all other peripherals are up.
 * Once started the IWDG cannot be stopped without a reset.
 *
 * @return  0  on success
 *         -1  if PVU or RVU did not clear within the poll timeout
 */
int watchdog_init(void);

/**
 * watchdog_kick - Reload the IWDG counter to prevent reset.
 *
 * Must be called at least once every ~15 s after watchdog_init().
 * Safe to call from interrupt context and from assembly.
 */
void watchdog_kick(void);

/**
 * watchdog_get_status - Read IWDG_SR.
 *
 * Bit 0 (PVU): prescaler update in progress.
 * Bit 1 (RVU): reload value update in progress.
 *
 * @return raw IWDG_SR value (0 = idle, non-zero = busy)
 */
uint32_t watchdog_get_status(void);

#endif /* WATCHDOG_H */