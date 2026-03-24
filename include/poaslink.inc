/* POASLink Protocol Definitions */

/* Packet structure:
 * [START] [LEN] [MSG_ID] [PAYLOAD...] [CRC16]
 * START: 0xAA 0x55 (2 bytes)
 * LEN: Payload length (1 byte)
 * MSG_ID: Message type (1 byte)
 * PAYLOAD: Variable length data
 * CRC16: Checksum (2 bytes)
 */

/* Protocol constants */
.equ POASLINK_START_BYTE1,      0xAA
.equ POASLINK_START_BYTE2,      0x55
.equ POASLINK_MAX_PAYLOAD,      255
.equ POASLINK_HEADER_SIZE,      4
.equ POASLINK_CRC_SIZE,         2

/* Message IDs - Vehicle to Ground Control */
.equ MSG_HEARTBEAT,             0x01
.equ MSG_ATTITUDE,              0x02
.equ MSG_DEPTH,                 0x03
.equ MSG_VELOCITY,              0x04
.equ MSG_MOTOR_STATUS,          0x05
.equ MSG_SENSOR_RAW,            0x06
.equ MSG_SYSTEM_STATUS,         0x07

/* Message IDs - Ground Control to Vehicle */
.equ MSG_CMD_ARM,               0x10
.equ MSG_CMD_DISARM,            0x11
.equ MSG_CMD_MANUAL_CONTROL,    0x12
.equ MSG_CMD_SET_MODE,          0x13
.equ MSG_CMD_SET_DEPTH,         0x14
.equ MSG_CMD_CALIBRATE,         0x15
.equ MSG_CMD_MOTOR_DIRECT,      0x16

/* Vehicle modes */
.equ MODE_DISARMED,             0x00
.equ MODE_MANUAL,               0x01
.equ MODE_STABILIZE,            0x02
.equ MODE_DEPTH_HOLD,           0x03
.equ MODE_AUTO,                 0x04

/* Packet buffer size */
.equ POASLINK_BUFFER_SIZE,      512
