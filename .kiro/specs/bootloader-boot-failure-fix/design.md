# Bootloader Boot Failure Fix - Bugfix Design

## Overview

The STM32F427 firmware fails to boot after bootloader handoff because Reset_Handler never calls SystemInit, leaving the system clock unconfigured at 16MHz HSI and interrupts permanently disabled. This causes USB enumeration failure and system instability. The fix requires integrating the existing SystemInit function into Reset_Handler between BSS initialization and the main() call, ensuring proper clock configuration (168MHz PLL with 48MHz USB clock) and interrupt enablement before application code executes.

## Glossary

- **Bug_Condition (C)**: The condition that triggers the bug - when Reset_Handler executes without calling SystemInit
- **Property (P)**: The desired behavior - system clocks configured to 168MHz, USB clock at 48MHz, interrupts enabled before main()
- **Preservation**: Existing bootloader compatibility, data/BSS initialization, VTOR setup, and watchdog handling that must remain unchanged
- **Reset_Handler**: The entry point function in `src/startup.s` that executes after bootloader handoff
- **SystemInit**: The function in `src/system.s` that configures system clocks, enables peripherals, and sets up the FPU
- **VTOR**: Vector Table Offset Register - must be set to 0x08004000 for PX4 bootloader compatibility
- **HSE**: High Speed External oscillator (8MHz crystal on Pixhawk)
- **PLL**: Phase-Locked Loop - multiplies HSE to generate 168MHz system clock and 48MHz USB clock
- **IWDG**: Independent Watchdog - must be configured with maximum timeout to prevent resets during initialization

## Bug Details

### Bug Condition

The bug manifests when Reset_Handler executes after bootloader handoff. The Reset_Handler initializes data sections and sets VTOR correctly, but never calls SystemInit before jumping to main(). This leaves the system in an unconfigured state with the default 16MHz HSI clock, no USB clock, and interrupts permanently disabled.

**Formal Specification:**
```
FUNCTION isBugCondition(executionPath)
  INPUT: executionPath of type BootSequence
  OUTPUT: boolean
  
  RETURN executionPath.Reset_Handler_executed == true
         AND executionPath.SystemInit_called == false
         AND executionPath.main_called == true
         AND systemState.clock_frequency == 16MHz
         AND systemState.interrupts_enabled == false
END FUNCTION
```

### Examples

- **Boot Sequence**: Bootloader transfers control → Reset_Handler executes → .data copied → .bss zeroed → VTOR set → main() called → USB init fails (Expected: SystemInit called between VTOR and main)
- **USB Enumeration**: USB peripheral initialized in main() → USB clock not configured → Device enumerates briefly → Disappears after 3 seconds (Expected: 48MHz USB clock configured by SystemInit)
- **LED Toggle**: main() toggles LED with 1M cycle delay → Running at 16MHz instead of 168MHz → LED timing off by 10.5x (Expected: LED toggles at correct rate with 168MHz clock)
- **Interrupt Handling**: USB interrupt fires → Interrupts disabled by cpsid i → Handler never executes → USB communication fails (Expected: Interrupts enabled by SystemInit)

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- .data section copy from flash to RAM must continue to work exactly as before
- .bss section zeroing must continue to work exactly as before
- VTOR must continue to be set to 0x08004000 for PX4 bootloader compatibility
- Watchdog must continue to be kicked during Reset_Handler to prevent resets
- main() must continue to be called as the application entry point
- Firmware descriptor at offset 0x19C must remain intact for bootloader compatibility

**Scope:**
All inputs that do NOT involve the boot sequence (i.e., normal runtime operation after successful boot) should be completely unaffected by this fix. This includes:
- Normal application execution in main()
- Peripheral operations (GPIO, USB, UART, I2C, SPI)
- Interrupt handling after boot completes
- Watchdog kicking during runtime

## Hypothesized Root Cause

Based on the bug description and code analysis, the root cause is clear:

1. **Missing SystemInit Call**: Reset_Handler never calls SystemInit between BSS initialization and main()
   - The SystemInit function exists in src/system.s and is properly implemented
   - Reset_Handler jumps directly from BSS zeroing to main() without clock configuration
   - This is a simple omission in the boot sequence

2. **Interrupts Never Re-enabled**: Reset_Handler disables interrupts with `cpsid i` but never re-enables them
   - The comment "/* Keep interrupts disabled */" indicates this was intentional but incorrect
   - SystemInit should re-enable interrupts with `cpsie i` after clock configuration

3. **Clock Configuration Dependency**: USB and other peripherals depend on proper clock setup
   - USB requires 48MHz clock from PLL (configured via PLLQ divider)
   - System expects 168MHz for proper timing and peripheral operation
   - Without SystemInit, system runs on default 16MHz HSI

4. **Watchdog Timeout Risk**: SystemInit takes time to configure clocks (PLL lock wait)
   - Current watchdog configuration may timeout during SystemInit execution
   - SystemInit already includes watchdog configuration with maximum timeout

## Correctness Properties

Property 1: Bug Condition - SystemInit Called During Boot

_For any_ boot sequence where Reset_Handler executes, the fixed Reset_Handler SHALL call SystemInit after BSS initialization and before calling main(), resulting in the system clock configured to 168MHz, USB clock at 48MHz, and interrupts enabled.

**Validates: Requirements 2.1, 2.2, 2.3, 2.4, 2.5, 2.6**

Property 2: Preservation - Boot Sequence Initialization

_For any_ boot sequence, the fixed Reset_Handler SHALL continue to perform .data copy, .bss zeroing, VTOR setup, and watchdog kicking exactly as the original Reset_Handler, preserving all existing bootloader compatibility and initialization behavior.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6**

## Fix Implementation

### Changes Required

The fix is straightforward and requires minimal changes to Reset_Handler.

**File**: `src/startup.s`

**Function**: `Reset_Handler`

**Specific Changes**:

1. **Add SystemInit Call**: Insert `bl SystemInit` after BSS zeroing and watchdog kick, before calling main()
   - Location: After the second watchdog kick (line ~60), before the "Call main" comment
   - This ensures clocks are configured before application code runs

2. **Remove "Keep interrupts disabled" Comment**: Delete the misleading comment
   - SystemInit will handle interrupt enablement after clock configuration
   - The comment suggests this was intentional, but it's incorrect

3. **Ensure SystemInit Re-enables Interrupts**: Verify SystemInit includes `cpsie i` before returning
   - SystemInit should enable interrupts after all clock configuration is complete
   - This allows USB and other interrupt-driven peripherals to function

4. **Verify Watchdog Configuration**: Ensure SystemInit's watchdog configuration provides sufficient timeout
   - SystemInit already configures IWDG with prescaler /256 and reload value 0xFFF
   - This provides approximately 26 seconds timeout, sufficient for PLL lock and initialization

**Modified Boot Sequence**:
```
Reset_Handler:
  1. Kick watchdog
  2. Disable interrupts (cpsid i)
  3. Set VTOR to 0x08004000
  4. Copy .data section
  5. Zero .bss section
  6. Kick watchdog
  7. Call SystemInit  ← NEW
  8. Call main()
  9. Hang if main returns
```

**File**: `src/system.s`

**Function**: `SystemInit`

**Specific Changes**:

5. **Add Interrupt Enable**: Insert `cpsie i` before the final `pop {r4, pc}` instruction
   - This re-enables interrupts after all clock and peripheral configuration is complete
   - Ensures USB and other interrupt-driven code can function properly

## Testing Strategy

### Validation Approach

The testing strategy follows a two-phase approach: first, surface counterexamples that demonstrate the bug on unfixed code (exploratory testing), then verify the fix works correctly and preserves existing behavior (fix and preservation checking).

### Exploratory Bug Condition Checking

**Goal**: Surface counterexamples that demonstrate the bug BEFORE implementing the fix. Confirm that the root cause is the missing SystemInit call. If we refute, we will need to re-hypothesize.

**Test Plan**: Use Renode emulation to boot the UNFIXED firmware and observe the failure. Monitor RCC registers, clock frequencies, interrupt status, and USB enumeration. Run these tests on the UNFIXED code to observe failures and confirm the root cause.

**Test Cases**:
1. **Clock Configuration Test**: Boot firmware and read RCC_CFGR to check system clock source (will show HSI instead of PLL on unfixed code)
2. **USB Clock Test**: Boot firmware and read RCC_PLLCFGR to check PLLQ configuration (will show unconfigured on unfixed code)
3. **Interrupt Status Test**: Boot firmware and read PRIMASK register to check interrupt enable status (will show disabled on unfixed code)
4. **USB Enumeration Test**: Boot firmware and monitor USB device visibility (will disappear after 3 seconds on unfixed code)

**Expected Counterexamples**:
- RCC_CFGR.SWS shows HSI (00) instead of PLL (10), confirming clock not configured
- PRIMASK shows interrupts disabled (1) instead of enabled (0)
- USB device disappears from host after brief enumeration attempt
- Possible causes: SystemInit never called, interrupts never re-enabled, clock configuration skipped

### Fix Checking

**Goal**: Verify that for all boot sequences, the fixed Reset_Handler calls SystemInit and properly configures the system.

**Pseudocode:**
```
FOR ALL bootSequence WHERE isBugCondition(bootSequence) DO
  result := Reset_Handler_fixed(bootSequence)
  ASSERT SystemInit_was_called(result)
  ASSERT system_clock_is_168MHz(result)
  ASSERT usb_clock_is_48MHz(result)
  ASSERT interrupts_enabled(result)
  ASSERT usb_device_visible(result)
END FOR
```

### Preservation Checking

**Goal**: Verify that for all boot sequences, the fixed Reset_Handler continues to perform all existing initialization steps correctly.

**Pseudocode:**
```
FOR ALL bootSequence DO
  result_original := Reset_Handler_original(bootSequence)
  result_fixed := Reset_Handler_fixed(bootSequence)
  
  ASSERT data_section_identical(result_original, result_fixed)
  ASSERT bss_section_identical(result_original, result_fixed)
  ASSERT VTOR_identical(result_original, result_fixed)
  ASSERT watchdog_kicked_identically(result_original, result_fixed)
  ASSERT main_called_identically(result_original, result_fixed)
END FOR
```

**Testing Approach**: Property-based testing is challenging for embedded boot sequences, so we use systematic unit testing with Renode emulation. We verify that all initialization steps produce identical results except for the added SystemInit call.

**Test Plan**: Boot the UNFIXED code and capture register states after each initialization step. Then boot the FIXED code and verify all non-clock registers match the unfixed behavior.

**Test Cases**:
1. **Data Section Preservation**: Verify .data section contents are identical after boot on both unfixed and fixed code
2. **BSS Section Preservation**: Verify .bss section is properly zeroed on both unfixed and fixed code
3. **VTOR Preservation**: Verify VTOR is set to 0x08004000 on both unfixed and fixed code
4. **Watchdog Preservation**: Verify watchdog is kicked at the same points on both unfixed and fixed code

### Unit Tests

- Test that SystemInit is called exactly once during boot sequence
- Test that system clock switches to PLL (168MHz) after SystemInit
- Test that USB clock is configured to 48MHz after SystemInit
- Test that interrupts are enabled after SystemInit returns
- Test that .data section is correctly copied before SystemInit
- Test that .bss section is correctly zeroed before SystemInit
- Test that VTOR is set to 0x08004000 before SystemInit
- Test that watchdog is kicked before and after critical sections

### Property-Based Tests

Property-based testing is not applicable for this bugfix because:
- Boot sequence is deterministic with no variable inputs
- Hardware initialization has fixed register sequences
- Emulation environment (Renode) provides deterministic behavior
- The bug condition is a single execution path (boot), not a range of inputs

Instead, we use comprehensive unit tests with Renode emulation to verify the boot sequence.

### Integration Tests

- Test full boot sequence from bootloader handoff to main loop execution
- Test USB device enumeration and persistence over 10+ seconds
- Test LED toggle timing to verify 168MHz clock is active
- Test that firmware continues to run without watchdog resets
- Test that USB communication works after boot (send/receive data)
- Test that all peripherals initialize correctly with proper clocks
