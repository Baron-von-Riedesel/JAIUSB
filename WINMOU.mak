
# OW Makefile to create WINMOUSE.DRV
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
OUTD=bwin

NAME=WINMOUSE.DRV

ALL: $(OUTD) $(OUTD)\$(NAME)

$(OUTD):
	@mkdir $(OUTD)

$(OUTD)\$(NAME): $(OUTD)\winmouse.obj
	@$(WATCOM)\binnt\wlink @<<
format windows dll
name $(OUTD)/WINMOUSE.DRV
option modname=MOUSE
option description 'WINMOUSE USB and PS/2 mouse driver with wheel for Windows 3.x and 95/98/ME'
option quiet, map=$(OUTD)/winmouse.map
segment _TEXT preload fixed
segment _DATA preload fixed
file $(OUTD)/winmouse.obj
export INQUIRE.1, ENABLE.2, DISABLE.3, MOUSEGETINTVECT.4, WEP, SETWHEELWINDOW
export SETWHEELOPTIONS, AUTOSCROLL, MIDDLEBUTTON
import GETVERSION KERNEL.3
import GETMODULEHANDLE KERNEL.47
import GETPROCADDRESS KERNEL.50
import GETWINFLAGS KERNEL.132
<<

$(OUTD)\winmouse.obj: src\win\winmouse.asm $(OUTD)\winapi.inc
	@jwasm -nologo -DPKG_USB $(AOPTD) -I$(OUTD) -Fl$(OUTD)/ -Fo$(OUTD)/ src/win/winmouse.asm

$(OUTD)\winapi.inc: src\inc\winapi.h
	@tools\h2incx.exe -b -y -o $(OUTD) src/inc/winapi.h

clean: .SYMBOLIC
	@del $(OUTD)\*.obj
	@del $(OUTD)\$(NAME)
	@del $(OUTD)\*.inc
