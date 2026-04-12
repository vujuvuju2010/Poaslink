#ifndef CALIBRATION_H
#define CALIBRATION_H

#include <stdint.h>

/* Sensor calibration functions */

/* Calibration parameters */
#define CAL_SAMPLES 1000  /* Number of samples for calibration */
#define CAL_SAMPLE_DELAY_MS 5  /* Delay between samples */

/* Calibration data structure */
typedef struct {
    float gyro_bias_x;
    float gyro_bias_y;
    float gyro_bias_z;
    float accel_bias_x;
    float accel_bias_y;
    float accel_bias_z;
    float accel_scale_x;
    float accel_scale_y;
    float accel_scale_z;
} calibration_data_t;

/**
 * Calibrate gyroscope
 * Collects samples while stationary and computes bias
 * Device must be kept still during calibration
 * 
 * @return 0 on success, -1 on failure (IMU unavailable)
 */
int calibrate_gyro(void);

/**
 * Calibrate accelerometer
 * Collects samples while level and computes bias
 * Device must be kept level during calibration
 * 
 * @return 0 on success, -1 on failure (IMU unavailable)
 */
int calibrate_accel(void);

/**
 * Apply gyro calibration to current readings
 * Subtracts bias from gyro data
 */
void apply_gyro_calibration(void);

/**
 * Apply accelerometer calibration to current readings
 * Applies bias and scale correction
 */
void apply_accel_calibration(void);

/**
 * Get current calibration data
 * 
 * @param cal Pointer to calibration data structure
 */
void get_calibration_data(calibration_data_t* cal);

/**
 * Set calibration data
 * 
 * @param cal Pointer to calibration data structure
 */
void set_calibration_data(const calibration_data_t* cal);

#endif // CALIBRATION_H
