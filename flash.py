#!/usr/bin/env python3
"""Simple Pixhawk bootloader flasher for raw binaries"""

import serial
import struct
import time
import sys

# Bootloader protocol commands
SYNC = 0x21
GET_SYNC = 0x21
GET_DEVICE = 0x22
CHIP_ERASE = 0x23
PROG_MULTI = 0x27
READ_MULTI = 0x28
GET_CRC = 0x29
REBOOT = 0x30

INSYNC = 0x12
EOC = 0x20
OK = 0x10

def send_command(ser, cmd, data=b''):
    """Send command to bootloader"""
    ser.write(bytes([cmd]))
    ser.write(data)
    ser.write(bytes([EOC]))
    ser.flush()

def get_sync(ser):
    """Wait for INSYNC response"""
    response = ser.read(1)
    if len(response) == 0 or response[0] != INSYNC:
        return False
    response = ser.read(1)
    if len(response) == 0 or response[0] != OK:
        return False
    return True

def sync_bootloader(ser):
    """Sync with bootloader"""
    for _ in range(5):
        send_command(ser, GET_SYNC)
        if get_sync(ser):
            return True
        time.sleep(0.1)
    return False

def erase_chip(ser):
    """Erase flash"""
    print("Erasing flash...")
    send_command(ser, CHIP_ERASE)
    time.sleep(5)  # Erase takes time
    return get_sync(ser)

def program_flash(ser, firmware_data):
    """Program firmware to flash"""
    print(f"Programming {len(firmware_data)} bytes...")
    
    address = 0x08000000
    chunk_size = 252  # Max chunk size
    
    for offset in range(0, len(firmware_data), chunk_size):
        chunk = firmware_data[offset:offset + chunk_size]
        
        # Pad to 4-byte boundary
        while len(chunk) % 4 != 0:
            chunk += b'\xff'
        
        # Send program command
        data = struct.pack('<I', address + offset)
        data += bytes([len(chunk)])
        data += chunk
        
        send_command(ser, PROG_MULTI, data)
        
        if not get_sync(ser):
            print(f"Failed at offset {offset}")
            return False
        
        if offset % 4096 == 0:
            print(f"  {offset}/{len(firmware_data)} bytes...")
    
    print("Programming complete!")
    return True

def reboot(ser):
    """Reboot into firmware"""
    print("Rebooting...")
    send_command(ser, REBOOT)
    time.sleep(0.5)

def main():
    if len(sys.argv) < 2:
        print("Usage: python3 flash.py <firmware.bin> [port]")
        sys.exit(1)
    
    firmware_file = sys.argv[1]
    port = sys.argv[2] if len(sys.argv) > 2 else '/dev/ttyACM0'
    
    # Read firmware
    print(f"Reading firmware from {firmware_file}...")
    with open(firmware_file, 'rb') as f:
        firmware = f.read()
    
    print(f"Firmware size: {len(firmware)} bytes")
    
    # Open serial port
    print(f"Connecting to {port}...")
    ser = serial.Serial(port, 115200, timeout=1)
    time.sleep(0.5)
    
    # Sync with bootloader
    print("Syncing with bootloader...")
    if not sync_bootloader(ser):
        print("ERROR: Cannot sync with bootloader!")
        print("Make sure Pixhawk is in bootloader mode")
        sys.exit(1)
    
    print("Bootloader detected!")
    
    # Erase
    if not erase_chip(ser):
        print("ERROR: Erase failed!")
        sys.exit(1)
    
    # Program
    if not program_flash(ser, firmware):
        print("ERROR: Programming failed!")
        sys.exit(1)
    
    # Reboot
    reboot(ser)
    
    print("\n✓ Flashing complete!")
    print("Pixhawk should now be running your firmware")
    
    ser.close()

if __name__ == '__main__':
    main()
