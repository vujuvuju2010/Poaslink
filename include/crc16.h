#ifndef CRC16_H
#define CRC16_H

#include <stdint.h>
#include <stddef.h>

/* CRC-16-CCITT calculation */

/* CRC-16-CCITT polynomial and initial value */
#define CRC16_POLY  0x1021
#define CRC16_INIT  0xFFFF

/**
 * Calculate CRC-16-CCITT checksum
 * Uses polynomial 0x1021 with initial value 0xFFFF
 * 
 * @param data Pointer to data buffer
 * @param length Number of bytes to process
 * @return 16-bit CRC value
 */
uint16_t crc16_calculate(const uint8_t* data, size_t length);

/**
 * Calculate CRC-16-CCITT using lookup table (faster)
 * Uses polynomial 0x1021 with initial value 0xFFFF
 * 
 * @param data Pointer to data buffer
 * @param length Number of bytes to process
 * @return 16-bit CRC value
 */
uint16_t crc16_calculate_fast(const uint8_t* data, size_t length);

#endif // CRC16_H
