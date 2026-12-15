
# OW Makefile to create DAIUSB.386 & DAI4G.VXD
#
# What may need to be adjusted:
# - WATCOM: is the root directory of Open Watcom.
# - JWasm must be found in a directory of PATH; version must >= 2.21.
# - all binaries used here are Win32 binaries. They run in DOS with the help
#   of the HX DOS extender runtime.
#
!ifndef WATCOM
WATCOM=\ow20
!endif

!ifdef DEBUG
COPTD=-D_DEBUG
#AOPTD=-D_DEBUG -zf1 -Sg -D?KD
AOPTD=-D_DEBUG
DBGINC=-Isrc/inc
!endif

INCDIR=$(WATCOM)\h
OUTD=bvxd

COPT=-q -mf -s -zl -ei -nt=_LTEXT -nc=CODE -DWIN_USB -DPKG_USB -Isrc\core -Isrc\inc -fo$(OUTD)\ 

NAME1=DAIUSB.386
NAME2=DAI4G.VXD

ALL: $(OUTD) $(OUTD)\$(NAME1) $(OUTD)\$(NAME2)

$(OUTD):
	@mkdir $(OUTD)

COREMODS = &
	.\winlib.obj	.\pci.obj	.\acpi.obj	.\blk.obj	.\corent.obj &
	.\usb.obj		.\usbwdm.obj .\uhci.obj	.\ohci.obj	.\ehci.obj	.\xhci.obj &
	.\hub.obj		.\hid.obj	.\ptp.obj	.\ps2tp.obj	.\kbc.obj &
	.\smbtp.obj		.\i2c.obj	.\dwi2c.obj	.\gpio.obj	.\msc.obj &
	.\uaudio.obj	.\uvc.obj	.\synth.obj	.\nvme.obj &
	.\nhi.obj		.\tbt.obj	.\icm.obj	.\pcihp.obj	.\cdrom.obj &
	.\pnp.obj		.\pnpblk.obj .\pnpusb.obj .\ps2.obj

COREOBJS=$(COREMODS:.\=bvxd\)

{src\core\}.c{$(OUTD)}.obj:
	@$(WATCOM)\binnt\wcc386 -bt=windows $(COPT) $(COPTD) -I$(INCDIR) $<

{src\vxd\}.c{$(OUTD)}.obj:
	@$(WATCOM)\binnt\wcc386 -bt=windows $(COPT) $(COPTD) -I$(INCDIR) $<

# create the VxD: note that data objects have to be shared;
# wlink will add this flag only if ALL segments of the object are "shared"

$(OUTD)\$(NAME1): $(OUTD)\core.lib $(OUTD)\vxdent.obj $(OUTD)\platvxd.obj
	@$(WATCOM)\binnt\wlink @<<
format windows vxd
name $(OUTD)/$(NAME1)
option nodefaultlibs, quiet, offset=0, map=$(OUTD)/daiusb.map
lib $(WATCOM)/lib386/dos/clib3r.lib
option description 'DAIDRV daiusb driver core'
segment _LTEXT preload nondiscardable
segment _LDATA preload nondiscardable shared
segment _DATA  shared
segment CONST  shared
segment CONST2 shared
segment _BSS   shared
export DAICORE_DDB.1
file $(OUTD)/vxdent.obj
file $(OUTD)/platvxd.obj
file $(OUTD)/winlib.obj
lib  $(OUTD)/core.lib
<<

$(OUTD)\core.lib: $(COREOBJS)
	@$(WATCOM)\binnt\wlib -n -b -q $(OUTD)\core.lib $(COREOBJS)

$(OUTD)\platvxd.obj: src\vxd\platvxd.c
	@$(WATCOM)\binnt\wcc386 -bt=windows $(COPT) $(COPTD) src\vxd\platvxd.c

$(OUTD)\vxdent.obj: src\vxd\vxdent.asm
	@jwasm -nologo -DPKG_USB $(AOPTD) -nt=_LTEXT -Isrc/inc -Fl$(OUTD)/ -Fo$(OUTD)/ src/vxd/vxdent.asm

$(OUTD)\$(NAME2): $(OUTD)\dai4g.obj $(OUTD)\d4gplat.obj
	@$(WATCOM)\binnt\wlink @<<
format windows vxd
name $(OUTD)/$(NAME2)
option nodefaultlibs, quiet, offset=0, map=$(OUTD)/dai4g.map
option description 'DAI4G moves PCI resources below 4G'
segment _LTEXT preload nondiscardable
segment _LDATA preload nondiscardable shared
export DAI4G_DDB.1
file $(OUTD)/dai4g.obj
file $(OUTD)/d4gplat.obj
file $(OUTD)/winlib.obj
file $(OUTD)/pci.obj
file $(OUTD)/acpi.obj
<<

$(OUTD)\dai4g.obj: src\vxd\dai4g.asm
	@jwasm -nologo -DPKG_USB $(AOPTD) -nt=_LTEXT -Isrc/inc -Fl$(OUTD)/ -Fo$(OUTD)/ src/vxd/dai4g.asm

clean: .SYMBOLIC
	@del $(OUTD)\*.obj
	@del $(OUTD)\$(NAME1)
	@del $(OUTD)\core.lib
	@del $(OUTD)\*.inc
