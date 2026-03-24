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

.section .text.usb_init
.global usb_init
.type usb_init, %function
usb_init:
    push {r4-r6, lr}

    /* Enable USB OTG FS clock */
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
    
    /* Soft reset */
    ldr r0, =USB_OTG_GRSTCTL
    ldr r1, =0x01  /* CSRST */
    str r1, [r0]
wait_reset:
    ldr r1, [r0]
    tst r1, #0x01
    bne wait_reset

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

    /* Enable VBUS sensing */
    ldr r0, =USB_OTG_GCCFG
    ldr r1, =0x00010000  /* PWRDWN */
    str r1, [r0]

    /* Unmask interrupts */
    ldr r0, =USB_OTG_GINTMSK
    ldr r1, =0x00000000  /* Start with all masked */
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
    
    /* Wait for IN endpoint to be ready */
    ldr r6, =USB_OTG_DIEPINT0
wait_in_ready:
    ldr r0, [r6]
    tst r0, #(1 << 0)  /* XFRC - Transfer completed */
    beq wait_in_ready
    
    /* Clear transfer complete flag */
    ldr r0, =0x01
    str r0, [r6]
    
    /* Set transfer size */
    ldr r0, =USB_OTG_DIEPTSIZ0
    mov r1, r5
    orr r1, r1, #(1 << 19)  /* Packet count = 1 */
    str r1, [r0]
    
    /* Enable endpoint */
    ldr r0, =USB_OTG_DIEPCTL0
    ldr r1, [r0]
    orr r1, r1, #(1 << 31)  /* EPENA */
    orr r1, r1, #(1 << 26)  /* CNAK */
    str r1, [r0]
    
    /* Write data to FIFO */
    ldr r6, =USB_OTG_FS_BASE + 0x1000  /* FIFO 0 */
    mov r7, #0
    
write_fifo_loop:
    /* Load 4 bytes (word) from data buffer */
    ldr r0, [r4, r7]
    str r0, [r6]
    add r7, r7, #4
    cmp r7, r5
    blt write_fifo_loop
    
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
    
    /* Check if OUT endpoint has data */
    ldr r6, =USB_OTG_DOEPINT0
    ldr r0, [r6]
    tst r0, #(1 << 0)  /* XFRC - Transfer completed */
    beq no_data
    
    /* Clear transfer complete flag */
    ldr r0, =0x01
    str r0, [r6]
    
    /* Get received packet size */
    ldr r0, =USB_OTG_DOEPTSIZ0
    ldr r1, [r0]
    and r7, r1, #0x7F  /* Extract byte count */
    
    /* Check if we have space */
    cmp r7, r5
    it gt
    movgt r7, r5
    
    /* Read data from RX FIFO */
    ldr r6, =USB_OTG_FS_BASE + 0x1000  /* FIFO 0 */
    mov r8, #0
    
read_fifo_loop:
    cmp r8, r7
    bge read_done
    
    /* Read word from FIFO */
    ldr r0, [r6]
    str r0, [r4, r8]
    add r8, r8, #4
    b read_fifo_loop
    
read_done:
    /* Re-enable OUT endpoint for next reception */
    ldr r0, =USB_OTG_DOEPCTL0
    ldr r1, [r0]
    orr r1, r1, #(1 << 31)  /* EPENA */
    orr r1, r1, #(1 << 26)  /* CNAK */
    str r1, [r0]
    
    /* Set transfer size for next packet */
    ldr r0, =USB_OTG_DOEPTSIZ0
    ldr r1, =64  /* Max packet size */
    orr r1, r1, #(1 << 19)  /* Packet count = 1 */
    str r1, [r0]
    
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
    push {r4-r6, lr}
    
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
    beq irq_exit
    
    /* Handle received data */
    bl usb_handle_rx_fifo
    
irq_exit:
    pop {r4-r6, pc}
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
    
    /* Read RX status */
    ldr r0, =USB_OTG_GRXSTSR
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
    /* Mark device as configured */
    ldr r0, =usb_configured
    mov r1, #1
    str r1, [r0]
    
    /* Send zero-length status packet */
    mov r0, #0
    mov r1, #0
    bl usb_send_control
    b rx_fifo_exit
    
handle_out_data:
    /* Data received - store in buffer */
    ldr r2, =0x7FF
    and r3, r1, r2  /* Byte count */
    ldr r4, =usb_rx_buffer
    ldr r5, =usb_rx_head
    ldr r6, [r5]
    
    /* Copy to circular buffer */
    add r4, r4, r6
    ldr r0, =USB_OTG_FS_BASE + 0x1000
    
copy_rx_data:
    cmp r3, #0
    ble rx_done
    ldr r1, [r0]
    str r1, [r4], #4
    sub r3, r3, #4
    b copy_rx_data
    
rx_done:
    /* Update head pointer */
    add r6, r6, r3
    ldr r2, =0x1FF
    and r6, r6, r2  /* Wrap at 512 */
    str r6, [r5]
    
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
    
    ldr r6, =USB_OTG_FS_BASE + 0x1000
    mov r7, #0
    
control_write_loop:
    ldr r0, [r4, r7]
    str r0, [r6]
    add r7, r7, #4
    cmp r7, r5
    blt control_write_loop
    
control_send_done:
    pop {r4-r7, pc}
.size usb_send_control, .-usb_send_control
