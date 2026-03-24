# Makefile for Pixhawk 2.4.8 Assembly Firmware

# Toolchain
AS = arm-none-eabi-as
LD = arm-none-eabi-ld
OBJCOPY = arm-none-eabi-objcopy
OBJDUMP = arm-none-eabi-objdump

# MCU Settings
MCU = cortex-m4
FPU = -mfpu=fpv4-sp-d16 -mfloat-abi=hard

# Directories
SRC_DIR = src
INC_DIR = include
BUILD_DIR = build
LINKER_DIR = linker

# Flags
ASFLAGS = -mcpu=$(MCU) $(FPU) -mthumb -g
LDFLAGS = -T $(LINKER_DIR)/stm32f427.ld -nostdlib

# Source files
ASM_SOURCES = $(wildcard $(SRC_DIR)/*.s)
OBJECTS = $(patsubst $(SRC_DIR)/%.s,$(BUILD_DIR)/%.o,$(ASM_SOURCES))

# Output
TARGET = $(BUILD_DIR)/firmware

.PHONY: all clean flash

all: $(BUILD_DIR) $(TARGET).elf $(TARGET).bin $(TARGET).hex

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(BUILD_DIR)/%.o: $(SRC_DIR)/%.s
	$(AS) $(ASFLAGS) -o $@ $<

$(TARGET).elf: $(OBJECTS)
	$(LD) $(LDFLAGS) -o $@ $^
	$(OBJDUMP) -D $@ > $(TARGET).lst

$(TARGET).bin: $(TARGET).elf
	$(OBJCOPY) -O binary $< $@

$(TARGET).hex: $(TARGET).elf
	$(OBJCOPY) -O ihex $< $@

clean:
	rm -rf $(BUILD_DIR)

flash: $(TARGET).bin
	@echo "Flash using: st-flash write $(TARGET).bin 0x8000000"
	@echo "Or use your preferred flashing tool"

size: $(TARGET).elf
	arm-none-eabi-size $<
