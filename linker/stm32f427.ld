/* Linker script for STM32F427VIT6 (Pixhawk 2.4.8) */
MEMORY
{
    FLASH (rx)  : ORIGIN = 0x08004000, LENGTH = 2032K
    RAM (rwx)   : ORIGIN = 0x20000000, LENGTH = 192K
    CCRAM (rwx) : ORIGIN = 0x10000000, LENGTH = 64K
}
ENTRY(Reset_Handler)
SECTIONS
{
    .isr_vector :
    {
        KEEP(*(.isr_vector))
        . = ALIGN(4);
    } > FLASH

    .firmware_descriptor :
    {
        KEEP(*(.firmware_descriptor))
        . = ALIGN(4);
    } > FLASH

    .text :
    {
        *(.text.Reset_Handler)
        *(.text*)
        *(.rodata*)
        . = ALIGN(4);
    } > FLASH

    .data :
    {
        _sdata = .;
        *(.data*)
        . = ALIGN(4);
        _edata = .;
    } > RAM AT > FLASH
    _sidata = LOADADDR(.data);

    .bss :
    {
        _sbss = .;
        *(.bss*)
        *(COMMON)
        . = ALIGN(4);
        _ebss = .;
    } > RAM

    .heap :
    {
        . = ALIGN(4);
        end = .;
        _end = .;
        __end__ = .;
    } > RAM

    _estack = 0x20030000;
}