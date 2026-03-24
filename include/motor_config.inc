/* 8-Motor Configuration for Underwater Vehicle */

/* Motor indices */
.equ MOTOR_FL_VERT,     0  /* Front-Left Vertical */
.equ MOTOR_FR_VERT,     1  /* Front-Right Vertical */
.equ MOTOR_RL_VERT,     2  /* Rear-Left Vertical */
.equ MOTOR_RR_VERT,     3  /* Rear-Right Vertical */
.equ MOTOR_FL_HORZ,     4  /* Front-Left Horizontal */
.equ MOTOR_FR_HORZ,     5  /* Front-Right Horizontal */
.equ MOTOR_RL_HORZ,     6  /* Rear-Left Horizontal */
.equ MOTOR_RR_HORZ,     7  /* Rear-Right Horizontal */

/* PWM limits */
.equ PWM_MIN,           1000  /* Microseconds */
.equ PWM_NEUTRAL,       1500
.equ PWM_MAX,           2000

/* ESC arming sequence */
.equ ARM_DELAY_MS,      3000  /* 3 second delay */

/* Motor output pins (Pixhawk MAIN OUT 1-8) */
/* TIM1_CH1-4: PE9, PE11, PE13, PE14 */
/* TIM2_CH1-4: PA0, PA1, PA2, PA3 */
