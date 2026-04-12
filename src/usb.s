/* USB CDC (Virtual COM Port) for computer connection */

.syntax unified
.cpu cortex-m4
.thumb

.include "include/stm32f427.inc"
.include "include/usb_regs.inc"

/* USB RX/TX Buffers */
.section .bss
.align 4
usb_rx_buffer:      .space 512
usb_tx_buffer:      .space 512
usb_rx_head:        .space 4
usb_rx_tail:        .space 4
usb_configured:     .space 4

/* CDC Line Coding (115200 8N1) */
.section .rodata
.align 4
cdc_line_coding:
    .word 115200        /* dwDTERate: 115200 baud */
    .byte 0             /* bCharFormat: 1 stop bit */
    .byte 0             /* bParityType: None */
    .byte 8             /* bDataBits: 8 bits */

.section .text.usb_init
.global usb_init
.type usb_init, %function
usb_init:
    push {r4-r6, lr}

    /* CRITICAL: Soft disconnect from bootloader USB first */
    ldr r4, =USB_OTG_FS_BASE
    ldr r0, =USB_OTG_DCTL
    ldr r1, [r0]
    orr r1, r1, #(1 << 1)  /* Set SDIS (soft disconnect) */
    str r1, [r0]
    
    /* Wait for disconnect to complete - need longer at 168MHz */
    ldr r0, =2000000  /* ~12ms at 168MHz */
disconnect_delay:
    subs r0, r0, #1
    bne disconnect_delay
    
    /* Disable USB OTG FS clock to fully reset */
    ldr r0, =RCC_AHB2ENR
    ldr r1, [r0]
    bic r1, r1, #(1 << 7)  /* Clear OTGFSEN */
    str r1, [r0]
    
    /* Short delay */
    ldr r0, =100000
clock_off_delay:
    subs r0, r0, #1
    bne clock_off_delay

    /* Re-enable USB OTG FS clock */
    ldr r0, =RCC_AHB2ENR
    ldr r1, [r0]
    orr r1, r1, #(1 << 7)  /* OTGFSEN */
    str r1, [r0]

    /* Configure USB pins: PA11 (DM), PA12 (DP) */
    ldr r0, =GPIOA_BASE
    ldr r1, [r0, #GPIO_MODER]
    bic r1, r1, #(0xF << 22)
    orr r1, r1, #(0xA << 22)  /* Alternate function */
    str r1, [r0, #GPIO_MODER]
    
    /* Set AF10 (USB OTG FS) */
    ldr r1, [r0, #GPIO_AFRH]
    bic r1, r1, #(0xFF << 12)
    orr r1, r1, #(0xAA << 12)
    str r1, [r0, #GPIO_AFRH]

    /* Core USB initialization */
    ldr r4, =USB_OTG_FS_BASE
    
    /* Skip soft reset - ArduSub/ChibiOS doesn't do it either */
    /* Bootloader already reset USB, just reconfigure */

    /* Configure as device mode */
    ldr r0, =USB_OTG_GUSBCFG
    ldr r1, [r0]
    bic r1, r1, #(1 << 29)  /* Force device mode */
    orr r1, r1, #(1 << 30)
    str r1, [r0]

    /* Set device speed to Full Speed */
    ldr r0, =USB_OTG_DCFG
    ldr r1, =0x03  /* Full speed using internal FS PHY */
    str r1, [r0]

    /* Configure RX FIFO size (128 words) */
    ldr r0, =USB_OTG_GRXFSIZ
    ldr r1, =128
    str r1, [r0]
    
    /* Configure TX FIFO 0 (EP0): Start=128, Depth=64 */
    ldr r0, =USB_OTG_GNPTXFSIZ
    ldr r1, =(64 << 16) | 128
    str r1, [r0]
    
    /* Configure TX FIFO 2 (EP2 IN): Start=192, Depth=64 */
    ldr r0, =USB_OTG_DIEPTXF2
    ldr r1, =(64 << 16) | 192
    str r1, [r0]

    /* Enable VBUS sensing and power down */
    ldr r0, =USB_OTG_GCCFG
    ldr r1, =0x00050000  /* PWRDWN + VBUSBSEN */
    str r1, [r0]

    /* Enable USB interrupts (mask SOF to avoid spam) */
    ldr r0, =USB_OTG_GINTMSK
    ldr r1, =(1 << 12)  /* USBRST */
    orr r1, r1, #(1 << 13)  /* ENUMDNE */
    orr r1, r1, #(1 << 4)   /* RXFLVL */
    orr r1, r1, #(1 << 18)  /* IEPINT */
    orr r1, r1, #(1 << 19)  /* OEPINT */
    /* Note: NOT enabling SOF (bit 3) to avoid interrupt spam */
    str r1, [r0]
    
    /* Enable endpoint interrupts */
    ldr r0, =USB_OTG_DAINTMSK
    ldr r1, =0x00070007  /* EP0, EP1, EP2 IN and OUT */
    str r1, [r0]
    
    /* Enable transfer complete interrupts */
    ldr r0, =USB_OTG_DIEPMSK
    ldr r1, =(1 << 0)  /* XFRCM */
    str r1, [r0]
    
    ldr r0, =USB_OTG_DOEPMSK
    ldr r1, =(1 << 0)  /* XFRCM */
    str r1, [r0]
    
    /* Enable global interrupt */
    ldr r0, =USB_OTG_GAHBCFG
    ldr r1, =(1 << 0)  /* GINT */
    str r1, [r0]
    
    /* Enable USB OTG FS interrupt in NVIC (IRQ 67) */
    ldr r0, =0xE000E108  /* NVIC_ISER2 */
    ldr r1, =(1 << 3)
    str r1, [r0]

    /* Connect device */
    ldr r0, =USB_OTG_DCTL
    ldr r1, [r0]
    bic r1, r1, #(1 << 1)  /* Clear soft disconnect */
    str r1, [r0]

    /* Initialize buffer pointers */
    ldr r0, =usb_rx_head
    mov r1, #0
    str r1, [r0]
    ldr r0, =usb_rx_tail
    str r1, [r0]
    ldr r0, =usb_configured
    str r1, [r0]

    pop {r4-r6, pc}
.size usb_init, .-usb_init

/* Send data over USB CDC */
.section .text.usb_send
.global usb_send
.type usb_send, %function
usb_send:
    /* r0 = data pointer, r1 = length */
    push {r4-r7, lr}
    
    /* Check if USB is configured */
    ldr r2, =usb_configured
    ldr r2, [r2]
    cmp r2, #0
    beq usb_send_exit
    
    /* Save parameters */
    mov r4, r0  /* Data pointer */
    mov r5, r1  /* Length */
    
    /* Check if length is valid */
    cmp r5, #0
    beq usb_send_exit
    cmp r5, #64  /* Max packet size for FS */
    bgt usb_send_exit
    
    /* Wait for IN endpoint 2 to be ready */
    ldr r6, =USB_OTG_DIEPCTL2
    mov r0, #10000  /* Timeout */
wait_in_ready:
    ldr r1, [r6]
    tst r1, #(1 << 31)  /* EPENA */
    beq ep2_ready
    subs r0, r0, #1
    bne wait_in_ready
    b usb_send_exit  /* Timeout */
    
ep2_ready:
    /* Set transfer size for EP2 IN */
    ldr r0, =USB_OTG_DIEPTSIZ2
    mov r1, r5
    orr r1, r1, #(1 << 19)  /* Packet count = 1 */
    str r1, [r0]
    
    /* Enable endpoint 2 IN */
    ldr r0, =USB_OTG_DIEPCTL2
    ldr r1, [r0]
    orr r1, r1, #(1 << 31)  /* EPENA */
    orr r1, r1, #(1 << 26)  /* CNAK */
    str r1, [r0]
    
    /* Write data to FIFO 2 */
    ldr r6, =USB_OTG_FS_BASE
    add r6, r6, #0x2000  /* FIFO 2 offset */
    
    /* Pack bytes into words */
    mov r7, #0
write_fifo_loop:
    cmp r7, r5
    bge usb_send_exit
    
    /* Pack up to 4 bytes */
    mov r1, #0
    ldrb r2, [r4, r7]
    orr r1, r1, r2
    add r7, r7, #1
    
    cmp r7, r5
    bge write_word
    ldrb r2, [r4, r7]
    orr r1, r1, r2, lsl #8
    add r7, r7, #1
    
    cmp r7, r5
    bge write_word
    ldrb r2, [r4, r7]
    orr r1, r1, r2, lsl #16
    add r7, r7, #1
    
    cmp r7, r5
    bge write_word
    ldrb r2, [r4, r7]
    orr r1, r1, r2, lsl #24
    add r7, r7, #1
    
write_word:
    str r1, [r6]
    b write_fifo_loop
    
usb_send_exit:
    pop {r4-r7, pc}
.size usb_send, .-usb_send

/* Receive data from USB CDC */
.section .text.usb_receive
.global usb_receive
.type usb_receive, %function
usb_receive:
    /* r0 = buffer pointer, r1 = max length */
    /* Returns: r0 = bytes received */
    push {r4-r8, lr}
    
    mov r4, r0  /* Save buffer pointer */
    mov r5, r1  /* Save max length */
    
    /* Check if USB configured */
    ldr r0, =usb_configured
    ldr r0, [r0]
    cmp r0, #0
    beq no_data
    
    /* Check how much data is in circular buffer */
    ldr r0, =usb_rx_head
    ldr r1, [r0]
    ldr r0, =usb_rx_tail
    ldr r2, [r0]
    
    /* Calculate available bytes */
    sub r7, r1, r2
    movw r3, #0x1FF
    and r7, r7, r3  /* Wrap at 512 */
    
    cmp r7, #0
    beq no_data
    
    /* Limit to max length */
    cmp r7, r5
    it gt
    movgt r7, r5
    
    /* Copy from circular buffer */
    ldr r0, =usb_rx_buffer
    mov r8, #0
    
copy_from_buffer:
    cmp r8, r7
    bge read_done
    
    ldrb r3, [r0, r2]
    strb r3, [r4, r8]
    add r2, r2, #1
    movw r3, #0x1FF
    and r2, r2, r3
    add r8, r8, #1
    b copy_from_buffer
    
read_done:
    /* Update tail */
    ldr r0, =usb_rx_tail
    str r2, [r0]
    
    mov r0, r7  /* Return bytes received */
    b usb_receive_exit
    
no_data:
    mov r0, #0
    
usb_receive_exit:
    pop {r4-r8, pc}
.size usb_receive, .-usb_receive

/* Check if USB is connected and configured */
.section .text.usb_is_connected
.global usb_is_connected
.type usb_is_connected, %function
usb_is_connected:
    ldr r0, =usb_configured
    ldr r0, [r0]
    bx lr
.size usb_is_connected, .-usb_is_connected


/* USB Interrupt Handler */
.section .text.OTG_FS_IRQHandler
.global OTG_FS_IRQHandler
.type OTG_FS_IRQHandler, %function
OTG_FS_IRQHandler:
    /* CRITICAL: Save ALL context including FPU
     * This interrupt can fire during flight control calculations
     * Corrupting FPU registers = instant crash
     */
    push {r4-r11, lr}
    vpush {s0-s15}
    vpush {s16-s31}
    vmrs r4, FPSCR
    push {r4}
    
    /* Kick watchdog in interrupt */
    bl watchdog_kick
    
    /* Read interrupt status */
    ldr r4, =USB_OTG_GINTSTS
    ldr r5, [r4]
    
    /* Check for reset */
    tst r5, #(1 << 12)  /* USBRST */
    beq check_enum_done
    
    /* Handle USB reset */
    bl usb_handle_reset
    ldr r0, =(1 << 12)
    str r0, [r4]  /* Clear flag */
    
check_enum_done:
    /* Check for enumeration done */
    tst r5, #(1 << 13)  /* ENUMDNE */
    beq check_rx_fifo
    
    /* Handle enumeration */
    bl usb_handle_enum_done
    ldr r0, =(1 << 13)
    str r0, [r4]
    
check_rx_fifo:
    /* Check for RX FIFO non-empty */
    tst r5, #(1 << 4)  /* RXFLVL */
    beq check_sof
    
    /* Handle received data */
    bl usb_handle_rx_fifo

check_sof:
    /* Clear SOF if it fired (we don't use it but need to clear) */
    tst r5, #(1 << 3)  /* SOF */
    beq irq_exit
    ldr r0, =(1 << 3)
    str r0, [r4]
    
irq_exit:
    /* Restore FPU context */
    pop {r4}
    vmsr FPSCR, r4
    vpop {s16-s31}
    vpop {s0-s15}
    pop {r4-r11, pc}
.size OTG_FS_IRQHandler, .-OTG_FS_IRQHandler

/* Handle USB reset event */
.section .text.usb_handle_reset
.type usb_handle_reset, %function
usb_handle_reset:
    push {r4, lr}
    
    /* Clear device address */
    ldr r0, =USB_OTG_DCFG
    ldr r1, [r0]
    bic r1, r1, #(0x7F << 4)
    str r1, [r0]
    
    /* Reset configured flag */
    ldr r0, =usb_configured
    mov r1, #0
    str r1, [r0]
    
    pop {r4, pc}
.size usb_handle_reset, .-usb_handle_reset

/* Handle enumeration done */
.section .text.usb_handle_enum_done
.type usb_handle_enum_done, %function
usb_handle_enum_done:
    push {r4, lr}
    
    /* Setup endpoint 0 for control transfers */
    ldr r0, =USB_OTG_DOEPTSIZ0
    ldr r1, =64  /* Max packet size */
    orr r1, r1, #(1 << 19)  /* 1 packet */
    orr r1, r1, #(3 << 29)  /* 3 setup packets */
    str r1, [r0]
    
    /* Enable endpoint 0 OUT */
    ldr r0, =USB_OTG_DOEPCTL0
    ldr r1, [r0]
    orr r1, r1, #(1 << 31)  /* EPENA */
    orr r1, r1, #(1 << 26)  /* CNAK */
    str r1, [r0]
    
    pop {r4, pc}
.size usb_handle_enum_done, .-usb_handle_enum_done

/* Handle RX FIFO data */
.section .text.usb_handle_rx_fifo
.type usb_handle_rx_fifo, %function
usb_handle_rx_fifo:
    push {r4-r6, lr}
    
    /* Read RX status - MUST use POP register to consume FIFO entry */
    ldr r0, =USB_OTG_GRXSTSP
    ldr r1, [r0]
    
    /* Extract packet status */
    and r2, r1, #(0xF << 17)
    lsr r2, r2, #17
    
    /* Check if setup packet or OUT data */
    cmp r2, #0x06  /* SETUP packet */
    beq handle_setup
    cmp r2, #0x02  /* OUT data */
    beq handle_out_data
    b rx_fifo_exit
    
handle_setup:
    /* Read setup packet from FIFO */
    ldr r4, =USB_OTG_FS_BASE + 0x1000
    ldr r0, [r4]  /* bmRequestType + bRequest */
    ldr r1, [r4]  /* wValue + wIndex */
    ldr r2, [r4]  /* wLength + padding */
    
    /* Extract bRequest */
    and r3, r0, #0xFF00
    lsr r3, r3, #8
    
    /* Check request type */
    cmp r3, #USB_REQ_GET_DESCRIPTOR
    beq handle_get_descriptor
    cmp r3, #USB_REQ_SET_ADDRESS
    beq handle_set_address
    cmp r3, #USB_REQ_SET_CONFIGURATION
    beq handle_set_config
    
    /* CDC class requests */
    cmp r3, #0x20  /* SET_LINE_CODING */
    beq handle_cdc_set_line_coding
    cmp r3, #0x21  /* GET_LINE_CODING */
    beq handle_cdc_get_line_coding
    cmp r3, #0x22  /* SET_CONTROL_LINE_STATE */
    beq handle_cdc_set_control_line
    b rx_fifo_exit
    
handle_get_descriptor:
    /* Extract descriptor type from wValue high byte */
    lsr r3, r1, #24
    cmp r3, #USB_DESC_TYPE_DEVICE
    beq send_device_desc
    cmp r3, #USB_DESC_TYPE_CONFIGURATION
    beq send_config_desc
    cmp r3, #USB_DESC_TYPE_STRING
    beq send_string_desc
    b rx_fifo_exit
    
send_device_desc:
    ldr r0, =usb_device_descriptor
    mov r1, #18
    bl usb_send_control
    b rx_fifo_exit
    
send_config_desc:
    ldr r0, =usb_config_descriptor
    mov r1, #67
    bl usb_send_control
    b rx_fifo_exit
    
send_string_desc:
    /* Extract string index from wValue low byte */
    and r3, r1, #0xFF0000
    lsr r3, r3, #16
    cmp r3, #0
    beq send_string_lang
    cmp r3, #1
    beq send_string_mfr
    cmp r3, #2
    beq send_string_prod
    cmp r3, #3
    beq send_string_serial
    b rx_fifo_exit
    
send_string_lang:
    ldr r0, =usb_string_lang
    mov r1, #4
    bl usb_send_control
    b rx_fifo_exit
    
send_string_mfr:
    ldr r0, =usb_string_manufacturer
    mov r1, #24
    bl usb_send_control
    b rx_fifo_exit
    
send_string_prod:
    ldr r0, =usb_string_product
    mov r1, #30
    bl usb_send_control
    b rx_fifo_exit
    
send_string_serial:
    ldr r0, =usb_string_serial
    mov r1, #26
    bl usb_send_control
    b rx_fifo_exit
    
handle_set_address:
    /* Extract address from wValue */
    and r3, r1, #0x7F0000
    lsr r3, r3, #16
    
    /* Set device address */
    ldr r0, =USB_OTG_DCFG
    ldr r1, [r0]
    bic r1, r1, #(0x7F << 4)
    orr r1, r1, r3, lsl #4
    str r1, [r0]
    
    /* Send zero-length status packet */
    mov r0, #0
    mov r1, #0
    bl usb_send_control
    b rx_fifo_exit
    
handle_set_config:
    /* Configure EP2 IN (Bulk) */
    ldr r0, =USB_OTG_DIEPCTL2
    ldr r1, =(1 << 15) | (2 << 18) | (2 << 22) | 64  /* Active, Bulk, TXFNUM=2, MPS=64 */
    str r1, [r0]
    
    /* Configure EP2 OUT (Bulk) */
    ldr r0, =USB_OTG_DOEPCTL2
    ldr r1, =(1 << 15) | (2 << 18) | 64  /* Active, Bulk, MPS=64 */
    str r1, [r0]
    
    /* Set EP2 OUT transfer size */
    ldr r0, =USB_OTG_DOEPTSIZ2
    ldr r1, =64 | (1 << 19)  /* 64 bytes, 1 packet */
    str r1, [r0]
    
    /* Enable EP2 OUT */
    ldr r0, =USB_OTG_DOEPCTL2
    ldr r1, [r0]
    orr r1, r1, #(1 << 31)  /* EPENA */
    orr r1, r1, #(1 << 26)  /* CNAK */
    str r1, [r0]
    
    /* Mark device as configured */
    ldr r0, =usb_configured
    mov r1, #1
    str r1, [r0]
    
    /* Send zero-length status packet */
    mov r0, #0
    mov r1, #0
    bl usb_send_control
    b rx_fifo_exit

handle_cdc_set_line_coding:
    /* ACK */
    mov r0, #0
    mov r1, #0
    bl usb_send_control
    b rx_fifo_exit

handle_cdc_get_line_coding:
    /* Return line coding */
    ldr r0, =cdc_line_coding
    mov r1, #7
    bl usb_send_control
    b rx_fifo_exit

handle_cdc_set_control_line:
    /* ACK DTR/RTS */
    mov r0, #0
    mov r1, #0
    bl usb_send_control
    b rx_fifo_exit
    
handle_out_data:
    /* Extract endpoint number and byte count */
    and r2, r1, #0x0F  /* Endpoint number */
    lsr r3, r1, #4
    movw r0, #0x7FF
    and r3, r3, r0  /* Byte count */
    
    /* Only handle EP2 OUT (bulk data) */
    cmp r2, #2
    bne rx_fifo_exit
    
    cmp r3, #0
    beq rx_fifo_exit
    
    /* Store in circular buffer */
    ldr r4, =usb_rx_buffer
    ldr r5, =usb_rx_head
    ldr r6, [r5]
    
    /* Read from FIFO */
    ldr r0, =USB_OTG_FS_BASE + 0x1000
    
    /* Round up to words */
    mov r2, r3
    add r3, r3, #3
    lsr r3, r3, #2
    
copy_rx_data:
    cmp r3, #0
    ble rx_done
    
    ldr r1, [r0]
    push {r0}  /* Save FIFO pointer */
    
    /* Load mask */
    movw r0, #0x1FF
    
    /* Store byte by byte */
    strb r1, [r4, r6]
    add r6, r6, #1
    and r6, r6, r0  /* Wrap at 512 */
    subs r2, r2, #1
    ble rx_word_done
    
    lsr r1, r1, #8
    strb r1, [r4, r6]
    add r6, r6, #1
    and r6, r6, r0
    subs r2, r2, #1
    ble rx_word_done
    
    lsr r1, r1, #8
    strb r1, [r4, r6]
    add r6, r6, #1
    and r6, r6, r0
    subs r2, r2, #1
    ble rx_word_done
    
    lsr r1, r1, #8
    strb r1, [r4, r6]
    add r6, r6, #1
    and r6, r6, r0
    subs r2, r2, #1
    
rx_word_done:
    pop {r0}  /* Restore FIFO pointer */
    subs r3, r3, #1
    bgt copy_rx_data
    
rx_done:
    /* Update head pointer */
    str r6, [r5]
    
    /* Re-enable EP2 OUT */
    ldr r0, =USB_OTG_DOEPTSIZ2
    ldr r1, =64 | (1 << 19)
    str r1, [r0]
    
    ldr r0, =USB_OTG_DOEPCTL2
    ldr r1, [r0]
    orr r1, r1, #(1 << 31)  /* EPENA */
    orr r1, r1, #(1 << 26)  /* CNAK */
    str r1, [r0]
    
rx_fifo_exit:
    pop {r4-r6, pc}
.size usb_handle_rx_fifo, .-usb_handle_rx_fifo


/* Send control transfer response */
.section .text.usb_send_control
.type usb_send_control, %function
usb_send_control:
    /* r0 = data pointer, r1 = length */
    push {r4-r7, lr}
    
    mov r4, r0
    mov r5, r1
    
    /* Limit to max packet size */
    cmp r5, #64
    it gt
    movgt r5, #64
    
    /* Set transfer size for EP0 IN */
    ldr r0, =USB_OTG_DIEPTSIZ0
    mov r1, r5
    orr r1, r1, #(1 << 19)  /* Packet count = 1 */
    str r1, [r0]
    
    /* Enable EP0 IN */
    ldr r0, =USB_OTG_DIEPCTL0
    ldr r1, [r0]
    orr r1, r1, #(1 << 31)  /* EPENA */
    orr r1, r1, #(1 << 26)  /* CNAK */
    str r1, [r0]
    
    /* Write to FIFO if data present */
    cmp r5, #0
    beq control_send_done
    
    /* Round up to words */
    mov r0, r5
    add r5, r5, #3
    bic r5, r5, #3
    
    ldr r6, =USB_OTG_FS_BASE + 0x1000
    mov r7, #0
    
control_write_loop:
    cmp r7, r5
    bge control_send_done
    
    /* Bounds check */
    cmp r7, r0
    bge control_pad
    ldr r1, [r4, r7]
    b control_store
    
control_pad:
    mov r1, #0
    
control_store:
    str r1, [r6]
    add r7, r7, #4
    b control_write_loop
    
control_send_done:
    pop {r4-r7, pc}
.size usb_send_control, .-usb_send_control
