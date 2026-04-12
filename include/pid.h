#ifndef PID_H
#define PID_H

#include <stdint.h>

/* Control loop timestep: 100Hz = 0.01s */
#define PID_DT              0.01f

/* Anti-windup integral clamp */
#define PID_INTEGRAL_MAX    10.0f
#define PID_INTEGRAL_MIN   -10.0f

/**
 * PID controller state structure (mirrors assembly layout at pid_depth/roll/pitch/yaw)
 *
 * Layout (28 bytes, matches .s offsets):
 *   offset  0: kp          (float)
 *   offset  4: ki          (float)
 *   offset  8: kd          (float)
 *   offset 12: integral    (float)
 *   offset 16: prev_error  (float)
 *   offset 20: output_min  (float)
 *   offset 24: output_max  (float)
 */
typedef struct {
    float kp;
    float ki;
    float kd;
    float integral;
    float prev_error;
    float output_min;
    float output_max;
} pid_state_t;

/* Global PID instances (shared with assembly via extern symbols) */
extern pid_state_t pid_depth;
extern pid_state_t pid_roll;
extern pid_state_t pid_pitch;
extern pid_state_t pid_yaw;

/**
 * Initialize all PID controllers with default gains.
 *
 * Default gains (matching assembly implementation):
 *   depth:  kp=2.0  ki=0.5   kd=1.0   out=[-1, 1]
 *   roll:   kp=4.0  ki=0.1   kd=0.5   out=[-1, 1]
 *   pitch:  kp=4.0  ki=0.1   kd=0.5   out=[-1, 1]
 *   yaw:    kp=3.0  ki=0.05  kd=0.3   out=[-1, 1]
 */
void pid_init(void);

/**
 * Compute PID output for one timestep.
 *
 * Implements standard PID with anti-windup integral clamping.
 * Output is clamped to [state->output_min, state->output_max].
 *
 * @param state     Pointer to PID state structure
 * @param setpoint  Desired value
 * @param measured  Current measured value
 * @return          PID output, clamped to configured limits
 */
float pid_compute(pid_state_t* state, float setpoint, float measured);

/**
 * Reset PID integral and derivative state.
 *
 * Call when switching modes or re-arming to avoid integral windup
 * from accumulated history.
 *
 * @param state Pointer to PID state structure
 */
void pid_reset(pid_state_t* state);

/**
 * Update PID gains at runtime.
 *
 * @param state Pointer to PID state structure
 * @param kp    Proportional gain
 * @param ki    Integral gain
 * @param kd    Derivative gain
 */
void pid_set_gains(pid_state_t* state, float kp, float ki, float kd);

#endif /* PID_H */
