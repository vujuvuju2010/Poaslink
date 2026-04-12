# Bugfix Requirements Document

## Introduction

The STM32F427-based firmware fails to boot properly after the bootloader handoff, resulting in USB device disappearance after approximately 3 seconds and no LED activity. Analysis reveals that the Reset_Handler in src/startup.s never calls SystemInit, leaving the system clock unconfigured, peripherals uninitialized, and interrupts permanently disabled. This causes the firmware to run on the default 16MHz HSI clock without proper USB clock configuration, leading to USB enumeration failure and system instability.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN Reset_Handler executes THEN the system never calls SystemInit, leaving clocks unconfigured at default 16MHz HSI

1.2 WHEN Reset_Handler executes THEN the system disables interrupts with `cpsid i` and never re-enables them

1.3 WHEN the firmware attempts to initialize USB THEN the system fails USB enumeration because the 48MHz USB clock is not configured

1.4 WHEN the firmware runs without SystemInit THEN the system operates on the slow 16MHz HSI clock instead of the configured 168MHz PLL clock

1.5 WHEN peripheral initialization code executes THEN the system may access peripherals with incorrect clock configurations, causing unpredictable behavior

1.6 WHEN the LED toggle code executes THEN the system may not show visible LED activity due to timing issues from incorrect clock speed

### Expected Behavior (Correct)

2.1 WHEN Reset_Handler executes THEN the system SHALL call SystemInit before calling main to configure clocks and peripherals

2.2 WHEN SystemInit completes successfully THEN the system SHALL re-enable interrupts before calling main

2.3 WHEN SystemInit configures the PLL THEN the system SHALL establish the 168MHz system clock and 48MHz USB clock

2.4 WHEN USB initialization occurs THEN the system SHALL successfully enumerate as a USB device and remain visible to the host

2.5 WHEN the main loop executes THEN the system SHALL toggle the LED at the expected rate with proper timing

2.6 WHEN the watchdog is configured THEN the system SHALL use the maximum timeout to prevent premature resets during initialization

### Unchanged Behavior (Regression Prevention)

3.1 WHEN Reset_Handler copies the .data section THEN the system SHALL CONTINUE TO correctly initialize RAM data from flash

3.2 WHEN Reset_Handler zeros the .bss section THEN the system SHALL CONTINUE TO properly clear uninitialized variables

3.3 WHEN Reset_Handler sets VTOR to 0x08004000 THEN the system SHALL CONTINUE TO use the correct vector table offset for PX4 bootloader compatibility

3.4 WHEN the watchdog is kicked during Reset_Handler THEN the system SHALL CONTINUE TO prevent watchdog resets during boot

3.5 WHEN main() is called THEN the system SHALL CONTINUE TO execute the main application loop

3.6 WHEN the firmware descriptor is placed at offset 0x19C THEN the system SHALL CONTINUE TO maintain PX4 bootloader compatibility
