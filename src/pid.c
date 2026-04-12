#include "pid.h"

/* Global PID instances - layout must match assembly .bss symbols in pid.s */
pid_state_t pid_depth;
pid_state_t pid_roll;
pid_state_t pid_pitch;
pid_state_t pid_yaw;

void pid_init(void) {
    /* Depth PID: kp=2.0, ki=0.5, kd=1.0 */
    pid_depth.kp         =  2.0f;
    pid_depth.ki         =  0.5f;
    pid_depth.kd         =  1.0f;
    pid_depth.integral   =  0.0f;
    pid_depth.prev_error =  0.0f;
    pid_depth.output_min = -1.0f;
    pid_depth.output_max =  1.0f;

    /* Roll PID: kp=4.0, ki=0.1, kd=0.5 */
    pid_roll.kp         =  4.0f;
    pid_roll.ki         =  0.1f;
    pid_roll.kd         =  0.5f;
    pid_roll.integral   =  0.0f;
    pid_roll.prev_error =  0.0f;
    pid_roll.output_min = -1.0f;
    pid_roll.output_max =  1.0f;

    /* Pitch PID: same as roll */
    pid_pitch.kp         =  4.0f;
    pid_pitch.ki         =  0.1f;
    pid_pitch.kd         =  0.5f;
    pid_pitch.integral   =  0.0f;
    pid_pitch.prev_error =  0.0f;
    pid_pitch.output_min = -1.0f;
    pid_pitch.output_max =  1.0f;

    /* Yaw PID: kp=3.0, ki=0.05, kd=0.3 */
    pid_yaw.kp         =  3.0f;
    pid_yaw.ki         =  0.05f;
    pid_yaw.kd         =  0.3f;
    pid_yaw.integral   =  0.0f;
    pid_yaw.prev_error =  0.0f;
    pid_yaw.output_min = -1.0f;
    pid_yaw.output_max =  1.0f;
}

float pid_compute(pid_state_t* state, float setpoint, float measured) {
    float error = setpoint - measured;

    /* Proportional term */
    float p_term = state->kp * error;

    /* Integral term with anti-windup clamping */
    state->integral += error * PID_DT;
    if (state->integral > PID_INTEGRAL_MAX)  state->integral = PID_INTEGRAL_MAX;
    if (state->integral < PID_INTEGRAL_MIN)  state->integral = PID_INTEGRAL_MIN;
    float i_term = state->ki * state->integral;

    /* Derivative term */
    float d_term = state->kd * ((error - state->prev_error) / PID_DT);

    /* Save state for next iteration */
    state->prev_error = error;

    /* Sum and clamp output */
    float output = p_term + i_term + d_term;
    if (output < state->output_min) output = state->output_min;
    if (output > state->output_max) output = state->output_max;

    return output;
}

void pid_reset(pid_state_t* state) {
    state->integral   = 0.0f;
    state->prev_error = 0.0f;
}

void pid_set_gains(pid_state_t* state, float kp, float ki, float kd) {
    state->kp = kp;
    state->ki = ki;
    state->kd = kd;
}
