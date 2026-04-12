#include "safety.h"
#include "peripheral_status.h"
#include "assembly_interfaces.h"

/* armed and vehicle_mode are defined in poaslink.c - use extern here */
extern uint8_t armed;
extern uint8_t vehicle_mode;

/* Forward-declared thrust outputs shared with control.c / control.s */
extern float thrust_forward;
extern float thrust_lateral;
extern float thrust_vertical;
extern float thrust_roll;
extern float thrust_pitch;
extern float thrust_yaw;

/* ------------------------------------------------------------------ */
/* Internal helpers                                                     */
/* ------------------------------------------------------------------ */

static void zero_all_thrust(void) {
    thrust_forward  = 0.0f;
    thrust_lateral  = 0.0f;
    thrust_vertical = 0.0f;
    thrust_roll     = 0.0f;
    thrust_pitch    = 0.0f;
    thrust_yaw      = 0.0f;
}

static float fabsf_local(float x) {
    return (x < 0.0f) ? -x : x;
}

/* ------------------------------------------------------------------ */
/* Public API                                                           */
/* ------------------------------------------------------------------ */

void safety_init(void) {
    armed        = 0;
    vehicle_mode = MODE_DISARMED;
    zero_all_thrust();
}

void safety_check(void) {
    /* --- Depth limit check --- */
    if (is_peripheral_available(g_peripheral_status.barometer)) {
        float depth = get_depth();

        if (depth > SAFETY_MAX_DEPTH_M || depth < SAFETY_MIN_DEPTH_M) {
            /* Stop vertical movement */
            thrust_vertical = 0.0f;
        }
    }

    /* --- Attitude limit check --- */
    if (is_peripheral_available(g_peripheral_status.imu)) {
        float roll, pitch, yaw;
        get_attitude(&roll, &pitch, &yaw);

        if (fabsf_local(roll)  > SAFETY_MAX_ROLL_DEG ||
            fabsf_local(pitch) > SAFETY_MAX_PITCH_DEG) {
            /* Disarm on extreme attitude */
            safety_disarm();
        }
    }
}

bool safety_arm(void) {
    /* IMU must be available to arm */
    if (!is_peripheral_available(g_peripheral_status.imu)) {
        return false;
    }

    /* Vehicle must be near-level */
    float roll, pitch, yaw;
    get_attitude(&roll, &pitch, &yaw);

    float abs_roll  = (roll  < 0.0f) ? -roll  : roll;
    float abs_pitch = (pitch < 0.0f) ? -pitch : pitch;

    if (abs_roll > SAFETY_ARM_MAX_ROLL_DEG || abs_pitch > SAFETY_ARM_MAX_PITCH_DEG) {
        return false;
    }

    armed        = 1;
    vehicle_mode = MODE_MANUAL;
    return true;
}

void safety_disarm(void) {
    armed        = 0;
    vehicle_mode = MODE_DISARMED;
    zero_all_thrust();
}

/* emergency_stop is defined in main.c */
extern void emergency_stop(void);

bool safety_is_armed(void) {
    return armed != 0;
}
