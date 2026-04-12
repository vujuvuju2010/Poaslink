#ifndef SAFETY_H
#define SAFETY_H

#include <stdint.h>
#include <stdbool.h>

/* Depth limits (metres) */
#define SAFETY_MAX_DEPTH_M      100.0f
#define SAFETY_MIN_DEPTH_M        0.0f

/* Attitude limits (degrees) */
#define SAFETY_MAX_ROLL_DEG      60.0f
#define SAFETY_MAX_PITCH_DEG     60.0f

/* Arming pre-conditions */
#define SAFETY_ARM_MAX_ROLL_DEG  10.0f
#define SAFETY_ARM_MAX_PITCH_DEG 10.0f

/**
 * Vehicle arm/disarm state.
 * Shared with assembly code via extern symbol.
 */
extern uint8_t armed;

/**
 * Vehicle operating mode.
 * Shared with assembly code via extern symbol.
 */
extern uint8_t vehicle_mode;

/* Vehicle mode constants (match poaslink.inc) */
#define MODE_DISARMED   0x00
#define MODE_MANUAL     0x01
#define MODE_STABILIZE  0x02
#define MODE_DEPTH_HOLD 0x03
#define MODE_AUTO       0x04

/**
 * Initialize safety subsystem.
 *
 * Resets arm state and clears any latched faults.
 */
void safety_init(void);

/**
 * Run all safety checks for the current control cycle.
 *
 * Checks depth limits and attitude limits. If a limit is exceeded
 * the corresponding thrust output is zeroed. Operates in degraded
 * mode when IMU or barometer are unavailable.
 *
 * Should be called once per 100Hz control tick.
 */
void safety_check(void);

/**
 * Attempt to arm the vehicle.
 *
 * Arming is permitted only when:
 *   - IMU is available
 *   - Roll and pitch are within SAFETY_ARM_MAX limits
 *   - No active faults
 *
 * @return true if arming succeeded, false otherwise
 */
bool safety_arm(void);

/**
 * Disarm the vehicle immediately.
 *
 * Zeros all thrust outputs and sets armed = 0.
 */
void safety_disarm(void);

/**
 * Emergency stop: disarm and zero all outputs immediately.
 *
 * Implemented in main.c. Safe to call from any context including fault handlers.
 */
extern void emergency_stop(void);

/**
 * Query whether the vehicle is currently armed.
 *
 * @return true if armed
 */
bool safety_is_armed(void);

#endif /* SAFETY_H */
