#include "poaslink.h"
#include "crc16.h"
#include "debug_log.h"
#include "peripheral_status.h"
#include "assembly_interfaces.h"
#include "pwm.h"
#include <string.h>

// Assembly function declarations for USB communication
extern int usb_send(const uint8_t* data, uint32_t length);
extern int usb_receive(uint8_t* buffer, uint32_t max_length);
extern int usb_is_ready(void);

// Assembly function declarations for sensor data access
extern void get_attitude(float* roll, float* pitch, float* yaw);
extern void get_velocity(float* vx, float* vy, float* vz);
extern float get_depth(void);
extern void get_accel_raw(float* ax, float* ay, float* az);
extern void get_gyro_raw(float* gx, float* gy, float* gz);

// Assembly function declarations for motor control
extern void set_thruster_pwm(uint8_t motor, uint16_t pwm);

// Global protocol state
static poaslink_state_t g_poaslink_state;

// Vehicle state (exposed globally)
uint8_t vehicle_mode = MODE_DISARMED;
uint8_t armed = 0;
uint32_t heartbeat_counter = 0;

// Manual control inputs - SHARED with control.c (extern declarations)
extern float thrust_forward;
extern float thrust_lateral;
extern float thrust_vertical;
extern float thrust_roll;
extern float thrust_pitch;
extern float thrust_yaw;

// Depth setpoint - SHARED with control.c
extern float depth_setpoint;

int poaslink_init(void) {
    // Initialize protocol state
    memset(&g_poaslink_state, 0, sizeof(poaslink_state_t));
    g_poaslink_state.state = PARSER_STATE_WAIT_START1;
    
    // Initialize vehicle state
    vehicle_mode = MODE_DISARMED;
    armed = 0;
    heartbeat_counter = 0;
    
    // Control inputs are initialized in control.c
    
    log_debug("POASLink protocol initialized");
    
    return 0;
}

int poaslink_parse_byte(uint8_t byte) {
    switch (g_poaslink_state.state) {
        case PARSER_STATE_WAIT_START1:
            if (byte == POASLINK_START_BYTE1) {
                g_poaslink_state.state = PARSER_STATE_WAIT_START2;
            }
            break;
            
        case PARSER_STATE_WAIT_START2:
            if (byte == POASLINK_START_BYTE2) {
                g_poaslink_state.state = PARSER_STATE_GET_LENGTH;
            } else {
                // Invalid start sequence - reset
                g_poaslink_state.state = PARSER_STATE_WAIT_START1;
            }
            break;
            
        case PARSER_STATE_GET_LENGTH:
            g_poaslink_state.rx_payload_len = byte;
            g_poaslink_state.rx_index = 0;
            g_poaslink_state.state = PARSER_STATE_GET_MSGID;
            break;
            
        case PARSER_STATE_GET_MSGID:
            g_poaslink_state.rx_msg_id = byte;
            g_poaslink_state.state = PARSER_STATE_GET_PAYLOAD;
            break;
            
        case PARSER_STATE_GET_PAYLOAD:
            // Store payload byte
            if (g_poaslink_state.rx_index < POASLINK_BUFFER_SIZE) {
                g_poaslink_state.rx_buffer[g_poaslink_state.rx_index] = byte;
                g_poaslink_state.rx_index++;
            }
            
            // Check if we have received payload + 2 CRC bytes
            if (g_poaslink_state.rx_index >= g_poaslink_state.rx_payload_len + POASLINK_CRC_SIZE) {
                // Packet complete - verify CRC
                // CRC is calculated over: LEN + MSG_ID + PAYLOAD
                uint8_t crc_buffer[POASLINK_MAX_PAYLOAD + 2];
                crc_buffer[0] = g_poaslink_state.rx_payload_len;
                crc_buffer[1] = g_poaslink_state.rx_msg_id;
                memcpy(&crc_buffer[2], g_poaslink_state.rx_buffer, g_poaslink_state.rx_payload_len);
                
                uint16_t calculated_crc = crc16_calculate(crc_buffer, g_poaslink_state.rx_payload_len + 2);
                
                // Extract received CRC (big-endian)
                uint16_t received_crc = (g_poaslink_state.rx_buffer[g_poaslink_state.rx_payload_len] << 8) |
                                        g_poaslink_state.rx_buffer[g_poaslink_state.rx_payload_len + 1];
                
                if (calculated_crc == received_crc) {
                    // CRC valid - process message
                    poaslink_process_message();
                    g_poaslink_state.state = PARSER_STATE_WAIT_START1;
                    return 1;  // Message complete
                } else {
                    // CRC mismatch - discard packet
                    log_warn("POASLink CRC mismatch: calc=0x%04X recv=0x%04X", calculated_crc, received_crc);
                    g_poaslink_state.state = PARSER_STATE_WAIT_START1;
                    return -1;
                }
            }
            break;
            
        default:
            // Invalid state - reset
            g_poaslink_state.state = PARSER_STATE_WAIT_START1;
            break;
    }
    
    return 0;  // Parsing continues
}

int poaslink_process_message(void) {
    uint8_t msg_id = g_poaslink_state.rx_msg_id;
    uint8_t* payload = g_poaslink_state.rx_buffer;
    
    switch (msg_id) {
        case MSG_CMD_ARM:
            armed = 1;
            log_info(">> ARMED");
            break;
            
        case MSG_CMD_DISARM:
            armed = 0;
            // Set all motors to neutral (1500us)
            for (int i = 0; i < 8; i++) {
                set_thruster_pwm(i, 1500);
            }
            log_info(">> DISARMED");
            break;
            
        case MSG_CMD_MANUAL_CONTROL:
            // Payload: 6 floats (24 bytes)
            if (g_poaslink_state.rx_payload_len >= 24) {
                memcpy(&thrust_forward, &payload[0], 4);
                memcpy(&thrust_lateral, &payload[4], 4);
                memcpy(&thrust_vertical, &payload[8], 4);
                memcpy(&thrust_roll, &payload[12], 4);
                memcpy(&thrust_pitch, &payload[16], 4);
                memcpy(&thrust_yaw, &payload[20], 4);
                
                // Values now stored in shared globals from control.c
            }
            break;
            
        case MSG_CMD_SET_MODE:
            // Payload: 1 byte mode
            if (g_poaslink_state.rx_payload_len >= 1) {
                vehicle_mode = payload[0];
                log_info(">> MODE CHANGED: %d", vehicle_mode);
            }
            break;
            
        case MSG_CMD_SET_DEPTH:
            // Payload: 1 float (4 bytes)
            if (g_poaslink_state.rx_payload_len >= 4) {
                memcpy(&depth_setpoint, &payload[0], 4);
                log_info(">> DEPTH SETPOINT: %.2f m", depth_setpoint);
            }
            break;
            
        case MSG_CMD_CALIBRATE:
            // Payload: 1 byte sensor type
            if (g_poaslink_state.rx_payload_len >= 1) {
                uint8_t sensor = payload[0];
                log_info(">> CALIBRATE SENSOR: %d", sensor);
                // TODO: Implement calibration trigger
            }
            break;
            
        case MSG_CMD_MOTOR_DIRECT:
            // Payload: 8 x uint16 PWM values (16 bytes)
            // Only allow in manual mode for safety
            if (vehicle_mode == MODE_MANUAL && g_poaslink_state.rx_payload_len >= 16) {
                for (int i = 0; i < 8; i++) {
                    uint16_t pwm;
                    memcpy(&pwm, &payload[i * 2], 2);
                    set_thruster_pwm(i, pwm);
                }
                log_debug(">> MOTOR DIRECT CONTROL");
            }
            break;
            
        default:
            log_warn("Unknown POASLink message ID: 0x%02X", msg_id);
            break;
    }
    
    return 0;
}

int poaslink_update(void) {
    if (!is_peripheral_available(g_peripheral_status.usb)) {
        return 0;
    }
    
    // Read available USB data
    uint8_t rx_data[64];
    int bytes_received = usb_receive(rx_data, sizeof(rx_data));
    
    if (bytes_received <= 0) {
        return 0;
    }
    
    // Parse each byte
    int messages_processed = 0;
    for (int i = 0; i < bytes_received; i++) {
        int result = poaslink_parse_byte(rx_data[i]);
        if (result == 1) {
            messages_processed++;
        }
    }
    
    return messages_processed;
}

// Helper function to build and send a packet
static int poaslink_send_packet(uint8_t msg_id, const uint8_t* payload, uint8_t payload_len) {
    if (!is_peripheral_available(g_peripheral_status.usb) || !usb_is_ready()) {
        return -1;
    }
    
    uint8_t* tx_buf = g_poaslink_state.tx_buffer;
    
    // Build header
    tx_buf[0] = POASLINK_START_BYTE1;
    tx_buf[1] = POASLINK_START_BYTE2;
    tx_buf[2] = payload_len;
    tx_buf[3] = msg_id;
    
    // Copy payload
    if (payload_len > 0 && payload != NULL) {
        memcpy(&tx_buf[4], payload, payload_len);
    }
    
    // Calculate CRC over LEN + MSG_ID + PAYLOAD
    uint16_t crc = crc16_calculate(&tx_buf[2], payload_len + 2);
    
    // Append CRC (big-endian)
    tx_buf[4 + payload_len] = (crc >> 8) & 0xFF;
    tx_buf[4 + payload_len + 1] = crc & 0xFF;
    
    // Send packet
    int total_len = 4 + payload_len + 2;
    return usb_send(tx_buf, total_len);
}

int poaslink_send_heartbeat(void) {
    uint8_t payload[8];
    
    // Payload: mode + armed + counter (4 bytes)
    payload[0] = vehicle_mode;
    payload[1] = armed;
    
    heartbeat_counter++;
    memcpy(&payload[2], &heartbeat_counter, 4);
    
    // Pad to 8 bytes
    payload[6] = 0;
    payload[7] = 0;
    
    return poaslink_send_packet(MSG_HEARTBEAT, payload, 8);
}

int poaslink_send_attitude(void) {
    if (!is_peripheral_available(g_peripheral_status.imu)) {
        return -1;
    }
    
    float roll, pitch, yaw;
    get_attitude(&roll, &pitch, &yaw);
    
    uint8_t payload[12];
    memcpy(&payload[0], &roll, 4);
    memcpy(&payload[4], &pitch, 4);
    memcpy(&payload[8], &yaw, 4);
    
    return poaslink_send_packet(MSG_ATTITUDE, payload, 12);
}

int poaslink_send_depth(void) {
    if (!is_peripheral_available(g_peripheral_status.barometer)) {
        return -1;
    }
    
    float depth = get_depth();
    
    uint8_t payload[4];
    memcpy(&payload[0], &depth, 4);
    
    return poaslink_send_packet(MSG_DEPTH, payload, 4);
}

int poaslink_send_velocity(void) {
    if (!is_peripheral_available(g_peripheral_status.imu)) {
        return -1;
    }
    
    float vx, vy, vz;
    get_velocity(&vx, &vy, &vz);
    
    uint8_t payload[12];
    memcpy(&payload[0], &vx, 4);
    memcpy(&payload[4], &vy, 4);
    memcpy(&payload[8], &vz, 4);
    
    return poaslink_send_packet(MSG_VELOCITY, payload, 12);
}

int poaslink_send_motor_status(void) {
    if (!is_peripheral_available(g_peripheral_status.pwm)) {
        return -1;
    }
    
    uint16_t pwm_values[8];
    pwm_get_all_motors(pwm_values);
    
    uint8_t payload[16];
    memcpy(payload, pwm_values, 16);
    
    return poaslink_send_packet(MSG_MOTOR_STATUS, payload, 16);
}

int poaslink_send_sensor_raw(void) {
    if (!is_peripheral_available(g_peripheral_status.imu)) {
        return -1;
    }
    
    float ax, ay, az, gx, gy, gz;
    get_accel_raw(&ax, &ay, &az);
    get_gyro_raw(&gx, &gy, &gz);
    
    uint8_t payload[24];
    memcpy(&payload[0], &ax, 4);
    memcpy(&payload[4], &ay, 4);
    memcpy(&payload[8], &az, 4);
    memcpy(&payload[12], &gx, 4);
    memcpy(&payload[16], &gy, 4);
    memcpy(&payload[20], &gz, 4);
    
    return poaslink_send_packet(MSG_SENSOR_RAW, payload, 24);
}
