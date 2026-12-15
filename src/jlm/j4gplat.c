
/* j4gplat.c */

#include "core.h"

u32 plat_mode = PM_DOS;
struct wincb *cb;
extern char _edata[], _end[];
u32 __cdecl j4g_map(u32 phys, u32 len);

static u16 com;

void __cdecl plat_dosout( char );

void plat_putc(char c)
{
    if (com) {
        int i;
        for (i = 0; i < 10000 && !(inb((u16)(com + 5)) & 0x20); i++) ;
        outb(com, (u8)c);
    }
    if ( c == 10 ) plat_dosout( 13 );
    plat_dosout( c );
}

void plat_udelay(u32 us)
{
    /* port 80h reads take about 1 us on every PC chipset */
    while (us--) inb(0x80);
}

void *plat_mmio(u32 phys, u32 len)
{
    u32 lin = j4g_map(phys, len);
    return lin == 0xFFFFFFFFUL ? NULL : (void *)lin;
}

void __cdecl j4g_init(void)
{
    memset(_edata, 0, (u32)(_end - _edata));
    kprintf("jai4g: scanning PCI...\n");
    pci_relocate_all( 1 );
    kprintf("jai4g: done\n");
}
