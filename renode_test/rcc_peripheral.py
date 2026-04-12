"""
RCC peripheral stub for STM32F4 bootloader
Simulates clock switching by mirroring SW bits to SWS bits
"""

if request.isInit:
    # Initialize registers
    self.regs = [0] * 256
    # RCC_CR - all oscillators ready
    self.regs[0] = 0x03830083
    
elif request.isRead:
    offset = request.offset // 4
    if offset < len(self.regs):
        request.value = self.regs[offset]
    else:
        request.value = 0
        
elif request.isWrite:
    offset = request.offset // 4
    if offset < len(self.regs):
        self.regs[offset] = request.value
        # RCC_CFGR at offset 0x08/4 = 2
        # When SW bits [1:0] are written, mirror to SWS bits [3:2]
        if offset == 2:
            sw = request.value & 0x3
            self.regs[2] = (request.value & ~0xC) | (sw << 2)
