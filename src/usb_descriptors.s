/* USB Descriptors for CDC Device */

.syntax unified
.cpu cortex-m4
.thumb

.section .rodata

/* Device Descriptor */
.align 4
.global usb_device_descriptor
usb_device_descriptor:
    .byte 18                    /* bLength */
    .byte 0x01                  /* bDescriptorType: Device */
    .byte 0x00, 0x02            /* bcdUSB: 2.0 */
    .byte 0x02                  /* bDeviceClass: CDC */
    .byte 0x00                  /* bDeviceSubClass */
    .byte 0x00                  /* bDeviceProtocol */
    .byte 64                    /* bMaxPacketSize0 */
    .byte 0x83, 0x04            /* idVendor: 0x0483 (STMicroelectronics) */
    .byte 0x40, 0x57            /* idProduct: 0x5740 */
    .byte 0x00, 0x02            /* bcdDevice: 2.0 */
    .byte 1                     /* iManufacturer */
    .byte 2                     /* iProduct */
    .byte 3                     /* iSerialNumber */
    .byte 1                     /* bNumConfigurations */

/* Configuration Descriptor */
.align 4
.global usb_config_descriptor
usb_config_descriptor:
    /* Configuration Descriptor */
    .byte 9                     /* bLength */
    .byte 0x02                  /* bDescriptorType: Configuration */
    .byte 67, 0x00              /* wTotalLength */
    .byte 2                     /* bNumInterfaces */
    .byte 1                     /* bConfigurationValue */
    .byte 0                     /* iConfiguration */
    .byte 0xC0                  /* bmAttributes: Self-powered */
    .byte 50                    /* bMaxPower: 100mA */
    
    /* Interface 0: CDC Control */
    .byte 9                     /* bLength */
    .byte 0x04                  /* bDescriptorType: Interface */
    .byte 0                     /* bInterfaceNumber */
    .byte 0                     /* bAlternateSetting */
    .byte 1                     /* bNumEndpoints */
    .byte 0x02                  /* bInterfaceClass: CDC */
    .byte 0x02                  /* bInterfaceSubClass: ACM */
    .byte 0x01                  /* bInterfaceProtocol: AT Commands */
    .byte 0                     /* iInterface */
    
    /* CDC Header Functional Descriptor */
    .byte 5                     /* bLength */
    .byte 0x24                  /* bDescriptorType: CS_INTERFACE */
    .byte 0x00                  /* bDescriptorSubtype: Header */
    .byte 0x10, 0x01            /* bcdCDC: 1.10 */
    
    /* CDC Call Management Functional Descriptor */
    .byte 5                     /* bLength */
    .byte 0x24                  /* bDescriptorType: CS_INTERFACE */
    .byte 0x01                  /* bDescriptorSubtype: Call Management */
    .byte 0x00                  /* bmCapabilities */
    .byte 1                     /* bDataInterface */
    
    /* CDC ACM Functional Descriptor */
    .byte 4                     /* bLength */
    .byte 0x24                  /* bDescriptorType: CS_INTERFACE */
    .byte 0x02                  /* bDescriptorSubtype: ACM */
    .byte 0x02                  /* bmCapabilities */
    
    /* CDC Union Functional Descriptor */
    .byte 5                     /* bLength */
    .byte 0x24                  /* bDescriptorType: CS_INTERFACE */
    .byte 0x06                  /* bDescriptorSubtype: Union */
    .byte 0                     /* bControlInterface */
    .byte 1                     /* bSubordinateInterface0 */
    
    /* Endpoint 1 IN (Interrupt) */
    .byte 7                     /* bLength */
    .byte 0x05                  /* bDescriptorType: Endpoint */
    .byte 0x81                  /* bEndpointAddress: IN 1 */
    .byte 0x03                  /* bmAttributes: Interrupt */
    .byte 8, 0x00               /* wMaxPacketSize: 8 */
    .byte 16                    /* bInterval: 16ms */
    
    /* Interface 1: CDC Data */
    .byte 9                     /* bLength */
    .byte 0x04                  /* bDescriptorType: Interface */
    .byte 1                     /* bInterfaceNumber */
    .byte 0                     /* bAlternateSetting */
    .byte 2                     /* bNumEndpoints */
    .byte 0x0A                  /* bInterfaceClass: CDC Data */
    .byte 0x00                  /* bInterfaceSubClass */
    .byte 0x00                  /* bInterfaceProtocol */
    .byte 0                     /* iInterface */
    
    /* Endpoint 2 OUT (Bulk) */
    .byte 7                     /* bLength */
    .byte 0x05                  /* bDescriptorType: Endpoint */
    .byte 0x02                  /* bEndpointAddress: OUT 2 */
    .byte 0x02                  /* bmAttributes: Bulk */
    .byte 64, 0x00              /* wMaxPacketSize: 64 */
    .byte 0                     /* bInterval */
    
    /* Endpoint 2 IN (Bulk) */
    .byte 7                     /* bLength */
    .byte 0x05                  /* bDescriptorType: Endpoint */
    .byte 0x82                  /* bEndpointAddress: IN 2 */
    .byte 0x02                  /* bmAttributes: Bulk */
    .byte 64, 0x00              /* wMaxPacketSize: 64 */
    .byte 0                     /* bInterval */

/* String Descriptors */
.align 4
.global usb_string_lang
usb_string_lang:
    .byte 4                     /* bLength */
    .byte 0x03                  /* bDescriptorType: String */
    .byte 0x09, 0x04            /* wLANGID: English (US) */

.align 4
.global usb_string_manufacturer
usb_string_manufacturer:
    .byte 24                    /* bLength */
    .byte 0x03                  /* bDescriptorType: String */
    .byte 'P',0,'i',0,'x',0,'h',0,'a',0,'w',0,'k',0,' ',0,'F',0,'W',0,0,0

.align 4
.global usb_string_product
usb_string_product:
    .byte 30                    /* bLength */
    .byte 0x03                  /* bDescriptorType: String */
    .byte 'A',0,'r',0,'d',0,'u',0,'S',0,'u',0,'b',0,' ',0,'F',0,'i',0,'r',0,'m',0,'w',0,'a',0,'r',0,'e',0

.align 4
.global usb_string_serial
usb_string_serial:
    .byte 26                    /* bLength */
    .byte 0x03                  /* bDescriptorType: String */
    .byte '0',0,'0',0,'0',0,'0',0,'0',0,'0',0,'0',0,'0',0,'0',0,'0',0,'0',0,'1',0
