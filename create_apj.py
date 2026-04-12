#!/usr/bin/env python3
"""Create APJ firmware file for PX4 uploader.py and QGroundControl.

The PX4 uploader expects the 'image' field to be zlib-compressed then base64-encoded.
The CRC is calculated on the raw (uncompressed) firmware data.

This script also patches the firmware descriptor at offset 0x19C in the binary
with the actual image size and CRC that the bootloader expects.
"""

import json
import sys
import base64
import struct
import zlib

if len(sys.argv) < 2:
    print("Usage: python3 create_apj.py <firmware.bin>")
    sys.exit(1)

firmware_file = sys.argv[1]

# Read binary
with open(firmware_file, 'rb') as f:
    firmware_data = bytearray(f.read())

# Find firmware descriptor (search for "APDesc00" magic)
DESCRIPTOR_MAGIC = b'APDesc00'
descriptor_offset = firmware_data.find(DESCRIPTOR_MAGIC)

if descriptor_offset == -1:
    print(f"ERROR: Firmware descriptor magic 'APDesc00' not found in binary")
    sys.exit(1)

print(f"Found firmware descriptor at offset 0x{descriptor_offset:X}")

# Calculate image size (exclude padding at end)
image_size = len(firmware_data)

# Calculate CRC32 over the entire firmware (bootloader checks this)
firmware_crc = zlib.crc32(firmware_data) & 0xFFFFFFFF

# Patch the descriptor with actual size and CRC
# Descriptor layout: magic(8) + size(4) + reserved(4) + crc(4) + reserved(12)
struct.pack_into('<I', firmware_data, descriptor_offset + 8, image_size)   # image_size at +8
struct.pack_into('<I', firmware_data, descriptor_offset + 16, firmware_crc) # image_crc at +16

print(f"Patched firmware descriptor:")
print(f"  Offset: 0x{descriptor_offset:X}")
print(f"  Image size: {image_size} bytes (0x{image_size:X})")
print(f"  Image CRC: 0x{firmware_crc:08X}")

# Write patched firmware back
with open(firmware_file, 'wb') as f:
    f.write(firmware_data)

# Pad to 4-byte boundary (uploader.py requirement)
pad = (4 - (len(firmware_data) % 4)) % 4
firmware_data += b'\xff' * pad

# CRC32 on raw firmware (for APJ metadata)
apj_crc = zlib.crc32(firmware_data) & 0xFFFFFFFF

# Compress then base64 encode (standard PX4 format)
compressed = zlib.compress(bytes(firmware_data), 9)
encoded = base64.b64encode(compressed).decode('ascii')

# Create APJ metadata
apj = {
    "magic": "APJFWv1",
    "board_id": 9,          # Pixhawk 1 / 2.4.8
    "board_revision": 0,
    "image_offset": 16384,  # 0x4000 — bootloader occupies first 16 KB
    "image_size": len(firmware_data),
    "image_maxsize": 2088960,
    "image": encoded,       # zlib-compressed then base64-encoded
    "image_crc": apj_crc,
    "description": "POASLink Flight Controller",
    "summary": "Custom firmware with POASLink protocol",
    "manufacturer": "Custom",
    "product": "POASLink-FC",
    "git_identity": "custom-poaslink",
    "fw_version": "1.0.0",
}

output_file = firmware_file.replace('.bin', '.apj')

with open(output_file, 'w') as f:
    json.dump(apj, f, indent=2)

print(f"\nCreated {output_file}")
print(f"Firmware size: {len(firmware_data)} bytes (padded)")
print(f"APJ CRC32: 0x{apj_crc:08X}")
print(f"APJ file: {len(json.dumps(apj))} bytes")
print("\n=== Flash with uploader.py ===")
print(f"python3 uploader.py --port /dev/ttyACM0 {output_file}")
print("\n=== OR Flash with QGroundControl ===")
print("1. Open QGC → Vehicle Setup → Firmware")
print("2. Unplug Pixhawk, click Advanced → Custom firmware file")
print(f"3. Select: {output_file}")
print("4. Plug in Pixhawk when prompted")
