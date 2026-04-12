#!/usr/bin/env python3
"""Check if any data is coming from USB"""

import serial
import sys
import time

port = sys.argv[1] if len(sys.argv) > 1 else '/dev/ttyACM0'

print(f"Opening {port}...")
try:
    ser = serial.Serial(port, 115200, timeout=0.1)
except Exception as e:
    print(f"ERROR: {e}")
    sys.exit(1)

print("Listening for any data (10 seconds)...")
print("Press Ctrl+C to stop\n")

start_time = time.time()
byte_count = 0

try:
    while time.time() - start_time < 10:
        data = ser.read(100)
        if len(data) > 0:
            byte_count += len(data)
            print(f"RX ({len(data)} bytes): {data.hex()}")
            # Try to decode as ASCII
            try:
                text = data.decode('ascii', errors='ignore')
                if text.strip():
                    print(f"  ASCII: {text}")
            except:
                pass
        time.sleep(0.1)
except KeyboardInterrupt:
    pass

print(f"\nTotal bytes received: {byte_count}")

if byte_count == 0:
    print("\n⚠ No data received!")
    print("Possible issues:")
    print("1. Firmware not running (check if LED is blinking)")
    print("2. USB CDC not initialized")
    print("3. Firmware crashed during startup")
    print("\nTry checking UART1 output if you have a USB-serial adapter")
else:
    print("\n✓ Device is sending data!")

ser.close()
