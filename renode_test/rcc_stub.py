"""
RCC (Reset and Clock Control) stub for STM32F4
Returns 'ready' flags for all oscillators so bootloader proceeds
"""

class RCCStub:
    def __init__(self):
        self.regs = [0] * (0x400 // 4)
        # RCC_CR at offset 0x00 - set all ready bits
        self.regs[0] = 0x03830083  # HSIRDY, HSERDY, PLLRDY, PLLI2SRDY all set
        
    def ReadDoubleWord(self, offset):
        idx = offset // 4
        if idx < len(self.regs):
            return self.regs[idx]
        return 0
        
    def WriteDoubleWord(self, offset, value):
        idx = offset // 4
        if idx < len(self.regs):
            self.regs[idx] = value
            # Keep ready bits set
            if idx == 0:
                self.regs[0] |= 0x03830083
