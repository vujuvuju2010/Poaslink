#ifndef ASSEMBLY_INTERFACES_H
#define ASSEMBLY_INTERFACES_H

#include <stdint.h>

/* USB driver functions (usb.s) */
extern int usb_init(void);
extern int usb_send_string(const char* str);
extern int usb_send_data(const uint8_t* data, uint32_t length);
extern int usb_is_ready(void);

/* SPI driver functions (spi.s) */
extern int spi_init(void);
extern uint8_t spi_transfer(uint8_t data);
extern void spi_cs_low(void);
extern void spi_cs_high(void);

/* I2C driver functions (i2c.s) */
extern int i2c_init(void);
extern int i2c_write(uint8_t addr, const uint8_t* data, uint32_t length);
extern int i2c_read(uint8_t addr, uint8_t* data, uint32_t length);

/* Sensor driver functions (mpu6000.s, ms5611.s) */
extern int mpu6000_init(void);
extern void mpu6000_read_all(void);
extern int ms5611_init(void);
extern void ms5611_read(void);

/* Sensor fusion functions (sensors.s, sensor_fusion.s) */
extern void read_sensors(void);
extern void update_attitude(void);
extern void update_velocity(void);

/* Madgwick filter (madgwick.s) */
extern void madgwick_init(void);
extern void madgwick_update(float gx, float gy, float gz,
                            float ax, float ay, float az,
                            float dt);

/* System functions (system.s) */
extern void SystemInit(void);
extern uint32_t get_system_clock(void);

/* Accessor functions for assembly data */
extern void get_attitude(float* roll, float* pitch, float* yaw);
extern void get_velocity(float* vx, float* vy, float* vz);
extern float get_depth(void);
extern void get_accel_raw(float* ax, float* ay, float* az);
extern void get_gyro_raw(float* gx, float* gy, float* gz);
extern uint8_t is_armed(void);
extern uint8_t get_flight_mode(void);

/* Motor control functions (will be migrated to C) */
extern void set_thruster_pwm(uint8_t motor, uint16_t pwm);

/* Control system functions (now implemented in control.c) */
/* update_thrusters() and control_disarm() are in control.c / safety.c */

/* USB communication functions */
extern int usb_send(const uint8_t* data, uint32_t length);
extern int usb_receive(uint8_t* buffer, uint32_t max_length);

#endif // ASSEMBLY_INTERFACES_H
