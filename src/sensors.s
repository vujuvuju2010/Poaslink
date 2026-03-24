/* Sensor reading */

.syntax unified
.cpu cortex-m4
.thumb

.section .text.read_sensors
.global read_sensors
.type read_sensors, %function
read_sensors:
    push {r4, lr}
    
    /* Read IMU data (accel + gyro) */
    bl mpu6000_read_all
    
    /* Read barometer/depth sensor */
    bl ms5611_read
    
    /* Update attitude estimate from IMU */
    bl update_attitude
    
    /* Update velocity estimate */
    bl update_velocity
    
    pop {r4, pc}
.size read_sensors, .-read_sensors
