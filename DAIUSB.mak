
# OW Makefile to create DAIUCORE.BIN, DAIUSB.SYS & DAIINFO.EXE
#
# This creates a variant that's closer to the original approach of WinUSB -
# it's no JLM, so runs in "any" context, and a few things have been improved:
# - knows option /NOPOLL
# - correct handling of BIOS disks
# - PL0 debugger support (deb386v.sys)
# - unknown cmdline options are displayed
#
# As default, support for Windows enhanced mode is active. To create a
# DOS-only variant, run "wmake -f DAIUSB.mak winenh=0"
#
# What may need to be adjusted:
# - WATCOM: the root directory of Open Watcom.
# - JWasm must be found in a directory of PATH; version must >= 2.21.
# - all binaries used here are Win32 binaries. They run in DOS with the help
#   of the HX DOS extender runtime.
#
!ifndef WATCOM
WATCOM=\ow20
!endif

!ifdef DEBUG
COPTD=-D_DEBUG
AOPTD=-D_DEBUG -zf1 -Sg -D?KD
DBGINC=-Isrc/inc
!endif

# if DAIUSB.SYS is to be made aware of Windows 3.1 enhanced mode;
# this requires that DAIUSB.386 is generated ( DAIUSBW.MAK ).
!ifndef WINENH
WINENH=1
!endif

INCDIR=$(WATCOM)\h
OUTD=bdos

COPT=-q -mf -zl -ox -wx -we -zp4 -ei -DWIN_USB -DPKG_USB -Isrc\core -fo$(OUTD)\ -Isrc\inc

NAME1=DAIUCORE.BIN
NAME2=DAIUSB.SYS
NAME3=DAIINFO.EXE

ALL: $(OUTD) $(OUTD)\$(NAME1) $(OUTD)\$(NAME2) $(OUTD)\tools\$(NAME3)

$(OUTD):
	@mkdir $(OUTD)

$(OUTD)\Tools:
	@mkdir $(OUTD)\Tools

COREMODS = &
	.\winlib.obj	.\pci.obj	.\acpi.obj	.\blk.obj	.\corent.obj &
	.\usb.obj		.\uhci.obj	.\ohci.obj	.\ehci.obj	.\xhci.obj &
	.\hub.obj		.\hid.obj	.\ptp.obj	.\ps2tp.obj	.\kbc.obj &
	.\smbtp.obj		.\i2c.obj	.\dwi2c.obj	.\gpio.obj	.\msc.obj &
	.\uvc.obj		.\synth.obj	.\nvme.obj &
	.\nhi.obj		.\tbt.obj	.\icm.obj	.\pcihp.obj	.\cdrom.obj

COREOBJS=$(COREMODS:.\=bdos\)

{src\core\}.c{$(OUTD)}.obj:
	@$(WATCOM)\binnt\wcc386 -bt=windows $(COPT) $(COPTD) -I$(INCDIR) $<

{src\tools\}.c{$(OUTD)\Tools}.obj:
	@$(WATCOM)\binnt\wcc -q -ml -bt=dos -ox -wx -Isrc/inc -Isrc/tools -fo=$(OUTD)/tools/ -I$(INCDIR) $<

$(OUTD)\$(NAME1): $(OUTD)\core.lib $(OUTD)\dosent.obj $(OUTD)\platdos.obj
	@$(WATCOM)\binnt\wlink name $(OUTD)/DAIUCORE.BIN @<<
format raw bin
option offset=0x80004000
option nodefaultlibs, quiet, map=$(OUTD)\core.map
library $(WATCOM)\lib386\dos\clib3r.lib
order clname CODE segment _HDR clname DATA clname BSS segment _BSSHEAD clname STACK clname ZZEND
file $(OUTD)\dosent.obj
file $(OUTD)\platdos.obj
file $(OUTD)\winlib.obj
lib  $(OUTD)\core.lib
<<

$(OUTD)\core.lib: $(COREOBJS)
	@$(WATCOM)\binnt\wlib -n -b -q $(OUTD)\core.lib $(COREOBJS)

$(OUTD)\platdos.obj: src\dos\platdos.c
	@$(WATCOM)\binnt\wcc386 -bt=windows $(COPT) $(COPTD) src\dos\platdos.c

$(OUTD)\dosent.obj: src\dos\dosent.asm $(OUTD)\winapi.inc
	@jwasm -q $(AOPTD) -I$(OUTD) -Fl$* -Fo$* src/dos/dosent.asm

$(OUTD)\$(NAME2): src\dos\dosstor.asm $(OUTD)\winapi.inc
	@jwasm -q -mz -D?MZ -DPKG_USB -DWINENH=$(WINENH) $(AOPTD) -I$(OUTD) $(DBGINC) -Fl$(OUTD)/DAIUSB.lst -Fo$(OUTD)/DAIUSB.SYS src/dos/dosstor.asm

$(OUTD)\winapi.inc: src\inc\winapi.h
	@tools\h2incx.exe -b -y -o $(OUTD) src/inc/winapi.h

$(OUTD)\Tools\$(NAME3): $(OUTD)\Tools\wininfo.obj $(OUTD)\tools\winfmt.obj $(OUTD)\tools\winfs.obj
	@$(WATCOM)\binnt\wlink @<<
format dos
name $(OUTD)/tools/$(NAME3)
file $(OUTD)/tools/wininfo.obj
file $(OUTD)/tools/winfmt.obj
file $(OUTD)/tools/winfs.obj
libpath $(WATCOM)\lib286\dos
libpath $(WATCOM)\lib286
option q, m=$(OUTD)/tools/daiinfo.map, stack=8192
<<

clean: .SYMBOLIC
	@del $(OUTD)\*.obj
	@del $(OUTD)\$(NAME1)
	@del $(OUTD)\core.lib
	@del $(OUTD)\$(NAME2)
	@del $(OUTD)\*.inc
	@del $(OUTD)\tools\*.exe
	@del $(OUTD)\tools\*.obj
