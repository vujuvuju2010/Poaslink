#ifndef POASLINK_H
#define POASLINK_H

#include <stdint.h>
#include <stdbool.h>

// Protocol constants
#define POASLINK_START_BYTE1        0xAA
#define POASLINK_START_BYTE2        0x55
#define POASLINK_MAX_PAYLOAD        255
#define POASLINK_HEADER_SIZE        4
#define POASLINK_CRC_SIZE           2
#define POASLINK_BUFFER_SIZE        512

// Message IDs - Vehicle to Ground Control (Telemetry)
#define MSG_HEARTBEAT               0x01
#define MSG_ATTITUDE                0x02
#define MSG_DEPTH                   0x03
#define MSG_VELOCITY                0x04
#define MSG_MOTOR_STATUS            0x05
#define MSG_SENSOR_RAW              0x06
#define MSG_SYSTEM_STATUS           0x07

// Message IDs - Ground Control to Vehicle (Commands)
#define MSG_CMD_ARM                 0x10
#define MSG_CMD_DISARM              0x11
#define MSG_CMD_MANUAL_CONTROL      0x12
#define MSG_CMD_SET_MODE            0x13
#define MSG_CMD_SET_DEPTH           0x14
#define MSG_CMD_CALIBRATE           0x15
#define MSG_CMD_MOTOR_DIRECT        0x16

// Vehicle modes
#define MODE_DISARMED               0x00
#define MODE_MANUAL                 0x01
#define MODE_STABILIZE              0x02
#define MODE_DEPTH_HOLD             0x03
#define MODE_AUTO                   0x04

// Parser states
typedef enum {
    PARSER_STATE_WAIT_START1 = 0,
    PARSER_STATE_WAIT_START2 = 1,
    PARSER_STATE_GET_LENGTH  = 2,
    PARSER_STATE_GET_MSGID   = 3,
    PARSER_STATE_GET_PAYLOAD = 4
} parser_state_t;

// Protocol state structure
typedef struct {
    parser_state_t state;
    uint8_t rx_buffer[POASLINK_BUFFER_SIZE];
    uint16_t rx_index;
    uint8_t rx_msg_id;
    uint8_t rx_payload_len;
    uint8_t tx_buffer[POASLINK_BUFFER_SIZE];
} poaslink_state_t;

// Vehicle state (exposed for control system)
extern uint8_t vehicle_mode;
extern uint8_t armed;
extern uint32_t heartbeat_counter;

/**
 * Initialize POASLink protocol
 * 
 * Initializes parser state and vehicle state variables.
 * Sets vehicle to DISARMED mode.
 * 
 * @return 0 on success, -1 on failure
 */
int poaslink_init(void);

/**
 * Process incoming POASLink messages
 * 
 * Reads available data from USB, parses messages, and dispatches commands.
 * Should be called at 100Hz in the main loop.
 * 
 * @return Number of messages processed, or -1 on error
 */
int poaslink_update(void);

/**
 * Parse a single received byte
 * 
 * Internal function for state machine parsing.
 * 
 * @param byte Received byte
 * @return 0 if parsing continues, 1 if message complete, -1 on error
 */
int poaslink_parse_byte(uint8_t byte);

/**
 * Process a complete message
 * 
 * Internal function called when a complete message is received.
 * Validates CRC and dispatches to appropriate command handler.
 * 
 * @return 0 on success, -1 on error
 */
int poaslink_process_message(void);

/**
 * Send heartbeat message
 * 
 * Sends vehicle mode, armed status, and counter.
 * Should be called at 1Hz.
 * 
 * @return 0 on success, -1 on error
 */
int poaslink_send_heartbeat(void);

/**
 * Send attitude telemetry
 * 
 * Sends roll, pitch, yaw in radians.
 * Should be called at 10Hz.
 * 
 * @return 0 on success, -1 on error
 */
int poaslink_send_attitude(void);

/**
 * Send depth telemetry
 * 
 * Sends depth in meters.
 * Should be called at 10Hz.
 * 
 * @return 0 on success, -1 on error
 */
int poaslink_send_depth(void);

/**
 * Send velocity telemetry
 * 
 * Sends velocity X, Y, Z in m/s.
 * 
 * @return 0 on success, -1 on error
 */
int poaslink_send_velocity(void);

/**
 * Send motor status telemetry
 * 
 * Sends PWM values for all 8 motors.
 * 
 * @return 0 on success, -1 on error
 */
int poaslink_send_motor_status(void);

/**
 * Send raw sensor data
 * 
 * Sends accelerometer and gyroscope readings.
 * 
 * @return 0 on success, -1 on error
 */
int poaslink_send_sensor_raw(void);

#endif // POASLINK_H
