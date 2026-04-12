# USB OTG FS stub - returns "ready" status for bootloader
# Offset 0x0C: GCCFG
# Offset 0x10: GRSTCTL - bit 31 should be 0 (not resetting)

if not hasattr(self, 'regs'):
    self.regs = {}
    
if request.isRead:
    request.value = self.regs.get(request.offset, 0)
else:
    self.regs[request.offset] = request.value
    # Clear reset bit immediately
    if request.offset == 0x10:
        self.regs[0x10] = request.value & ~0x80000000
