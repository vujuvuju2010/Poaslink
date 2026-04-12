#include "control.h"
#include "pid.h"
#include "safety.h"
#include "pwm.h"
#include "peripheral_status.h"
#include "assembly_interfaces.h"

/* ------------------------------------------------------------------ */
/* Shared state                                                         */
/* ------------------------------------------------------------------ */

/* Thrust outputs: range [-1.0, 1.0] */
float thrust_forward  = 0.0f;
float thrust_lateral  = 0.0f;
float thrust_vertical = 0.0f;
float thrust_roll     = 0.0f;
float thrust_pitch    = 0.0f;
float thrust_yaw      = 0.0f;

/* Setpoints written by POASLink command handler */
float depth_setpoint = 0.0f;
float roll_setpoint  = 0.0f;
float pitch_setpoint = 0.0f;
float yaw_setpoint   = 0.0f;

/* ------------------------------------------------------------------ */
/* Internal helpers                                                     */
/* ------------------------------------------------------------------ */

/* Clamp a float to [lo, hi] */
static float clampf(float v, float lo, float hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

/* Convert thrust value [-1, 1] to PWM microseconds [1000, 2000] */
static uint16_t thrust_to_pwm(float thrust) {
    float clamped = clampf(thrust, THRUST_MIN, THRUST_MAX);
    /* (thrust + 1.0) * 500 + 1000 */
    float pwm_f = (clamped + 1.0f) * (float)PWM_HALF_RANGE + (float)PWM_BASE_US;
    return (uint16_t)pwm_f;
}

/* ------------------------------------------------------------------ */
/* Public API                                                           */
/* ------------------------------------------------------------------ */

void control_init(void) {
    /* Reset setpoints */
    depth_setpoint = 0.0f;
    roll_setpoint  = 0.0f;
    pitch_setpoint = 0.0f;
    yaw_setpoint   = 0.0f;

    /* Reset thrust outputs */
    thrust_forward  = 0.0f;
    thrust_lateral  = 0.0f;
    thrust_vertical = 0.0f;
    thrust_roll     = 0.0f;
    thrust_pitch    = 0.0f;
    thrust_yaw      = 0.0f;

    /* Initialise PID controllers with default gains */
    pid_init();
}

void control_loop(void) {
    /* Disarmed: zero everything and return */
    if (!safety_is_armed()) {
        thrust_forward  = 0.0f;
        thrust_lateral  = 0.0f;
        thrust_vertical = 0.0f;
        thrust_roll     = 0.0f;
        thrust_pitch    = 0.0f;
        thrust_yaw      = 0.0f;
        return;
    }

    bool imu_ok = is_peripheral_available(g_peripheral_status.imu);
    bool baro_ok = is_peripheral_available(g_peripheral_status.barometer);

    float roll = 0.0f, pitch = 0.0f, yaw_current = 0.0f;
    if (imu_ok) {
        get_attitude(&roll, &pitch, &yaw_current);
    }

    switch (vehicle_mode) {

    case MODE_MANUAL:
        /* Thrust values already set by POASLink handler - nothing to do */
        break;

    case MODE_STABILIZE:
        /* Auto-level roll and pitch; forward/lateral/yaw/vertical from manual */
        if (imu_ok) {
            thrust_roll  = pid_compute(&pid_roll,  0.0f, roll);
            thrust_pitch = pid_compute(&pid_pitch, 0.0f, pitch);
        }
        break;

    case MODE_DEPTH_HOLD:
        /* Depth PID + roll/pitch stabilisation; forward/lateral/yaw from manual */
        if (baro_ok) {
            float current_depth = get_depth();
            thrust_vertical = pid_compute(&pid_depth, depth_setpoint, current_depth);
        }
        if (imu_ok) {
            thrust_roll  = pid_compute(&pid_roll,  0.0f, roll);
            thrust_pitch = pid_compute(&pid_pitch, 0.0f, pitch);
        }
        break;

    default:
        /* Unknown mode - zero outputs for safety */
        thrust_forward  = 0.0f;
        thrust_lateral  = 0.0f;
        thrust_vertical = 0.0f;
        thrust_roll     = 0.0f;
        thrust_pitch    = 0.0f;
        thrust_yaw      = 0.0f;
        break;
    }
}

void update_thrusters(void) {
    /*
     * 8-motor vectored mixing matrix.
     * Each mixed value is clamped before PWM conversion.
     *
     * Vertical group (motors 0-3):
     *   FL: vertical + roll - pitch
     *   FR: vertical - roll - pitch
     *   RL: vertical + roll + pitch
     *   RR: vertical - roll + pitch
     *
     * Horizontal group (motors 4-7):
     *   FL: forward - lateral + yaw
     *   FR: forward + lateral - yaw
     *   RL: forward + lateral + yaw
     *   RR: forward - lateral - yaw
     */

    /* Vertical thrusters */
    pwm_set_motor(0, thrust_to_pwm(clampf(thrust_vertical + thrust_roll - thrust_pitch, THRUST_MIN, THRUST_MAX)));
    pwm_set_motor(1, thrust_to_pwm(clampf(thrust_vertical - thrust_roll - thrust_pitch, THRUST_MIN, THRUST_MAX)));
    pwm_set_motor(2, thrust_to_pwm(clampf(thrust_vertical + thrust_roll + thrust_pitch, THRUST_MIN, THRUST_MAX)));
    pwm_set_motor(3, thrust_to_pwm(clampf(thrust_vertical - thrust_roll + thrust_pitch, THRUST_MIN, THRUST_MAX)));

    /* Horizontal thrusters */
    pwm_set_motor(4, thrust_to_pwm(clampf(thrust_forward - thrust_lateral + thrust_yaw, THRUST_MIN, THRUST_MAX)));
    pwm_set_motor(5, thrust_to_pwm(clampf(thrust_forward + thrust_lateral - thrust_yaw, THRUST_MIN, THRUST_MAX)));
    pwm_set_motor(6, thrust_to_pwm(clampf(thrust_forward + thrust_lateral + thrust_yaw, THRUST_MIN, THRUST_MAX)));
    pwm_set_motor(7, thrust_to_pwm(clampf(thrust_forward - thrust_lateral - thrust_yaw, THRUST_MIN, THRUST_MAX)));
}
