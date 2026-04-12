#ifndef CONTROL_H
#define CONTROL_H

#include <stdint.h>
#include <stdbool.h>

/* Thrust output range: -1.0 (full reverse) to +1.0 (full forward) */
#define THRUST_MIN  -1.0f
#define THRUST_MAX   1.0f

/* PWM conversion constants */
#define PWM_NEUTRAL_US  1500
#define PWM_HALF_RANGE   500   /* (2000 - 1000) / 2 */
#define PWM_BASE_US     1000

/* Number of thrusters */
#define NUM_THRUSTERS   8

/**
 * Thrust outputs shared with safety.c and assembly code.
 * Values are in the range [-1.0, 1.0].
 */
extern float thrust_forward;
extern float thrust_lateral;
extern float thrust_vertical;
extern float thrust_roll;
extern float thrust_pitch;
extern float thrust_yaw;

/**
 * Depth and attitude setpoints (written by POASLink command handler).
 */
extern float depth_setpoint;
extern float roll_setpoint;
extern float pitch_setpoint;
extern float yaw_setpoint;

/**
 * Initialize the control subsystem.
 *
 * Resets all setpoints and thrust outputs to zero, then calls
 * pid_init() to set default PID gains.
 */
void control_init(void);

/**
 * Execute one control loop iteration (call at 100Hz).
 *
 * Behaviour depends on vehicle_mode:
 *   MODE_MANUAL     - thrust values already set by POASLink; no PID
 *   MODE_STABILIZE  - auto-level roll/pitch via PID; manual fwd/lat/yaw/vert
 *   MODE_DEPTH_HOLD - depth PID + roll/pitch stabilisation; manual fwd/lat/yaw
 *   MODE_DISARMED   - all outputs zeroed
 *
 * Skips IMU-dependent calculations when IMU is unavailable.
 * Skips barometer-dependent calculations when barometer is unavailable.
 */
void control_loop(void);

/**
 * Compute thruster PWM values from current thrust outputs and send
 * them to the PWM hardware.
 *
 * Mixing matrix (8-motor vectored configuration):
 *   Motor 0 (FL Vert):  vertical + roll - pitch
 *   Motor 1 (FR Vert):  vertical - roll - pitch
 *   Motor 2 (RL Vert):  vertical + roll + pitch
 *   Motor 3 (RR Vert):  vertical - roll + pitch
 *   Motor 4 (FL Horz):  forward  - lateral + yaw
 *   Motor 5 (FR Horz):  forward  + lateral - yaw
 *   Motor 6 (RL Horz):  forward  + lateral + yaw
 *   Motor 7 (RR Horz):  forward  - lateral - yaw
 */
void update_thrusters(void);

#endif /* CONTROL_H */
