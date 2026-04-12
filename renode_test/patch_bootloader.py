#!/usr/bin/env python3
"""Patch PX4 bootloader to skip peripheral wait loops"""

import sys

# Read bootloader binary
with open('renode_test/PX4-Bootloader/build/px4fmuv3_bl/px4fmuv3_bl.bin', 'rb') as f:
    data = bytearray(f.read())

# Patch locations (offset from 0x08000000)
patches = [
    (0x11AA, b'\x00\xbf'),  # NOP at clock wait loop
    (0x1E46, b'\x00\xbf'),  # NOP at USB wait loop  
    (0x0F9C, b'\x00\xbf'),  # NOP at another clock check
]

print("Patching bootloader...")
for offset, patch in patches:
    print(f"  Patching offset 0x{offset:04X}")
    data[offset:offset+len(patch)] = patch

# Write patched bootloader
with open('renode_test/px4fmuv3_bl_patched.bin', 'wb') as f:
    f.write(data)

print("Patched bootloader saved to renode_test/px4fmuv3_bl_patched.bin")
