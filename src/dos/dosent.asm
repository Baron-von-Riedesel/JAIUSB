; dosent.asm - header of WINCORE.BIN (flat binary linked at 80004000h)
; WINDISK.SYS / WINUSB.SYS reads this header to find the entry points.
		.386

_HDR segment para public 'CODE'
_HDR ends
_BSSHEAD segment para public 'BSS'
_BSSHEAD ends
_STKSEG segment para stack 'STACK'
_STKSEG ends
_ZZEND segment para public 'ZZEND'
_ZZEND ends

	include corehdr.inc

extern _ent_init:near
extern _ent_dos:near
extern _ent_poll:near
extern _ent_irq:near
extern _ent_api:near
extern _ent_shutdown:near
extern _ent_resume:near
extern _ent_filedone:near

_HDR segment
	public _wincore_header
_wincore_header label COREHDR
        db 'W3CI'           ; +0  magic
        dd 80004000h            ; +4  link base
        dd bss_start            ; +8  end of file image (linear)
        dd image_end            ; +12 end of image incl. bss/stack (linear)
        dd _ent_init            ; +16
        dd _ent_dos             ; +20
        dd _ent_poll            ; +24
        dd _ent_irq             ; +28
        dd _ent_api             ; +32
        dd _ent_shutdown        ; +36
        dd _ent_resume          ; +40
        dd stack_top            ; +44
        dd _ent_filedone        ; +48 firmware files loaded (WINAUDIO)
        dd 0, 0, 0              ; +52 reserved
_HDR ends

_BSSHEAD segment
bss_start label byte
_BSSHEAD ends

_STKSEG segment
        db 24576 dup (?)
stack_top equ $
_STKSEG ends

_ZZEND segment
image_end label byte
_ZZEND ends
	end
