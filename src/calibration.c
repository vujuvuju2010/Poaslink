#include "calibration.h"
#include "peripheral_status.h"
#include "timer.h"
#include "debug_log.h"
#include "watchdog.h"
#include <string.h>

/* External assembly functions and data */
extern void mpu6000_read_all(void);
extern void delay_ms(uint32_t ms);

/* External sensor data from assembly (sensors.s) */
extern float gyro_x, gyro_y, gyro_z;
extern float accel_x, accel_y, accel_z;

/* Calibration data storage */
static calibration_data_t cal_data = {
    .gyro_bias_x = 0.0f,
    .gyro_bias_y = 0.0f,
    .gyro_bias_z = 0.0f,
    .accel_bias_x = 0.0f,
    .accel_bias_y = 0.0f,
    .accel_bias_z = 0.0f,
    .accel_scale_x = 1.0f,
    .accel_scale_y = 1.0f,
    .accel_scale_z = 1.0f
};

int calibrate_gyro(void) {
    /* Check if IMU is available */
    if (!is_peripheral_available(g_peripheral_status.imu)) {
        log_error("Cannot calibrate gyro: IMU unavailable");
        return -1;
    }
    
    log_info("Calibrating gyro (keep still)...");
    
    /* Initialize accumulators */
    float sum_x = 0.0f;
    float sum_y = 0.0f;
    float sum_z = 0.0f;
    
    /* Collect samples */
    for (uint32_t i = 0; i < CAL_SAMPLES; i++) {
        /* Kick watchdog periodically */
        if (i % 100 == 0) {
            watchdog_kick();
        }
        
        /* Read IMU */
        mpu6000_read_all();
        
        /* Accumulate gyro readings */
        sum_x += gyro_x;
        sum_y += gyro_y;
        sum_z += gyro_z;
        
        /* Delay between samples */
        delay_ms(CAL_SAMPLE_DELAY_MS);
    }
    
    /* Calculate average (bias) */
    cal_data.gyro_bias_x = sum_x / (float)CAL_SAMPLES;
    cal_data.gyro_bias_y = sum_y / (float)CAL_SAMPLES;
    cal_data.gyro_bias_z = sum_z / (float)CAL_SAMPLES;
    
    log_info("Gyro calibration complete");
    log_debug("Gyro bias: X=%.4f Y=%.4f Z=%.4f", 
              cal_data.gyro_bias_x, cal_data.gyro_bias_y, cal_data.gyro_bias_z);
    
    return 0;
}

int calibrate_accel(void) {
    /* Check if IMU is available */
    if (!is_peripheral_available(g_peripheral_status.imu)) {
        log_error("Cannot calibrate accel: IMU unavailable");
        return -1;
    }
    
    log_info("Calibrating accel (keep level)...");
    
    /* Initialize accumulators */
    float sum_x = 0.0f;
    float sum_y = 0.0f;
    float sum_z = 0.0f;
    
    /* Collect samples */
    for (uint32_t i = 0; i < CAL_SAMPLES; i++) {
        /* Kick watchdog periodically */
        if (i % 100 == 0) {
            watchdog_kick();
        }
        
        /* Read IMU */
        mpu6000_read_all();
        
        /* Accumulate accel readings */
        sum_x += accel_x;
        sum_y += accel_y;
        sum_z += accel_z;
        
        /* Delay between samples */
        delay_ms(CAL_SAMPLE_DELAY_MS);
    }
    
    /* Calculate average */
    float avg_x = sum_x / (float)CAL_SAMPLES;
    float avg_y = sum_y / (float)CAL_SAMPLES;
    float avg_z = sum_z / (float)CAL_SAMPLES;
    
    /* X and Y should be ~0, Z should be ~1g (9.81 m/s^2 or 1.0 normalized) */
    /* Bias = measured - expected */
    cal_data.accel_bias_x = avg_x;
    cal_data.accel_bias_y = avg_y;
    cal_data.accel_bias_z = avg_z - 1.0f;  /* Assuming Z points up */
    
    /* Set scale factors to 1.0 (would need 6-position calibration for proper scale) */
    cal_data.accel_scale_x = 1.0f;
    cal_data.accel_scale_y = 1.0f;
    cal_data.accel_scale_z = 1.0f;
    
    log_info("Accel calibration complete");
    log_debug("Accel bias: X=%.4f Y=%.4f Z=%.4f", 
              cal_data.accel_bias_x, cal_data.accel_bias_y, cal_data.accel_bias_z);
    
    return 0;
}

void apply_gyro_calibration(void) {
    /* Apply bias correction to current gyro readings */
    gyro_x -= cal_data.gyro_bias_x;
    gyro_y -= cal_data.gyro_bias_y;
    gyro_z -= cal_data.gyro_bias_z;
}

void apply_accel_calibration(void) {
    /* Apply bias and scale correction to current accel readings */
    accel_x = (accel_x - cal_data.accel_bias_x) * cal_data.accel_scale_x;
    accel_y = (accel_y - cal_data.accel_bias_y) * cal_data.accel_scale_y;
    accel_z = (accel_z - cal_data.accel_bias_z) * cal_data.accel_scale_z;
}

void get_calibration_data(calibration_data_t* cal) {
    if (cal != NULL) {
        memcpy(cal, &cal_data, sizeof(calibration_data_t));
    }
}

void set_calibration_data(const calibration_data_t* cal) {
    if (cal != NULL) {
        memcpy(&cal_data, cal, sizeof(calibration_data_t));
    }
}
