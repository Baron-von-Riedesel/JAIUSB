
# OW Makefile to create JAI4G.EXE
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
OUTD=bjlm

NAME=JAI4G.EXE

ALL: $(OUTD) $(OUTD)\$(NAME)

$(OUTD):
	@mkdir $(OUTD)

$(OUTD)\$(NAME): $(OUTD)\jai4g.obj $(OUTD)\j4gplat.obj
	@jwlink @<<
format windows pe hx ru native
name $(OUTD)/$(NAME)
option nodefaultlibs, quiet, map=$(OUTD)/jai4g.map, stub=tools\JLSTUB.BIN, stack=0x2000
file $(OUTD)/jai4g.obj
file $(OUTD)/j4gplat.obj
file $(OUTD)/winlib.obj
file $(OUTD)/pci.obj
file $(OUTD)/acpi.obj
<<

$(OUTD)\j4gplat.obj: src\jlm\j4gplat.c
	@$(WATCOM)\binnt\wcc386 -q -mf -s -zl -ei -DJAI4G -DWIN_USB -DPKG_USB -Isrc\core -Isrc\inc -fo$(OUTD)\ $<


$(OUTD)\jai4g.obj: src\jlm\jai4g.asm
	jwasm -nologo -zf1 -DJAI4G -DPKG_USB $(AOPTD) -Iinc -Fl$(OUTD)/ -Fo$(OUTD)/ src/jlm/jai4g.asm

clean: .SYMBOLIC
	@del $(OUTD)\jai4g.obj
	@del $(OUTD)\j4gplat.obj
	@del $(OUTD)\$(NAME)
