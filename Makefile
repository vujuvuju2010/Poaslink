# Makefile for Pixhawk 2.4.8 Mixed C/Assembly Firmware

# Toolchain
CC = arm-none-eabi-gcc
AS = arm-none-eabi-as
LD = arm-none-eabi-ld
OBJCOPY = arm-none-eabi-objcopy
OBJDUMP = arm-none-eabi-objdump
SIZE = arm-none-eabi-size

# MCU Settings
MCU = cortex-m4
FPU = -mfpu=fpv4-sp-d16 -mfloat-abi=hard

# Directories
SRC_DIR = src
INC_DIR = include
BUILD_DIR = build
LINKER_DIR = linker

# C Compiler Flags
CFLAGS = -mcpu=$(MCU) \
         -mthumb \
         $(FPU) \
         -O2 \
         -Wall \
         -Wextra \
         -ffunction-sections \
         -fdata-sections \
         -I$(INC_DIR) \
         -DSTM32F427xx \
         -g

# Assembler Flags
ASFLAGS = -mcpu=$(MCU) $(FPU) -mthumb -g

# Linker Flags
LDFLAGS = -T$(LINKER_DIR)/stm32f427.ld \
          -Wl,--gc-sections \
          -Wl,-Map=$(BUILD_DIR)/firmware.map \
          --specs=nosys.specs \
          -nostartfiles

# C source files (migrated from assembly)
C_SOURCES = \
    $(SRC_DIR)/peripheral_status.c \
    $(SRC_DIR)/watchdog.c \
    $(SRC_DIR)/gpio.c \
    $(SRC_DIR)/timer.c \
    $(SRC_DIR)/debug_log.c \
    $(SRC_DIR)/uart.c \
    $(SRC_DIR)/pwm.c \
    $(SRC_DIR)/crc16.c \
    $(SRC_DIR)/calibration.c \
    $(SRC_DIR)/poaslink.c \
    $(SRC_DIR)/pid.c \
    $(SRC_DIR)/safety.c \
    $(SRC_DIR)/control.c \
    $(SRC_DIR)/main.c

# Assembly source files (performance-critical, kept in assembly)
ASM_SOURCES = \
    $(SRC_DIR)/startup.s \
    $(SRC_DIR)/system.s \
    $(SRC_DIR)/usb.s \
    $(SRC_DIR)/usb_descriptors.s \
    $(SRC_DIR)/spi.s \
    $(SRC_DIR)/i2c.s \
    $(SRC_DIR)/mpu6000.s \
    $(SRC_DIR)/ms5611.s \
    $(SRC_DIR)/sensors.s \
    $(SRC_DIR)/sensor_fusion.s \
    $(SRC_DIR)/madgwick.s

# Object files
C_OBJECTS = $(C_SOURCES:$(SRC_DIR)/%.c=$(BUILD_DIR)/%.o)
ASM_OBJECTS = $(ASM_SOURCES:$(SRC_DIR)/%.s=$(BUILD_DIR)/%.o)
OBJECTS = $(C_OBJECTS) $(ASM_OBJECTS)

# Output
TARGET = $(BUILD_DIR)/firmware

# Flash size check (2MB - 16KB bootloader = 2031616 bytes)
MAX_FLASH_SIZE = 2031616

.PHONY: all clean flash size test-control test-core test-peripheral-init test-poaslink

all: $(BUILD_DIR) $(TARGET).elf $(TARGET).bin $(TARGET).hex size

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

# Compile C files
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c | $(BUILD_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

# Assemble assembly files
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.s | $(BUILD_DIR)
	$(AS) $(ASFLAGS) $< -o $@

# Link
$(TARGET).elf: $(OBJECTS)
	$(CC) $(CFLAGS) $(LDFLAGS) $(OBJECTS) -o $@
	$(OBJDUMP) -D $@ > $(TARGET).lst

# Create binary
$(TARGET).bin: $(TARGET).elf
	$(OBJCOPY) -O binary $< $@

# Create hex
$(TARGET).hex: $(TARGET).elf
	$(OBJCOPY) -O ihex $< $@

# Check size
size: $(TARGET).elf
	@echo "=== Firmware Size ==="
	@$(SIZE) $<
	@echo ""
	@echo "Checking flash usage..."
	@FLASH_SIZE=$$($(SIZE) $< | tail -1 | awk '{print $$1}'); \
	echo "Used: $$FLASH_SIZE bytes"; \
	echo "Available: $(MAX_FLASH_SIZE) bytes (after bootloader)"; \
	if [ $$FLASH_SIZE -gt $(MAX_FLASH_SIZE) ]; then \
		echo "ERROR: Firmware too large!"; \
		exit 1; \
	else \
		echo "OK: Firmware fits in flash"; \
	fi

clean:
	rm -rf $(BUILD_DIR)

flash: $(TARGET).bin
	@echo "Flash using: st-flash write $(TARGET).bin 0x08004000"
	@echo "Or use your preferred flashing tool"

# Host-side control system unit tests (Phase 5 checkpoint)
test-control:
	gcc -o /tmp/test_control_system \
	    test_control_system.c \
	    $(SRC_DIR)/pid.c \
	    $(SRC_DIR)/safety.c \
	    $(SRC_DIR)/control.c \
	    test_pwm_stub.c \
	    $(SRC_DIR)/peripheral_status.c \
	    -I$(INC_DIR) -lm -DHOST_TEST
	/tmp/test_control_system

# Host-side POASLink protocol tests (Task 10.8)
test-poaslink:
	gcc -o /tmp/test_poaslink_protocol \
	    test_poaslink_protocol.c \
	    $(SRC_DIR)/poaslink.c \
	    $(SRC_DIR)/crc16.c \
	    $(SRC_DIR)/peripheral_status.c \
	    -I$(INC_DIR) -lm -DHOST_TEST
	/tmp/test_poaslink_protocol

# Host-side peripheral initialization tests (Task 10.2)
test-peripheral-init:
	gcc -o /tmp/test_peripheral_init \
	    test_peripheral_init.c \
	    $(SRC_DIR)/peripheral_status.c \
	    -I$(INC_DIR) -lm -DHOST_TEST
	/tmp/test_peripheral_init

# Host-side core module tests (Phase 2 & 3 checkpoint)
test-core:
	gcc -o /tmp/test_core_modules \
	    test_core_modules.c \
	    $(SRC_DIR)/peripheral_status.c \
	    $(SRC_DIR)/crc16.c \
	    -I$(INC_DIR) -lm -DHOST_TEST
	/tmp/test_core_modules
