; dosstor.asm - DAIDISK.SYS / DAIUSB.SYS: DOS block device driver front end of the
; 32-bit driver core
;
; Resident part: device header, strategy/interrupt, control block (CB),
; protected-mode thunk (raw switch or VCPI) into the 32-bit core image that
; lives in an XMS block, INT 2Fh API / Windows startup handover, timer and
; IRQ hooks used by the DOS-mode USB stack, 8042 injection queue drain.
;
;--- JWasm v2.21 is needed ( with ASSUME USExx syntax extension ).
;

_TEXT segment para public 'CODE'  ;put BEFORE .model to allow para alignment
_TEXT ends
_RDATA segment para public 'CODE'  ;put BEFORE .model to allow para alignment
_RDATA ends
_ITEXT segment para public 'CODE'  ;put BEFORE .code to allow para alignment
resident_end label byte
_ITEXT ends
_DATA segment dword public 'DATA'
_DATA ends
	.model tiny
	option dotname
	option casemap:none
	.386

ifndef WINENH
WINENH     equ 0	;1=check Win3/Win9x startup/exit
endif
WIN30      equ 0	;1=support for Win 3.0 DOSX
I13BIOSV86 equ 1	;1=install int 13h for BIOS disks
DEFERRED   equ 0	;1=no irqs if indos set
PROTI13    equ 0	;1=no mode switch while int 13h is running
?STKRQ     equ 0	;1=stack switch on DOS request (no switch if stack's in use)
?STKIRQ    equ 0	;1=stack switch on IRQs


WIN_USB equ <>	;needed by winapi.inc
	include winapi.inc
	include corehdr.inc

ifdef PKG_USB
DRVNAME    equ  'DAIUSB'
HDRNAME    equ  'DAIUSB '
BANNER     equ  'DAIUSB 1.2 - USB driver for DOS and Windows 1.0-3.11'
COREFILE   equ  'DAIUCORE.BIN'
VXDFILE    equ  'DAIUSB.386'
DOSACTIVE  equ  'USB active in DOS / standard mode'
;MPLEXID    equ 0D4h
DEFSLOTS   equ 2
elseifdef PKG_AUDIO
DRVNAME    equ  'DAIAUDIO'
BANNER     equ  'DAIAUDIO 1.2 - HD Audio / AC97 sound driver for Windows 3.0-3.11'
COREFILE   equ  'DAIACORE.BIN'
VXDFILE    equ  'DAIAUDIO.386'
DOSACTIVE  equ  'sound active in DOS / standard mode'
;MPLEXID    equ 0D5h
DEFSLOTS   equ 0
else
PKG_DISK   equ <>
DRVNAME    equ  'DAIDISK'
HDRNAME    equ  'DAIDISK'
BANNER     equ  'DAIDISK 1.2 - IDE/AHCI/NVMe disk driver for DOS and Windows 3.0-3.11'
COREFILE   equ  'DAIDCORE.BIN'
VXDFILE    equ  'DAIDISK.386'
DOSACTIVE  equ  'active'
;MPLEXID    equ 0D3h
DEFSLOTS   equ 0
endif

FN_INIT         equ 0
FN_DOS          equ 1
FN_POLL         equ 2
FN_IRQ          equ 3
FN_API          equ 4
FN_SHUTDOWN     equ 5
FN_RESUME       equ 6
FN_FILEDONE     equ 7

SEL_CODE32      equ 08h
SEL_DATA32      equ 10h
SEL_CODE16      equ 18h
SEL_DATA16      equ 20h
SEL_TSS         equ 28h
SEL_VCPI        equ 30h

@idata macro
ifdef ?MZ
	.data
else
	.code _ITEXT
endif
endm

	.code
; ---------------------------------------------------------------------------
; device header
hdr     dd -1
ifdef PKG_AUDIO
        dw 8000h                ; character device
        dw strategy
intrvec dw do_init
hdr_units:
        db 'WINAUD$ '
else
        dw 08C2h                ; block, 32-bit sectors, generic IOCTL, IOCTL query, removable
        dw strategy
intrvec dw do_init
hdr_units db 1
        db HDRNAME
endif

	.code _RDATA
; ---------------------------------------------------------------------------
; resident data
reqptr          dd 0
old2f           dd 0
old08           dd 0
old09           dd 0
old74           dd 0
old15           dd 0
if PROTI13
old13           dd 0
endif
old28           dd 0
oldirq          dd 16 dup(0)
xmsentry        dd 0
emb_handle      dw 0
	align 4
emb_phys        dd 0
pd_phys         dd 0	;physical address page directory (=CR3)
drv_lin         dd 0
corefn          dd 8 dup (0)  ;core addresses for FN_INIT .. FN_FILEDONE
core_stack      dd 0
call_fn         dd 0
call_arg        dd 0
call_ret        dd 0
save_cr0        dd 0
save_cr3        dd 0
save_esp        dd 0
save_ss         dw 0
rm_gdtr         dw 0
                dd 0
rm_idtr         dw 03FFh
                dd 0
irqchain        dd 0
ifdef ?KD
DbgEntry        df 0
endif
busy            db 0
mode_vcpi       db 0
core_ok         db 0
handover        db 0            ; Windows enhanced mode owns the hardware
dos_usb         db 0
a20_local       db 0            ; 1: XMS local enable, 2: port 92h, to be undone
a20_p92         db 0
tickdiv         db 0
auxdeliv        db 0

if WINENH
; INT 33h mouse driver state (the standard DOS mouse API, used by DOS programs and by the
; "Microsoft Mouse" driver of Windows 1.0x / 2.x). Position is tracked from the USB mouse
; mailbox the core fills; the resident provider needs no hook inside Windows.
m33_on          db 0            ; INT 33h provider installed
old33           dd 0
m33_x           dw 320
m33_y           dw 100
m33_btn         db 0
m33_lastbtn     db 0
m33_show        dw 0FFFFh       ; cursor visibility count, < 0 = hidden
m33_xmin        dw 0
m33_xmax        dw 639
m33_ymin        dw 0
m33_ymax        dw 199
m33_mickx       dw 0            ; motion counters for function 0Bh
m33_micky       dw 0
m33_pcnt        dw 0, 0, 0      ; button press counts
m33_rcnt        dw 0, 0, 0      ; button release counts
m33_px          dw 0, 0, 0      ; cursor x/y at the last press / release of each button
m33_py          dw 0, 0, 0
m33_rx          dw 0, 0, 0
m33_ry          dw 0, 0, 0
m33_hand        dd 0            ; function 0Ch event handler
m33_mask        dw 0
m33_wheel       db 0            ; accumulated wheel counter (CuteMouse API)
m33_wmode       db 0            ; a client enabled the wheel API (function 11h)
endif

pm_target       dd offset pm32  ; linear of pm32
                dw SEL_CODE32
rm_target       dw offset rm_real
rm_seg          dw 0
vcpi_pmentry    dd 0
                dw SEL_VCPI
vcpi_sw_lin     dd offset vcpi_sw ; linear address vcpi_sw

; VCPI switch structure
                align 4
vcpi_sw label byte
vsw_cr3         dd 0
vsw_gdtr        dd offset pm_gdtr
vsw_idtr        dd offset pm_idtr
vsw_ldtr        dw 0
vsw_tr          dw SEL_TSS
vsw_eip         dd offset pm32
vsw_cs          dw SEL_CODE32

                align 8
gdt             dq 9 dup (0)
ifdef ?KD
KDSEL equ $ - gdt
gdt_dbg         dq 3 dup (0)   ;3 entries for PL0 debugger
endif
gdt_end equ $
pm_gdtr         dw offset gdt_end - offset gdt - 1
                dd offset gdt
                align 8
ifdef ?KD
IDTSIZE equ 42h ; ensure Int 41h is initialized
else
IDTSIZE equ 32
endif
pm_idt          dq IDTSIZE dup (0)
pm_idtr         dw IDTSIZE * 8 - 1
                dd offset pm_idt
                align 4
tss             db 104 dup (0)

if WINENH
; Win386 startup information structure
sis             db 3, 0
sis_next        dd 0
sis_path        dd 0
sis_ref         dd 0
sis_inst        dd 0
endif
                align 16
cb              wincb <>
; wincbx, right after the control block: the PS/2 touchpad's bytes caught on IRQ 12 for the
; core, and the packets the core makes for the pointing device BIOS callback of the DOS
; mouse driver (no 8042 round trip while the touchpad speaks its own protocol)
cbx             wincbx <>
wdos            windos <>

ifdef PKG_DISK
	align 4
old13d          dd 0
old4b           dd 0
vds_ret         dd 0
vds_active      db 0
ebda_saved      db 0
ebda_buf        db 6Ch dup (0)
endif ;PKG_DISK

if DEFERRED
irq_deferred    dw 0            ; IRQs masked until the next safe poll
endif
if PROTI13
in13            db 0            ; nesting of BIOS disk calls
endif
if ?STKIRQ
irq_onstk       db 0
endif
if ?STKRQ
rq_onstk        db 0
endif
                align 4
indos_ptr       dd 0            ; DOS InDOS flag (critical error flag at -1)
vstack          dd 16 dup (0)   ; stack for VCPI mode switch to v86-mode
vstack_top    equ $
if ?STKRQ
rq_stack        db 1024 dup (0)
rq_stack_top  equ $
rq_sp           dw 0
rq_ss           dw 0
endif
if ?STKIRQ
irq_stack       db 1024 dup (0)
irq_stack_top equ $
irq_sp          dw 0
irq_ss          dw 0
endif

	.code

; ---------------------------------------------------------------------------
strategy:
        mov word ptr [cs:reqptr+0], bx
        mov word ptr [cs:reqptr+2], es
        retf

ifdef _DEBUG
@dprintf equ <invoke dprintf, >
CStr macro text:vararg
local sym,next
	jmp next
sym db text,0
next:
	exitm <offset sym>
endm
        include dprintf.inc
else
@dprintf equ <;>
endif

interrupt proc
if ?STKRQ
        pushf
        cli
        cmp [cs:rq_onstk], 0
        jne .ownstk
        mov [cs:rq_onstk], 1
        mov [cs:rq_sp], sp
        mov [cs:rq_ss], ss
        push cs
        pop ss
        mov sp, offset rq_stack_top
        call .body
        lss sp, dword ptr [cs:rq_sp]
        mov [cs:rq_onstk], 0
        popf
        retf
.ownstk:
        call .body
        popf
        retf
.body:
        sti
endif        
        push ds
        push es
        les bx, [cs:reqptr]
        test word ptr [cs:cb.flags], CBF_CHARDEV
        jz .blockreq
        mov word ptr [es:bx+3], 8103h       ; character device without functions
        jmp .done
.blockreq:
        push eax
        push ebx
        test byte ptr [cs:cb.flags], CBF_VXD
        jnz .vxd
        cmp [cs:core_ok], 1
        jne .fail
        cmp [cs:handover], 0
        jne .fail
        movzx eax, word ptr [cs:reqptr+2]
        shl eax, 4
        movzx ebx, word ptr [cs:reqptr+0]
        add ebx, eax
        mov ax, FN_DOS
        call callcore
        cmp eax, -1
        je .fail
        jmp .done2
.vxd:
        xor ax, ax
        call [cs:cb.vxd_entry]
        cmp ax, 0FFFFh
        jne .done2
.fail:
        les bx, [cs:reqptr]
        mov word ptr [es:bx+3], 810Ch       ; error, done, general failure
.done2:        
        pop ebx
        pop eax
.done:
        call kq_drain
        pop es
        pop ds
if ?STKRQ
        ret
else
        retf
endif
interrupt endp

; ---------------------------------------------------------------------------
; callcore: EAX = function index, EBX = argument. Returns EAX (-1 if busy/unavailable).
callcore proc
        pushf
        cli
        cmp [cs:busy], 0
        jne .busy
        cmp [cs:core_ok], 1
        jne .busy
        mov [cs:busy], 1
        push ds
        push es
        push fs
        push gs
        pushad
        mov ebp, cs:[drv_lin]
        mov word ptr [cs:call_fn], ax
        mov [cs:call_arg], ebx
        mov [cs:save_esp], esp
        mov [cs:save_ss], ss
;        mov [cs:save_sp], sp
        smsw ax
        test al, 1
        jnz .vcpi
        ; ---- real mode: raw switch with paging ----
        call a20_enable
        jnc .a20ok
        mov [cs:call_ret], -1
        jmp common_ret
.a20ok:
        sgdt [cs:rm_gdtr]
        sidt [cs:rm_idtr]
        mov eax, cr3
        mov [cs:save_cr3], eax
        .386p
        lgdt fword ptr [cs:pm_gdtr]
        lidt fword ptr [cs:pm_idtr]
        mov eax, [cs:pd_phys]
        mov cr3, eax
        mov eax, cr0
        mov [cs:save_cr0], eax
        or eax, 80000001h
        mov cr0, eax
        .386
        jmp fword ptr [cs:pm_target]
.vcpi:
        mov [cs:mode_vcpi], 1
        and byte ptr [cs:gdt+SEL_TSS+5], 0FDh       ; TSS not busy
        mov esi, [cs:vcpi_sw_lin]
        mov ax, 0DE0Ch
        int 67h
        ; only reached if the switch failed
        mov [cs:mode_vcpi], 0
        mov [cs:call_ret], -1
        jmp common_ret
.busy:
        popf
        mov eax, -1
        ret
; 16-bit protected-mode return path (CS = SEL_CODE16, base = driver)
rm16::
        mov ax, SEL_DATA16
        mov ds, ax
        mov es, ax
        mov fs, ax
        mov gs, ax
        mov ss, ax
        mov eax, cr0
        and eax, 7FFFFFFEh
        mov cr0, eax
        jmp dword ptr [cs:rm_target]
rm_real::
        mov ax, cs
        mov ds, ax
        mov eax, [save_cr3]
        mov cr3, eax
        .386p
        lidt fword ptr [rm_idtr]
        lgdt fword ptr [rm_gdtr]
        .386
        lss esp, fword ptr [save_esp]
        call a20_restore
;        jmp common_ret

vcpi_ret::                      ; back in V86 mode
;        mov ax, cs
;        mov ds, ax
;        lss esp, fword ptr [save_esp]
common_ret:
        mov [cs:busy], 0
        popad
        pop gs
        pop fs
        pop es
        pop ds
        mov eax, [cs:call_ret]
        popf
        ret

callcore endp

; A20 must be on for the raw switch (paging maps physical addresses 1:1 for the core).
; This runs from interrupt handlers too, where HIMEM may be in the middle of its own
; A20 or block move code and must not be re-entered: the state is tested directly,
; the fast A20 gate (port 92h) is used and restored, and XMS is only a fallback
; outside of hardware interrupts. CF set: A20 could not be enabled.
a20_check proc                      ; CF clear when A20 is enabled
        push ds
        push es
        push ax
        xor ax, ax
        mov ds, ax
        not ax
        mov es, ax
        mov ax, [ds:0500h]
        cmp ax, [es:0510h]
        jne .on
        not word ptr [ds:0500h]
        mov ax, [ds:0500h]
        cmp ax, [es:0510h]
        not word ptr [ds:0500h]
        jne .on
        stc
        jmp .x
.on:    clc
.x:     pop ax
        pop es
        pop ds
        ret
a20_check endp

a20_enable proc
        mov [cs:a20_local], 0
        call a20_check
        jnc .ok
        in al, 92h
        cmp al, 0FFh
        je .xms
        mov [cs:a20_p92], al
        or al, 02h
        and al, 0FEh                    ; never pulse the reset bit
        out 92h, al
        call a20_check
        jc .p92fail
        mov [cs:a20_local], 2
        jmp .ok
.p92fail:
        mov al, [cs:a20_p92]
        out 92h, al
.xms:
if ?STKIRQ
        cmp [cs:irq_onstk], 0
        jne .fail
endif
        cmp [cs:xmsentry], 0
        je .fail
        mov ah, 05h
        call [cs:xmsentry]
        cmp ax, 1
        jne .fail
        mov [cs:a20_local], 1
.ok:    clc
        ret
.fail:  stc
        ret
a20_enable endp

a20_restore proc
        cmp [cs:a20_local], 1
        jne .p92
        mov ah, 06h
        call [cs:xmsentry]
        ret
.p92:   cmp [cs:a20_local], 2
        jne .x
        mov al, [cs:a20_p92]
        out 92h, al
.x:     ret
a20_restore endp

; ---------------------------------------------------------------------------
; 32-bit protected mode part (CS = flat, EIP = driver linear + offset)
; EBP=linear address driver start      

        assume USE32	;JWasm v2.21 extension

pm32 proc
        cld                     ; the interrupted code may run with DF = 1
        mov ax, SEL_DATA32
        mov ds, eax
        mov es, eax
        mov fs, eax
        mov gs, eax
        mov ss, eax
        ; Nothing may be pushed before ESP points to the core stack: ESP still holds the
        ; real-mode SP, and with the flat stack segment a push would land in DOS memory.
        mov esp, [ebp+core_stack]
ifdef ?KD
        cmp word ptr [ebp+DbgEntry+4],0
        jz @F
;        mov edi, [ebp+drv_lin]
;        add edi, offset pm_idt
        lea edi, [ebp+pm_idt]
        mov al,0
        call [ebp+DbgEntry]   ;ES:EDI=IDT
        mov word ptr [ebp+DbgEntry+4],0
@@:
endif
        push ebp
        push [ebp+call_arg]
        mov eax, [ebp+call_fn]
        call [ebp+corefn+eax*4]
        add esp, 4
        pop ebp
        mov [ebp+call_ret], eax
        cmp [ebp+mode_vcpi], 0
        jne .vback
        ;jmp SEL_CODE16:rm16
        db 66h, 0eah
        dw offset rm16, SEL_CODE16
.vback:
        mov [ebp+mode_vcpi], 0
        ; the VCPI server reloads its own CR3 before reading the frame:
        ; the frame must live in conventional memory
        lea esp, [ebp+vstack_top]
        movzx eax, [ebp+rm_seg]
        movzx ecx, [ebp+save_ss]
        mov edx, [ebp+save_esp]
        push eax                ; GS
        push eax                ; FS
        push eax                ; DS
        push eax                ; ES
        push ecx                ; SS
        push edx                ; ESP
        push 00023002h          ; EFLAGS (VM, IOPL3) - the v86-monitor will set this value!
        push eax                ; CS
        pushd offset vcpi_ret   ; EIP
        mov ax, 0DE0Ch
        call fword ptr [ebp+vcpi_pmentry]
pm32 endp

	align 4

exc0:
; exception reporting while in protected mode: print and halt
EXCNO = 0
	rept 32
	push EXCNO
	jmp exc_common
if EXCNO eq 0
size_excstub equ $ - exc0
endif
EXCNO = EXCNO + 1
	endm
	org $-2	;skip the last "jmp short"

exc_common proc
        mov ax, SEL_DATA32
        mov ds, eax
        mov esi, [esp]          ; vector
        mov ebx, [esp+4]        ; error code or EIP
        mov ecx, [esp+8]        ; EIP or CS
        mov edx, [esp+12]       ; CS or flags
        ; also on the first text line (white on red), for machines without port E9h/COM
        mov edi, 0B8000h
        push esi
        call pm_base
        lea esi, [eax+exc_text]
.t:     mov al, [esi]
        test al, al
        jz .td
        mov [edi], al
        mov byte ptr [edi+1], 4Fh
        add edi, 2
        inc esi
        jmp .t
.td:    pop esi
        mov al, 'X'
        out 0E9h, al
        mov eax, esi
        call hex32
        mov eax, ebx
        call hex32
        mov eax, ecx
        call hex32
        mov eax, edx
        call hex32
        mov eax, cr2
        call hex32
.halt:  cli
        hlt
        jmp .halt

hex32:  push ecx
        mov ecx, 8
.l:     rol eax, 4
        push eax
        and al, 0Fh
        add al, '0'
        cmp al, '9'
        jbe .d
        add al, 7
.d:     out 0E9h, al
        mov [edi], al
        mov byte ptr [edi+1], 4Fh
        add edi, 2
        pop eax
        loop .l
        mov al, ' '
        out 0E9h, al
        mov [edi], al
        mov byte ptr [edi+1], 4Fh
        add edi, 2
        pop ecx
        ret
exc_common endp

; EAX = linear address of the driver (from the patched instruction at pm32_base)
pm_base proc
        call .here
.here:  pop eax
        sub eax, .here - pm_base
        sub eax, offset pm_base
        ret
pm_base endp

exc_text        db DRVNAME, ' CORE EXCEPTION (vector, error/EIP, ..., CR2): ', 0

        assume USE16	;JWasm v2.21 extension
; ---------------------------------------------------------------------------
; 8042 injection queue drain (USB keyboard/mouse in DOS and standard mode)
kq_drain proc
        push ax
        push bx
        push cx
        mov bl, [cs:cb.kq_tail]
        cmp bl, [cs:cb.kq_head]
        je .x
        in al, 64h
        test al, 03h
        jnz .x
        xor bh, bh
        shl bx, 1
;        mov ax, [cs:cb+CB_KQ+bx]
        mov ax, cs:[bx+cb.kq]
        xchg al, ah
        out 64h, al
        mov cx, 4000
.w:     in al, 64h
        test al, 02h
        loopnz .w
        mov al, ah
        out 60h, al
        mov al, [cs:cb.kq_tail]
        inc al
        cmp al, WIN_KQLEN
        jb .s
        xor al, al
.s:     mov [cs:cb.kq_tail], al
.x:     pop cx
        pop bx
        pop ax
        ret
kq_drain endp

; ---------------------------------------------------------------------------
; INT 15h: track the BIOS pointing device state, so mouse packets are injected into
; the aux port only while a DOS mouse driver consumes them
int15 proc
        pushf
        cmp ah, 0C2h
        jne .chain
ifdef PKG_USB
        cmp al, 07h
        jne .n7
        mov word ptr [cs:cbx.cbfn+0], bx
        mov word ptr [cs:cbx.cbfn+2], es
.n7:    cmp al, 05h
        jne .n5
        mov [cs:cbx.psize], bh
.n5:
endif
        cmp al, 00h
        je .enab
        cmp al, 01h                     ; reset and initialize leave the device disabled
        je .off
        cmp al, 05h
        jne .dev
.off:
;        and word ptr [cs:cb.flags], ~CBF_AUXBIOS
        and word ptr [cs:cb.flags], NOT CBF_AUXBIOS
        jmp .dev
.enab:  and word ptr [cs:cb.flags], NOT CBF_AUXBIOS
        test bh, bh
        jz .dev
        or word ptr [cs:cb.flags], CBF_AUXBIOS
.dev:
ifdef PKG_USB
        ; a touchpad of ours: the BIOS talks to it itself (its answers go to the BIOS), the
        ; core programs it again afterwards
        test [cs:cbx.mode], 1
        jz .chain
        inc [cs:cbx.bios]
;        pushf           ;flags already pushed
        call [cs:old15]  ;far proc with IRET frame
        push bp
        mov bp,sp
        rcr word ptr [bp+6],1
        rol word ptr [bp+6],1
        pop bp
        dec [cs:cbx.bios]
        inc [cs:cbx.bioscnt]
        iret
endif
.chain:
       popf
       jmp [cs:old15]
int15 endp

; ---------------------------------------------------------------------------
; INT 2Fh: API, Windows enhanced mode startup/exit
if WIN30
	include win30x.inc
win30on           db 0            ; this driver hooks XMS for Windows 3.0 standard mode
endif

int2f proc
if WIN30
        cmp [cs:win30on], 0
        je .now30
        WIN30_INT2F old2f
.now30:
endif
        cmp ah, WIN_MPLEX
        je .ours
if WINENH
        cmp ax, 1605h
        je .winstart
        cmp ax, 1606h
        je .winexit
endif        
        jmp [cs:old2f]
.ours:
        cmp al, 00h
        jne .n1
        mov al, 0FFh
        mov bx, 3357h
        push cs
        pop es
        mov di, offset cb
        iret
.n1:    cmp al, 01h
        jne .n3
        push ds
        push ebx
        push ecx
        push edx
        push esi
        push edi
        test byte ptr [cs:cb.flags], CBF_VXD
        jz .apicore
        mov ax, 1
        call [cs:cb.vxd_entry]
        jmp .apiret
.apicore:
        mov ax, es
        movzx eax, ax
        shl eax, 4
        movzx ebx, bx
        add ebx, eax
        mov ax, FN_API
        call callcore
.apiret:
        pop edi
        pop esi
        pop edx
        pop ecx
        pop ebx
        pop ds
        iret
.n3:    cmp al, 03h                     ; BL bit 0: 4-byte wheel packets, bit 1: WINMOUSE reads the aux
        jne .n4                         ; port, bit 2: WINMOUSE reads the mouse mailbox
        and word ptr [cs:cb.flags], not (CBF_WHEEL4 or CBF_AUXWIN or CBF_MBOX)
        test bl, 4
        jz .r3a
        or word ptr [cs:cb.flags], CBF_MBOX
.r3a:
        test bl, 1
        jz .r3
        or word ptr [cs:cb.flags], CBF_WHEEL4
.r3:    test bl, 2
        jz .r3b
        or word ptr [cs:cb.flags], CBF_AUXWIN
.r3b:   xor ax, ax
        iret
.n4:    mov ax, 0FFFFh
        iret

if WINENH
.winstart:
        test dx, 1                      ; standard mode (DOSX)? then keep the DOS core
        jnz .chain
        pushf
        call [cs:old2f]
        test cx, cx                     ; ok to continue with win start?
        jnz .wsret
        cmp [cs:core_ok], 1
        jne .wsret
        push eax
        push ebx
        mov ax, FN_SHUTDOWN
        xor ebx, ebx
        call callcore
        mov [cs:handover], 1
        pop ebx
        pop eax
        test word ptr [cs:cb.opts], OPT_NOVXD
        jnz .wsret
 ifndef PKG_DISK
        cmp byte ptr [cs:cb.dosver+1], 7 ; Windows 95/98 load their Plug and Play VxD themselves
        jae .wsret
 endif
        @dprintf CStr("winstart: sis_ref=%lX",10), cs:sis_ref
        mov word ptr [cs:sis_next+0], bx
        mov word ptr [cs:sis_next+2], es
        push cs
        pop es
        mov bx, offset sis
.wsret: iret

.winexit:
        test dx, 1   ;standard mode?
        jnz .chain
        cmp [cs:handover], 0
        je .chain
        mov [cs:handover], 0
        push eax
        push ebx
        mov ax, FN_RESUME
        xor ebx, ebx
        call callcore
        pop ebx
        pop eax
.chain: jmp [cs:old2f]
endif
int2f endp

if WINENH
; ---------------------------------------------------------------------------
; INT 33h: the standard DOS mouse API, backed by the USB mouse. Position is kept up to date
; from the mouse mailbox the core fills (CBF_MBOX), so the same provider serves DOS programs
; and the Microsoft Mouse driver of Windows 1.0x / 2.x without any hook inside Windows.

; fold the accumulated mailbox motion into the absolute position and button state. CS = resident.
m33_pull proc
        push ax
        push bx
        push cx
        push dx
        push si
        mov ax, word ptr [cs:cb+304]             ; mb_dx
        mov bx, word ptr [cs:cb+306]             ; mb_dy
        mov word ptr [cs:cb+304], 0
        mov word ptr [cs:cb+306], 0
        add [cs:m33_mickx], ax
        add [cs:m33_micky], bx
        mov dl, [cs:cb+308]             ; mb_dz (wheel)
        mov byte ptr [cs:cb+308], 0
        add [cs:m33_wheel], dl
        mov cx, [cs:m33_x]
        add cx, ax
        mov ax, [cs:m33_xmin]
        cmp cx, ax
        jge .xh
        mov cx, ax
.xh:    mov ax, [cs:m33_xmax]
        cmp cx, ax
        jle .xo
        mov cx, ax
.xo:    mov [cs:m33_x], cx
        mov cx, [cs:m33_y]
        add cx, bx
        mov ax, [cs:m33_ymin]
        cmp cx, ax
        jge .yh
        mov cx, ax
.yh:    mov ax, [cs:m33_ymax]
        cmp cx, ax
        jle .yo
        mov cx, ax
.yo:    mov [cs:m33_y], cx
        ; buttons: bit0 left, bit1 right, bit2 middle
        mov al, [cs:cb+309]             ; mb_btn
        and al, 7
        mov ah, [cs:m33_lastbtn]
        mov [cs:m33_btn], al
        mov [cs:m33_lastbtn], al
        mov dl, al
        xor dl, ah                      ; changed buttons
        xor si, si                      ; button index
.bl:    mov bx, si
        mov cl, bl
        mov ch, 1
        shl ch, cl
        test dl, ch
        jz .bn
        shl bx, 1
        test al, ch
        jz .brel
        inc [cs:m33_pcnt+bx]       ; press
        mov cx, [cs:m33_x]
        mov [cs:m33_px+bx], cx
        mov cx, [cs:m33_y]
        mov [cs:m33_py+bx], cx
        jmp .bn
.brel:  inc [cs:m33_rcnt+bx]       ; release
        mov cx, [cs:m33_x]
        mov [cs:m33_rx+bx], cx
        mov cx, [cs:m33_y]
        mov [cs:m33_ry+bx], cx
.bn:    inc si
        cmp si, 3
        jb .bl
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        ret
m33_pull endp

int33 proc
        cmp [cs:m33_on], 0
        je .chain
        push ds
        push si
        push bp
        push cs
        pop ds
        cmp ax, 0
        je .reset
        cmp ax, 1
        je .show
        cmp ax, 2
        je .hide
        cmp ax, 3
        je .getpos
        cmp ax, 4
        je .setpos
        cmp ax, 5
        je .press
        cmp ax, 6
        je .release
        cmp ax, 7
        je .xrange
        cmp ax, 8
        je .yrange
        cmp ax, 0Bh
        je .motion
        cmp ax, 0Ch
        je .sethand
        cmp ax, 11h
        je .wheel
        cmp ax, 24h
        je .version
        ; unhandled: return harmless
        pop bp
        pop si
        pop ds
        iret
.reset:
        or word ptr [cs:cb.flags], CBF_MBOX
        mov [m33_x], 320
        mov [m33_y], 100
        mov [m33_btn], 0
        mov [m33_lastbtn], 0
        mov [m33_show], 0FFFFh
        mov [m33_xmin], 0
        mov [m33_xmax], 639
        mov [m33_ymin], 0
        mov [m33_ymax], 199
        mov [m33_hand], 0
        mov ax, 0FFFFh                  ; mouse installed
        mov bx, 2                       ; two buttons
        jmp .out
.show:  inc [m33_show]
        jmp .ok
.hide:  dec [m33_show]
        jmp .ok
.getpos:
        call m33_pull
        mov cx, [m33_x]
        mov dx, [m33_y]
        xor bx, bx
        mov bl, [m33_btn]
        cmp [m33_wmode], 0
        je .out
        mov bh, [m33_wheel]             ; CuteMouse wheel delta in BH, then cleared
        mov [m33_wheel], 0
        jmp .out
.setpos:
        mov [m33_x], cx
        mov [m33_y], dx
        jmp .ok
.press:
        call m33_pull
        and bx, 1                       ; button number (0 left, 1 right)
        mov si, bx
        shl si, 1
        mov cx, [m33_px+si]             ; x at the last press
        mov dx, [m33_py+si]             ; y at the last press
        mov bx, [m33_pcnt+si]           ; press count since the last call
        mov [m33_pcnt+si], 0
        xor ax, ax
        mov al, [m33_btn]               ; current button state
        jmp .out
.release:
        call m33_pull
        and bx, 1
        mov si, bx
        shl si, 1
        mov cx, [m33_rx+si]
        mov dx, [m33_ry+si]
        mov bx, [m33_rcnt+si]
        mov [m33_rcnt+si], 0
        mov ax, word ptr [m33_btn]
        and ax, 7
        jmp .out
.xrange:
        mov [m33_xmin], cx
        mov [m33_xmax], dx
        jmp .ok
.yrange:
        mov [m33_ymin], cx
        mov [m33_ymax], dx
        jmp .ok
.motion:
        call m33_pull
        mov cx, [m33_mickx]
        mov dx, [m33_micky]
        mov [m33_mickx], 0
        mov [m33_micky], 0
        jmp .out
.sethand:
        mov word ptr [m33_hand+0], dx
        mov word ptr [m33_hand+2], es
        mov [m33_mask], cx
        jmp .ok
.wheel:
        ; CuteMouse wheel API: declare wheel support and let the client read it itself,
        ; so the wheel-to-keys fallback in the core stops for this client.
        mov [m33_wmode], 1
        or word ptr [cs:cb+300], 1          ; CB_WHEELCTL bit 0
        mov ax, 574Dh                   ; 'WM'
        xor bx, bx
        mov cx, 1                        ; wheel present
        jmp .out
.version:
        mov bx, 0631h                   ; report version 6.31
        mov cx, 0400h                   ; CH = type 4 (PS/2), CL = 0
        jmp .out
.ok:    pop bp
        pop si
        pop ds
        iret
.out:   pop bp
        pop si
        pop ds
        iret
.chain: jmp [cs:old33]
int33 endp
endif

; ---------------------------------------------------------------------------
; timer: drive the DOS-mode USB stack
int08 proc
        pushf
        call [cs:old08]
;        call dos_safe
;        jc .x
        call do_poll
.x:     iret
int08 endp

; DOS idle: DOS is waiting for console input and may be interrupted safely
int28 proc
        pushf
        call [cs:old28]
if PROTI13
        cmp [cs:in13], 0
        jne .x
endif
        pushf
        cli
        call do_poll
        popf
.x:     iret
int28 endp

if PROTI13
; BIOS disk calls must not be interrupted by a mode switch: count them
int13 proc
        inc [cs:in13]
        pushf
        call [cs:old13]
        push bp
        mov bp,sp
        rcr word ptr [bp+6],1
        rol word ptr [bp+6],1
        pop bp
        dec [cs:in13]
        iret
int13 endp
endif

; CF clear when the interrupted code may be suspended for a poll: DOS is not inside
; a function (InDOS, critical error) and no BIOS disk call is in progress. DOS calls
; HIMEM and the BIOS from inside its functions; a mode switch in the middle of those
; (A20 handling, block moves, BIOS 32-bit transitions) is not safe.
if DEFERRED
dos_safe proc
if PROTI13
        cmp [cs:in13], 0
        jne .no
endif
        push ds
        push bx
        lds bx, [cs:indos_ptr]
        cmp word ptr [bx-1], 0
        pop bx
        pop ds
        jne .no
        clc
        ret
.no:    stc
        ret
dos_safe endp
endif

; poll the core on the private stack; interrupts disabled
do_poll proc
        cmp [cs:dos_usb], 0
        je .x
        cmp [cs:handover], 0
        jne .x
        cmp [cs:busy], 0
        jne .x
        test byte ptr [cs:cb.flags], CBF_VXD
        jnz .x
if ?STKIRQ        
        cmp [cs:irq_onstk], 0
        jne .x
        mov [cs:irq_onstk], 1
        mov [cs:irq_sp], sp
        mov [cs:irq_ss], ss
        push cs
        pop ss
        mov sp, offset irq_stack_top
endif
        pushad
        push ds
        push es
if DEFERRED        
        ; interrupts that arrived at an unsafe moment first
        mov cx, [cs:irq_deferred]
        test cx, cx
        jz .poll
        mov [cs:irq_deferred], 0
        xor ebx, ebx
.dirq:  shr cx, 1
        jnc .dnext
        mov ax, FN_IRQ
        call callcore
        call irq_unmask
.dnext: inc bx
        test cx, cx
        jnz .dirq
endif        
.poll:  mov ax, FN_POLL
        xor ebx, ebx
        call callcore
        call kq_drain
        pop es
        pop ds
        popad
if ?STKIRQ
        lss sp, dword ptr [cs:irq_sp]
        mov [cs:irq_onstk], 0
endif
ifdef PKG_USB
        call aux_deliver
endif
.x:     ret
do_poll endp

; BL = IRQ: unmask it in the PIC
irq_unmask proc
        push ax
        push cx
        mov cl, bl
        mov ah, 1
        cmp cl, 8
        jae .hi
        shl ah, cl
        not ah
        in al, 21h
        and al, ah
        out 21h, al
        jmp .x
.hi:    sub cl, 8
        shl ah, cl
        not ah
        in al, 0A1h
        and al, ah
        out 0A1h, al
.x:     pop cx
        pop ax
        ret
irq_unmask endp

; keyboard / aux interrupts: after the owner read port 60h, push the next queued byte
int09 proc
        pushf
        call [cs:old09]
        call kq_drain
        iret
int09 endp

ifdef PKG_USB
; IRQ 12: while DAIUSB drives a PS/2 touchpad its bytes are queued for the core (decoded at
; once when the moment is safe, else at the next poll); the BIOS gets them during its own
; pointing device calls
int74 proc
        test [cs:cbx.mode], 1
        jz .bios
        cmp [cs:cbx.bios], 0
        jne .bios
        push ax
        in al, 64h
        and al, 21h
        cmp al, 21h
        jne .notaux
        in al, 60h
        push bx
        xor bh, bh
        mov bl, [cs:cbx.qhead]
        mov [cs:cbx.q+bx], al
        inc bl
        and bl, 63
        cmp bl, [cs:cbx.qtail]
        je .full
        mov [cs:cbx.qhead], bl
.full:  pop bx
        mov al, 20h
        out 0A0h, al
        out 20h, al
        pop ax
        call aux_core
        iret
.notaux:
        pop ax
.bios:  pushf
        call [cs:old74]
        call kq_drain
        iret
int74 endp

; the core decodes the queued aux bytes now if DOS may be interrupted, then the packets go
; to the DOS mouse driver; all registers kept
aux_core proc
        cmp [cs:handover], 0
        jne .x
        cmp [cs:busy], 0
        jne .x
;        call dos_safe
;        jc .x
if ?STKIRQ
        cmp [cs:irq_onstk], 0
        jne .x
        mov [cs:irq_onstk], 1
        mov [cs:irq_sp], sp
        mov [cs:irq_ss], ss
        push cs
        pop ss
        mov sp, offset irq_stack_top
endif
        push eax
        push ebx
        mov ax, FN_IRQ
        mov ebx, 12
        call callcore
        pop ebx
        pop eax
if ?STKIRQ
        lss sp, dword ptr [cs:irq_sp]
        mov [cs:irq_onstk], 0
endif
.x:     call aux_deliver
        ret
aux_core endp

; packets of the core to the pointing device BIOS callback, as the BIOS's IRQ 12 handler
; would call it: status, X, Y, Z pushed as words, far call
aux_deliver proc
        cmp [cs:auxdeliv], 0
        jne .r
        mov [cs:auxdeliv], 1
        pushad
        push ds
        push es
.l:     xor bh, bh
        mov bl, [cs:cbx.ptail]
        cmp bl, [cs:cbx.phead]
        je .done
        inc [cs:cbx.ptail]
        and [cs:cbx.ptail], WIN_AUXPK - 1
        test word ptr [cs:cb.flags], CBF_AUXBIOS
        jz .l
        cmp word ptr [cs:cbx.cbfn+2], 0
        je .l
        shl bx, 2
        xor ah, ah
        mov al, [cs:cbx.pk+bx]
        push ax
        mov al, [cs:cbx.pk+bx+1]
        push ax
        mov al, [cs:cbx.pk+bx+2]
        push ax
        mov al, [cs:cbx.pk+bx+3]
        push ax
        call [cs:cbx.cbfn]
        add sp, 8
        jmp .l
.done:  pop es
        pop ds
        popad
        mov [cs:auxdeliv], 0
.r:     ret
aux_deliver endp
else
int74 proc
        pushf
        call far [cs:old74]
        call kq_drain
        iret
int74 endp
endif

; USB host controller IRQs
IRQNO = 0
irqs0:
	rept 16
	push IRQNO
	jmp irq_common
if IRQNO eq 0
size_irqstubs equ $ - irqs0
endif
IRQNO = IRQNO + 1
	endm
	org $-2	;skip the last "jmp short"

irq_common proc
        sub sp,2
        push bp
        mov bp,sp
        push bx
        push ax
        mov bx,[bp+2*2]
        cmp [cs:handover], 0
        jne .chain
        cmp [cs:busy], 0
        jne .chain
if ?STKIRQ
        cmp [cs:irq_onstk], 0
        jne .chain
endif
if DEFERRED
        call dos_safe
        jnc .now
        ; A line shared with another device is never masked: its driver (e.g. the BIOS disk
        ; code in the middle of INT 13h) may wait for that interrupt. Our controllers stop
        ; asserting it (PCI command register: INTx disable) and the interrupt is passed on;
        ; the core serves them and switches INTx back on at the next safe poll.
        bts [cs:irq_deferred], bx
        bt [cs:cb.shirq], bx
        jnc .mask
        call intx_off
        jmp .chain
.mask:
        ; unsafe moment: mask the line, acknowledge it and service it at the next poll
        cmp bl, 8
        jae .mhi
        in al, 21h
        bts ax, bx
        out 21h, al
        mov al, 20h
        out 20h, al
        jmp .mdone
.mhi:   in al, 0A1h
        sub bx, 8
        bts ax, bx
        out 0A1h, al
        mov al, 20h
        out 0A0h, al
        out 20h, al
.mdone:
        pop ax
        pop bx
        pop bp
        add sp,2+2
        iret
endif
.now:
if ?STKIRQ
        mov [cs:irq_onstk], 1
        mov [cs:irq_sp], sp
        mov [cs:irq_ss], ss
        push cs
        pop ss
        mov sp, offset irq_stack_top
endif
        push eax
        push ebx
        movzx ebx, bx
        mov ax, FN_IRQ
        call callcore
        mov [cs:irqchain], eax
        call kq_drain
        pop ebx
        pop eax
if ?STKIRQ
        lss sp, dword ptr [cs:irq_sp]
        mov [cs:irq_onstk], 0
endif
ifdef PKG_USB
        call aux_deliver
endif
        cmp [cs:irqchain], 1
        jne .chain
        cmp bl, 8
        mov al, 20h
        jb .m
        out 0A0h, al
.m:
        out 20h, al
        pop ax
        pop bx
        pop bp
        add sp,2+2
        iret
.chain:
		shl bx, 2
		mov ax,word ptr cs:[bx+oldirq+0]
		mov bx,word ptr cs:[bx+oldirq+2]
		mov [bp+1*2],ax
		mov [bp+2*2],bx
		pop ax
		pop bx
		pop bp
		retf
irq_common endp

ifdef ?KD
int41 proc
		iret   ;just to avoid a protection exception in case no PL0 debugger is loaded
int41 endp
endif

if DEFERRED
; AL = IRQ: set INTx disable in the PCI command register of our controllers on that line
intx_off proc
        push eax
        push ecx
        push edx
        push si
        mov cl, al
        mov dx, 0CF8h
        in eax, dx
        push eax                        ; the interrupted code may be between CF8h and CFCh
        xor si, si
.n:     cmp [cs:cb.hcirq+si], cl
        jne .nx
        push si
        shl si, 1
        movzx eax, word ptr cs:[cb.hcbdf+si]
        pop si
        shl eax, 8
        or eax, 80000004h
        mov dx, 0CF8h
        out dx, eax
        mov dx, 0CFCh
        in ax, dx
        or ax, 0400h
        out dx, ax
.nx:    inc si
        cmp si, 8
        jb .n
        pop eax
        mov dx, 0CF8h
        out dx, eax
        pop si
        pop edx
        pop ecx
        pop eax
        ret
intx_off endp
endif

ifdef PKG_DISK
; ---------------------------------------------------------------------------
; Intel AHCI option ROM bugs with VDS (EMM386 and other DOS memory managers), the DOS
; part of what AHCIFIX.386/AHCIFIXD.SYS do: the ROM unlocks DMA regions with the
; descriptor in DS:DI instead of ES:DI, and uses the first bytes of the EBDA (pointing
; device data) as a DMA area. While a BIOS disk call runs, INT 4Bh goes through
; vds_filter. In Windows enhanced mode WINDISK.386 does the same in protected mode.
int13d proc
        cmp [cs:handover], 0
        jne .pass
        cmp [cs:vds_active], 0
        jne .pass
        push ax
        push es
        mov ax, 40h
        mov es, ax
        test byte ptr [es:7Bh], 20h         ; VDS services present?
        pop es
        pop ax
        jz .pass
        mov [cs:vds_active], 1
        push eax
        push es
        xor ax, ax
        mov es, ax
        mov eax, [es:4Bh*4]
        mov [cs:old4b], eax
        mov word ptr es:[4Bh*4+0], offset vds_filter
        mov word ptr es:[4Bh*4+2], cs
        pop es
        pop eax
        pushf
        call [cs:old13d]
        push eax
        push es
        push 0
        pop es
        mov eax, [cs:old4b]
        mov es:[4Bh*4], eax
        pop es
        pop eax
        mov [cs:vds_active], 0
        retf 2    ;!!! copy C flag to stack frame and use IRET! 
.pass:  jmp [cs:old13d]
int13d endp

;--- this is our VDS ( int 4Bh ) hook while int 13h is running

vds_filter proc
        cmp ah, 81h
        jne .pass
        cmp al, 03h                     ; lock DMA region
        je .lock
        cmp al, 05h                     ; scatter/gather lock
        je .lock
        cmp al, 04h                     ; unlock DMA region
        je .unlock
        cmp al, 06h                     ; scatter/gather unlock
        jne .pass
.unlock:
        cmp dword ptr [es:di+12], 0     ; no physical address: not the locked descriptor
        jne .unl2
        push ax                         ; swap ES and DS for the memory manager ..
        mov ax, es
        push ds
        pop es
        mov ds, ax
        pop ax
        pop word ptr [cs:vds_ret+0]     ; .. and back on the way out
        pop word ptr [cs:vds_ret+2]
        push cs
        push offset vds_unswap
.unl2:  call vds_in_ebda
        jne .pass
        cmp [cs:ebda_saved], 0
        je .pass
        push si                         ; the region is free again: restore the EBDA
        push di
        push cx
        push ds
        push es
        push cs
        pop ds
        mov si, offset ebda_buf
        push ax
        mov ax, 40h
        mov es, ax
        mov es, [es:0Eh]
        pop ax
        xor di, di
        mov cx, 6Ch / 4
        cld
        rep movsd
        pop es
        pop ds
        pop cx
        pop di
        pop si
        mov [cs:ebda_saved], 0
        jmp .pass
.lock:  call vds_in_ebda
        jne .pass
        push si
        push di
        push cx
        push ds
        push es
        push ax
        mov ax, 40h
        mov ds, ax
        mov ds, [ds:0Eh]
        pop ax
        push cs
        pop es
        xor si, si
        mov di, offset ebda_buf
        mov cx, 6Ch / 4
        cld
        rep movsd
        pop es
        pop ds
        pop cx
        pop di
        pop si
        mov [cs:ebda_saved], 1
.pass:  jmp [cs:old4b]

vds_unswap:                             ; the memory manager returned here (flags restored)
        push ax
        mov ax, es
        push ds
        pop es
        mov ds, ax
        pop ax
        jmp [cs:vds_ret]

; ZF set when the DMA region of the descriptor at ES:DI starts in the first 6Ch bytes
; of the EBDA
vds_in_ebda:
        push ax
        push ds
        mov ax, 40h
        mov ds, ax
        mov ax, [ds:0Eh]
        pop ds
        cmp [es:di+8], ax
        jne .x
        cmp dword ptr [es:di+4], 6Ch
        jae .no
        cmp ax, ax
        jmp .x
.no:    or al, 1                        ; ZF clear (AL restored below)
.x:     pop ax
        ret

vds_filter endp

endif

	@idata

; ===========================================================================
; initialization (discarded after INIT)
; ===========================================================================
init_ok         db 0
	align 4
cmdline         dd 0
coresize        dd 0
imgtotal        dd 0
filesize        dd 0
fhandle         dw 0
emb_kb          dw 0
emb_off         dd 0            ; offset of the 4K-aligned window start inside the EMB
vcpi_ok         db 0
	align 4
pathbuf         db 96 dup (0)

XMSBLK struct
len      dd ?
hSrc     dw ?
ofsSrc   dd ?
hDst     dw ?
ofsDst   dd ?
XMSBLK ends

xmove XMSBLK <>

msg_banner      db BANNER, 13, 10, '$'
msg_no386       db DRVNAME, ': 386 or later required', 13, 10, '$'
msg_notsc       db DRVNAME, ': CPU without time stamp counter (Pentium or later required)', 13, 10, '$'
msg_noxms       db DRVNAME, ': XMS driver (HIMEM.SYS) not loaded', 13, 10, '$'
msg_noemb       db DRVNAME, ': cannot allocate extended memory', 13, 10, '$'
msg_nofile      db DRVNAME, ': cannot read ', COREFILE, 13, 10, '$'
msg_badfile     db DRVNAME, ': ', COREFILE, ' is invalid', 13, 10, '$'
msg_v86         db DRVNAME, ': V86 mode without VCPI server, core disabled', 13, 10, '$'
msg_units1      db DRVNAME, ': drives $'
msg_units2      db ':$'
msg_nounits     db DRVNAME, ': no drive letters assigned', 13, 10, '$'
msg_crlf        db 13, 10, '$'
msg_nodisk      db DRVNAME, ': no disk found, not installed (/S shows the full probe log)', 13, 10, '$'
msg_chrdev      db DRVNAME, ': no drive letters; resident for Windows', 13, 10, '$'
chrname         db 'WINDISK$'
msg_vcpi        db DRVNAME, ': entering protected mode through VCPI', 13, 10, '$'
msg_usb         db DRVNAME, ': ', DOSACTIVE, 13, 10, '$'
ifdef PKG_AUDIO
msg_nosnd       db DRVNAME, ': no sound hardware found, not installed (/S shows the probe log)', 13, 10, '$'
endif
corename        db COREFILE, 0
vxdname         db VXDFILE, 0
sizevxdname equ $ - vxdname

	.code _ITEXT

print proc
        push ax
        push ds
        push cs
        pop ds
        mov ah, 09h
        int 21h
        pop ds
        pop ax
        ret
print endp

	include int13.inc

do_init proc far
        push ds
        ; 386 check: FLAGS bits 12-15 behave differently on 8086/286
        push ax
        pushf
        pop ax
        or ax, 7000h
        push ax
        popf
        pushf
        pop ax
        test ax, 7000h
        pop ax
        jnz .is386
        push dx
        mov dx, offset msg_no386
        call print
        pop dx
        pop ds
        ret
.is386:
        push es
        pushad
        push cs
        pop ds
        mov [rm_seg], cs
        mov [cb.drvseg], cs
        mov [intrvec], offset interrupt
        mov dx, offset msg_banner
        call print
        ; CB defaults
        mov [cb.magic], 42433357h
        mov [cb.version], 0100h
        mov [cb.size_], sizeof wincb
        mov byte ptr [cb.mplex], WIN_MPLEX
        mov [cb.slotreq], DEFSLOTS or 80h  ; default: grows with the partitions found
        les bx, [reqptr]
        mov al, [es:bx+16h]
        mov [cb.firstdrive], al
        mov eax, [es:bx+12h]
        mov [cmdline], eax
        mov ah, 30h
        int 21h
        xchg al, ah
        mov [cb.dosver], ax
        movzx eax, [rm_seg]
        shl eax, 4
        mov [drv_lin], eax
        add eax, offset cb
        mov [cb.cb_lin], eax

        call parse_cmdline
if 0;def PKG_USB
        ; MS-DOS 7 (Windows 95/98): the Plug and Play VxD and its port driver give the disks
        ; their letters; DOS letters only with /DOSDISK
        cmp byte ptr [cb.dosver+1], 7
        jb .dosdisk
        test [cb.opts2], OPT2_DOSDISK
        jnz .dosdisk
        or [cb.opts2], OPT2_NODISK
        mov [cb.slotreq], 0
.dosdisk:
endif
ifndef PKG_DISK
        or word ptr [cb.opts], OPT_USB   ; core in DOS and standard mode unless /WIN
        test word ptr [cb.opts], OPT_WINONLY
        jz .optdone
        and word ptr [cb.opts], not OPT_USB
.optdone:
else
        and word ptr [cb.opts], not OPT_USB
endif

        ; CPUID / TSC
        pushfd
        pop eax
        mov ecx, eax
        xor eax, 200000h
        push eax
        popfd
        pushfd
        pop eax
        push ecx
        popfd
        xor eax, ecx
        test eax, 200000h
        jz .notsc
        mov eax, 1
        .586
        cpuid
        .386
        test dl, 10h
        jnz .tscok
.notsc: mov dx, offset msg_notsc
        call print
        jmp init_fail
.tscok:
        ; XMS
        mov ax, 4300h
        int 2Fh
        cmp al, 80h
        je .xms
        mov dx, offset msg_noxms
        call print
        jmp init_fail
.xms:   mov ax, 4310h
        int 2Fh
        mov word ptr [xmsentry+0], bx
        mov word ptr [xmsentry+2], es
if 0
        ; Windows 3.0 standard mode fix, once (WIN30FIX.COM or another WIN driver may have it)
        push es
        mov ax, 0D6FFh
        int 2Fh
        pop es
        cmp ax, 0FFFFh
        je .win30have
        mov byte ptr [win30on], 1
        mov ax, word ptr [xmsentry+0]
        mov word ptr [win30xms+0], ax
        mov ax, word ptr [xmsentry+2]
        mov word ptr [win30xms+2], ax
.win30have:
endif
        push cs
        pop es

        ; V86 mode needs VCPI
        smsw ax
        test al, 1
        jz .realmode
        call vcpi_detect
        jnc .vcpiok
        mov dx, offset msg_v86
        call print
        jmp init_fail
.vcpiok:
        mov [vcpi_ok], 1
        test word ptr [cb.opts], OPT_VERBOSE
        jz .realmode
        mov dx, offset msg_vcpi
        call print
.realmode:
        call load_core
        jc init_fail
        call setup_pm
        jc init_fail
        call read_bios_mbrs
        call read_bds
        mov [core_ok], 1
        or word ptr [cb.flags], CBF_DOSCORE
        mov eax, [drv_lin]
        add [params.mbr_lin], eax

        ; core_init(params)
        mov ax, FN_INIT
        mov ebx, [drv_lin]
        add ebx, offset params
        call callcore
ifdef PKG_AUDIO
        ; firmware files the core asked for (Intel audio DSP): loaded into XMS, then the
        ; core goes on with the sound devices
.fwloop:
        test word ptr [cb.flags], CBF_FWREQ
        jz .fwdone
        and word ptr [cb.flags], not CBF_FWREQ
        call load_fw
        mov ax, FN_FILEDONE
        xor ebx, ebx
        call callcore
        jmp .fwloop
.fwdone:
endif

ifndef PKG_USB
 ifdef PKG_DISK
        ; No drive letters to serve. With disks found the driver stays for Windows (VxD:
        ; 32-bit disk access, AHCI BIOS fix) as a character device: DOS reads the device
        ; attributes after INIT, so the header is turned into a character device header.
        cmp [cb.nunits], 0
        jne .serve
        test word ptr [cb.flags], CBF_HAVEDISK
        jz .unload
        mov word ptr [hdr+4], 8000h
        mov si, offset chrname
        mov di, offset hdr_units
        push cs
        pop es
        mov cx, 8
        rep movsb
        or word ptr [cb.flags], CBF_CHARDEV
        mov dx, offset msg_chrdev
        call print
        jmp .serve
 else
        ; sound devices found: resident as the character device WINAUD$
        test word ptr [cb.flags], CBF_HAVEDISK
        jz .unload
        or word ptr [cb.flags], CBF_CHARDEV
        jmp .serve
 endif
.unload:
        mov ax, FN_SHUTDOWN
        xor ebx, ebx
        call callcore
        mov [core_ok], 0
 ifdef PKG_AUDIO
        call free_fw
 endif
        mov dx, [emb_handle]
        mov ah, 0Dh
        call [xmsentry]
        mov dx, [emb_handle]
        mov ah, 0Ah
        call [xmsentry]
 ifdef PKG_DISK
        mov dx, offset msg_nodisk
 else
        mov dx, offset msg_nosnd
 endif
        call print
        jmp init_fail
.serve:
endif
        ; DOS-mode USB hooks
        test word ptr [cb.opts], OPT_USB
        jz .nousb
        mov [dos_usb], 1
        or word ptr [cb.flags], CBF_USB
        push es
        push bx
        mov ah, 34h                     ; InDOS flag address
        int 21h
        mov word ptr [indos_ptr+0], bx
        mov word ptr [indos_ptr+2], es
        pop bx
        pop es

        call get_biosmap
        and al,al
        jz @F
        mov al,13h
        mov di, offset old13s
        mov dx, offset int13s
        call hook
@@:
        call hook_irqs                  ; before INT 08h can poll (INTx goes on at the first poll)
        mov dx, offset msg_usb
        call print
        mov al, 08h
        mov di, offset old08
        mov dx, offset int08
        call hook
ifdef PKG_USB
        mov al, 09h
        mov di, offset old09
        mov dx, offset int09
        call hook
        mov al, 74h
        mov di, offset old74
        mov dx, offset int74
        call hook
        mov al, 15h
        mov di, offset old15
        mov dx, offset int15
        call hook
 if WINENH
        ; INT 33h (DOS mouse API): provide the USB mouse to INT 33h clients (DOS programs and
        ; the Microsoft Mouse driver of Windows 1.0x / 2.x). A real DOS mouse driver loaded
        ; afterwards hooks INT 33h ahead of this and keeps priority.
        mov al, 33h
        mov di, offset old33
        mov dx, offset int33
        call hook
        mov [m33_on], 1
 endif
endif
if PROTI13
        mov al, 13h
        mov di, offset old13
        mov dx, offset int13
        call hook
endif
        mov al, 28h
        mov di, offset old28
        mov dx, offset int28
        call hook
.nousb:
ifdef PKG_DISK
        mov al, 13h
        mov di, offset old13d
        mov dx, offset int13d
        call hook
endif
        mov al, 2Fh
        mov di, offset old2f
        mov dx, offset int2f
        call hook
if WINENH
        ; SIS for Windows enhanced mode
        mov word ptr [sis_path+0], offset cb.vxdpath
        mov [sis_path+2], cs
        mov word ptr [sis_ref+0], offset cb
        mov [sis_ref+2], cs
endif
        test word ptr [cb.flags], CBF_CHARDEV
        jz .block
        les bx, [reqptr]
        mov byte ptr[es:bx+0Dh], 0
        mov word ptr [es:bx+0Eh], offset resident_end
        mov [es:bx+10h], cs
        mov word ptr [es:bx+3], 0100h
        jmp init_ret
.block:
        ; at least one unit, otherwise DOS discards the driver
        cmp [cb.nunits], 0
        jne .haveunits
        mov [cb.nunits], 1
        mov [cb.units.type_], 2       ; UT_SLOT
        mov dx, offset msg_nounits
        call print
.haveunits:
        ; BPB pointer array
        movzx cx, [cb.nunits]
        xor si, si
        mov ax, offset cb.units + winunit.bpb
.bpb:   mov [cb.bpbptr+si], ax
        add ax, sizeof winunit
        add si, 2
        loop .bpb
        call show_units
        les bx, [reqptr]
        mov al, [cb.nunits]
        mov [es:bx+0Dh], al
        mov [hdr_units], al
        mov word ptr [es:bx+0Eh], offset resident_end
        mov [es:bx+10h], cs
        mov word ptr [es:bx+12h], offset cb.bpbptr
        mov [es:bx+14h], cs
        mov word ptr [es:bx+3], 0100h
        jmp init_ret
init_fail:
        les bx, [reqptr]
        mov byte ptr [es:bx+0Dh], 0
        mov word ptr [es:bx+0Eh], 0
        mov [es:bx+10h], cs
        mov word ptr [es:bx+3], 810Ch
init_ret:
        popad
        pop es
        pop ds
        ret
do_init endp

ifdef ?MZ
	.data
endif
	align 4
; core_init parameters
params label core_params
p_pool_lin      dd 0
p_pool_phys     dd 0
p_pool_size     dd 0
p_cb_lin        dd 0
p_mode          dd 1
p_flags         dd 0
p_mbr_lin       dd offset mbrbuf
                dd 0, 0

ifdef ?MZ
	.code _ITEXT
endif

; AL = vector, DI = old vector slot, DX = new handler
hook proc
        push es
        push bx
        push ax
        mov ah, 35h
        int 21h
        mov [di+0], bx
        mov [di+2], es
        pop ax
        push ax
        mov ah, 25h
        int 21h
        pop ax
        pop bx
        pop es
        ret
hook endp

;--- hook irqs 0-15 depending on irqmask

hook_irqs proc
        mov cx, 0
.l:
        bt [cb.irqmask], cx
        jnc .n
;--- di = address stored old irq
        mov di, cx
        shl di, 2
        add di, offset oldirq
;--- ds:dx = address new irq
        mov ax, size_irqstubs
        mul cx
        mov dx, offset irqs0
        add dx, ax

        mov al, cl
        add al, 08h
        cmp cl, 8
        jb .lo
        add al, 70h - 10h
.lo:
        call hook
        ; unmask in the PIC
        cmp cl, 8
        jb .m1
        in al, 0A1h
        mov ah, 1
        push cx
        sub cl, 8
        shl ah, cl
        pop cx
        not ah
        and al, ah
        out 0A1h, al
        in al, 21h
        and al, 0FBh
        out 21h, al
        jmp .n
.m1:    in al, 21h
        mov ah, 1
        shl ah, cl
        not ah
        and al, ah
        out 21h, al
.n:     inc cx
        cmp cx, 16
        jb .l
        ret
hook_irqs endp

badoption proc
        mov si,offset tok
nextchr:
        lodsb
        cmp al,0
        jz @F
        mov dl,al
        mov ah,2
        int 21h
        jmp nextchr
@@:
        mov dl,'?'
        mov ah,2
        int 21h
        mov dx,offset msg_crlf
        call print
        ret
badoption endp

getnum proc
        xor ax, ax
.sd:    movzx dx, byte ptr [si]
        sub dl, '0'
        jc .se
        cmp dl, 9
        ja .se
        imul ax, ax, 10
        add ax, dx
        inc si
        jmp .sd
.se:
        ret
getnum endp        

; ---------------------------------------------------------------------------
parse_cmdline proc
        les si, [cmdline]
        ; copy the driver path to pathbuf
        xor di, di
.p:     mov al, [es:si]
        cmp al, ' '
        jbe .pe
        cmp al, '/'
        je .pe
        mov [pathbuf+di], al
        inc si
        inc di
        cmp di, 80
        jb .p
.pe:    mov [pathbuf+di], 0
        ; options
.o:     mov al, [es:si]
        cmp al, 13
        je .done
        cmp al, 10
        je .done
        test al, al
        jz .done
        cmp al, '/'
        je .opt
        cmp al, '-'
        je .opt
        inc si
        jmp .o
.opt:   inc si
        ; token -> tok (upper case)
        xor di, di
.tk:    mov al, [es:si]
        cmp al, ' '
        jbe .te
        cmp al, '/'
        je .te
        cmp al, 'a'
        jb .tu
        cmp al, 'z'
        ja .tu
        sub al, 20h
.tu:    cmp di, 15
        jae .tn
        mov [tok+di], al
        inc di
.tn:    inc si
        jmp .tk
.te:    mov [tok+di], 0

ifdef PKG_USB
        cmp dword ptr [tok], 'EEPS'    ; /SPEED:n  pointer speed, 25..400 percent
        jne .nspd
        cmp word ptr [tok+4], ':D'
        jne .nspd
        push si
        mov si, offset tok+6
        call getnum
        cmp ax, 25
        jae @F
        mov ax, 25
@@:     cmp ax, 400
        jbe @F
        mov ax, 400
@@:     shr ax, 1
        mov [wdos.mspeed], al
        pop si
        jmp .o
.nspd:
endif
        cmp word ptr [tok], ':R'
        jne .tab
        push si
        mov si, offset tok+2
        call getnum
.one:   cmp ax, WIN_MAXUNITS
        jbe @F
        mov al, WIN_MAXUNITS
@@:     mov [cb.slotreq], al
        pop si
        jmp .o

.tab:   push si
        mov si, offset optab
        mov bx, offset cb.opts
.t:     lodsd
        mov edx, eax
        test edx, edx
        jnz .t1
        cmp bx, offset cb.opts
        mov si, offset optab2
        mov bx, offset cb.opts2
        je .t
        call badoption
        pop si
        jmp .o
.t1:
        xor di, di
.cmp:   lodsb
        cmp al, [tok+di]
        jne .ne
        test al, al
        jz .eq
        inc di
        jmp .cmp
.ne:
        dec si
.sk:
        lodsb
        cmp al,0
        jne .sk
        jmp .t
.eq:
        or [bx], edx
        pop si
        jmp .o
.done:
        ; directory part of the path
        mov di, 0
        mov bx, 0
.d:     mov al, [pathbuf+di]
        test al, al
        jz .de
        cmp al, '\'
        jne .dn
        lea bx, [di+1]
.dn:    inc di
        jmp .d
.de:    ; core path in pathbuf, vxd path in CB
        push cs
        pop es
        mov si, offset corename
        lea di, [pathbuf+bx]
        push bx
.c1:    lodsb
        stosb
        test al, al
        jnz .c1
        pop bx
if WINENH
        mov cx, bx
        mov si, offset pathbuf
        mov di, offset cb.vxdpath
        rep movsb
        mov cl, sizevxdname
        mov si, offset vxdname
        rep movsb
        @dprintf CStr("parse_cmdline: cb.vxdpath=%s",10), addr cb.vxdpath
endif
        ret

ifdef ?MZ
	.data
endif
tok     db 16 dup (0)

; option bit, name (second table: bits of the second option word)

optab2 label byte
ifdef PKG_USB
        dd OPT2_NOTB
        db 'NOTB', 0
        dd OPT2_NOTBPCIE
        db 'NOTBPCIE', 0
        dd OPT2_NOTBUSB
        db 'NOTBUSB', 0
        dd OPT2_PCIHP
        db 'PCIHP', 0
;        dd OPT2_DOSDISK
;        db 'DOSDISK', 0
        dd OPT2_NOPS2
        db 'NOPS2', 0
        dd OPT2_NOTP
        db 'NOTP', 0
        dd OPT2_NOSMB
        db 'NOSMB', 0
        dd OPT2_NOPOLL		;JAIUSB: added to force IRQ mode
        db 'NOPOLL', 0
endif
ifdef PKG_AUDIO
        dd OPT2_DSP
        db 'DSP', 0
        dd OPT2_DMIC
        db 'DMIC', 0
        dd OPT2_NODSP
        db 'NODSP', 0
endif
        dd OPT2_NORELOC
        db 'NORELOC', 0
        dd OPT2_ALL4G
        db 'ALL4G', 0
        dd 0
optab label byte
ifdef PKG_USB
        dd OPT_WINONLY
        db 'WIN', 0
        dd OPT_NOHID
        db 'NOHID', 0
        dd OPT_NOMSC
        db 'NOMSC', 0
        dd OPT_NOKBC
        db 'NOKBC', 0
        dd OPT_POLL
        db 'POLL', 0
        dd OPT_NOXHCI
        db 'NOXHCI', 0
        dd OPT_NOEHCI
        db 'NOEHCI', 0
        dd OPT_NOOHCI
        db 'NOOHCI', 0
        dd OPT_NOUHCI
        db 'NOUHCI', 0
        dd OPT_NOROUTE
        db 'NOROUTE', 0
        dd OPT_NOI2C
        db 'NOI2C', 0
        dd OPT_NONVME
        db 'NONVME', 0
        dd OPT_NVME
        db 'NVME', 0
elseifdef PKG_AUDIO
        dd OPT_WINONLY
        db 'WIN', 0
        dd OPT_NOHDA
        db 'NOHDA', 0
        dd OPT_NOAC97
        db 'NOAC97', 0
        dd OPT_INVEAPD
        db 'EAPD', 0
        dd OPT_NOGENERIC
        db 'NOGEN', 0
        dd OPT_HDAIMM
        db 'IMM', 0
        dd OPT_NOSYNTH
        db 'NOSYNTH', 0
        dd OPT_POSBUF
        db 'POSBUF', 0
        dd OPT_HDAGPIO
        db 'GPIO', 0
else
        dd OPT_NOIDE
        db 'NOIDE', 0
        dd OPT_PIO
        db 'PIO', 0
        dd OPT_ISA
        db 'ISA', 0
        dd OPT_NOAHCI
        db 'NOAHCI', 0
        dd OPT_NONVME
        db 'NONVME', 0
        dd OPT_ALL
        db 'ALL', 0
        dd OPT_NVME
        db 'NVME', 0
endif
        dd OPT_NOVXD
        db 'NOVXD', 0
        dd OPT_COM1
        db 'COM1', 0
        dd OPT_VERBOSE
        db 'V', 0
        dd OPT_DEBUG
        db 'D', 0
        dd OPT_SCREEN
        db 'S', 0
        dd 0
ifdef ?MZ
	.code _ITEXT
endif

parse_cmdline endp

; ---------------------------------------------------------------------------
vcpi_detect proc
        ; INT 67h must be installed
        push es
        xor ax, ax
        mov es, ax
        mov ax, es:[67h*4+2]
        pop es
        test ax, ax
        jz .no
        mov ax, 0DE00h
        int 67h
        test ah, ah
        jnz .no
        clc
        ret
.no:    stc
        ret
vcpi_detect endp

; XMS move of ecx bytes from conventional ESI(seg:off) to EMB offset EDI
xms_to_emb proc
        mov [xmove.len], ecx
        mov [xmove.hSrc], 0
        mov [xmove.ofsSrc], esi
        mov ax, [emb_handle]
        mov [xmove.hDst], ax
        mov [xmove.ofsDst], edi
        mov si, offset xmove
        mov ah, 0Bh
        call [xmsentry]
        cmp ax, 1
        jne .e
        clc
        ret
.e:     stc
        ret
xms_to_emb endp

; clear the init buffer (BX = bytes)
clrbuf:
        push es
        push cs
        pop es
        mov di, offset initbuf
        mov cx, bx
        xor al, al
        rep stosb
        pop es
        ret

; buffer far pointer for XMS moves
bufptr: mov esi, cs
        shl esi, 16
        mov si, offset initbuf
        ret

ifdef PKG_USB
CORE_POOL       equ 3584 * 1024             ; camera frames and their isochronous buffers (core window: 4 MB)
else
CORE_POOL       equ 1536 * 1024
endif

;---------------------------------------------------------------------------
ifdef PKG_AUDIO
; load_fw: every firmware entry of the control block in state WFW_REQ is read from the
; driver directory into its own XMS block (locked, 4K aligned start)
fwpath          db 128 dup(0)
fwsub           db 'WINDRVFW\', 0
fwname          dw 0
fwent           dw 0
fwhandle        dw 0
fwemb           dw 0
fwphys          dd 0
fwoff           dd 0
fwsize          dd 0

load_fw proc
        pushad
        mov [fwent], cb+CB_FWTAB
.next:  cmp [fwent], cb+CB_FWTAB+WIN_MAXFW*24
        jae .x
        mov bx, [fwent]
        cmp byte ptr [bx+13], 1
        jne .skip
        ; path: directory of the driver (as in the VxD path) + file name
        mov si, offset cb.vxdpath
        mov di, offset fwpath
        mov dx, offset fwpath
.c:     lodsb
        mov [di], al
        inc di
        cmp al, '\'
        jne .c1
        mov dx, di
.c1:    test al, al
        jnz .c
        ; first the WINDRVFW subdirectory (where the installer puts the firmware)
        mov di, dx
        mov [fwname], dx
        mov si, offset fwsub
.c2:    lodsb
        mov [di], al
        inc di
        test al, al
        jnz .c2
        dec di
        call .name
        mov dx, offset fwpath
        mov ax, 3D00h
        int 21h
        jnc .opened
        ; then the driver directory itself
        mov di, [fwname]
        call .name
        mov dx, offset fwpath
        mov ax, 3D00h
        int 21h
        jc .miss
.opened:
        mov [fhandle], ax
        mov bx, ax
        mov ax, 4202h
        xor cx, cx
        xor dx, dx
        int 21h
        jc .close
        mov [fwsize], ax
        mov [fwsize+2], dx
        mov bx, [fhandle]
        mov ax, 4200h
        xor cx, cx
        xor dx, dx
        int 21h
        mov eax, [fwsize]
        cmp eax, 10h
        jb .close
        cmp eax, 1000000h
        jae .close
        ; XMS block: size + 4K for the alignment, in KB
        add eax, 2000h - 1
        shr eax, 10
        mov dx, ax
        mov ah, 09h
        call [xmsentry]
        cmp ax, 1
        jne .close
        mov [fwemb], dx
        mov ah, 0Ch
        call [xmsentry]
        cmp ax, 1
        jne .freeemb
        mov [fwphys], bx
        mov [fwphys+2], dx
        mov eax, [fwphys]
        add eax, 0FFFh
        and eax, 0FFFFF000h
        mov ecx, eax
        sub ecx, [fwphys]
        mov [fwoff], ecx
        mov [fwphys], eax
        ; the file in 16K pieces
        mov edi, [fwoff]
.rd:    mov bx, [fhandle]
        mov ah, 3Fh
        mov cx, 4000h
        mov dx, offset initbuf
        int 21h
        jc .unlock
        test ax, ax
        jz .eof
        movzx ecx, ax
        inc ecx
        and ecx, not 1
        push edi
        push ecx
        call bufptr        ; get far16 ptr initbuf into ESI
        mov ax, [emb_handle]
        push ax
        mov ax, [fwemb]
        mov [emb_handle], ax
        call xms_to_emb    ; copy ecx bytes from esi to edi
        pop ax
        mov [emb_handle], ax
        pop ecx
        pop edi
        jc .unlock
        add edi, ecx
        jmp .rd
.eof:   mov bx, [fhandle]
        mov ah, 3Eh
        int 21h
        mov bx, [fwent]
        mov eax, [fwphys]
        mov [bx+16], eax
        mov eax, [fwsize]
        mov [bx+20], eax
        mov ax, [fwemb]
        mov [bx+14], ax
        mov byte [bx+13], 2
        jmp .skip
.unlock:
        mov dx, [fwemb]
        mov ah, 0Dh
        call [xmsentry]
.freeemb:
        mov dx, [fwemb]
        mov ah, 0Ah
        call [xmsentry]
.close: mov bx, [fhandle]
        mov ah, 3Eh
        int 21h
.miss:  mov bx, [fwent]
        mov byte ptr [bx+13], 3
.skip:  add [fwent], 24
        jmp .next
.x:     popad
        ret

; the file name of the entry [fwent] to [di] (NUL included)
.name:  mov si, [fwent]
.n1:    lodsb
        mov [di], al
        inc di
        test al, al
        jnz .n1
        ret

load_fw endp

; free_fw: the XMS blocks of the firmware files (driver not staying resident)
free_fw proc
        pushad
        mov bx, offset cb+CB_FWTAB
.f:     cmp bx, offset cb+CB_FWTAB+WIN_MAXFW*24
        jae .fx
        cmp byte ptr [bx+13], 2
        jne .fn
        push bx
        mov dx, [bx+14]
        mov ah, 0Dh
        call [xmsentry]
        pop bx
        push bx
        mov dx, [bx+14]
        mov ah, 0Ah
        call [xmsentry]
        pop bx
        mov byte ptr [bx+13], 3
.fn:    add bx, 24
        jmp .f
.fx:    popad
        ret
free_fw endp
endif

load_core proc
        mov dx, offset pathbuf
        mov ax, 3D00h
        int 21h
        jc .nofile
        mov [fhandle], ax
        mov bx, ax
        mov ah, 3Fh
        mov cx, sizeof COREHDR
        mov dx, offset initbuf
        int 21h
        jc .nofile
        cmp ax, 64
        jne .bad
        mov bx,dx
        cmp [bx].COREHDR.magic, 'IC3W'
        jne .bad
        mov edi, 80004000h
        cmp [bx].COREHDR.base, edi
        jne .bad
        mov eax, [bx].COREHDR.bssstart
        sub eax, edi
        mov [filesize], eax
        mov eax, [bx].COREHDR.imgend
        sub eax, edi
        mov [imgtotal], eax
        ; core entry points and stack
        lea si, [bx].COREHDR.init
        mov di, offset corefn
        push ds
        pop es
        mov cx, 7   ;just 7 ( filedone not set; not needed for USB )
        rep movsd
        mov eax, [bx].COREHDR.stktop
        mov [core_stack], eax
        ; EMB: tables (16K) + image + pool + 4K alignment slack
        mov eax, [imgtotal]
        add eax, 4000h + 0FFFh
        and ax, 0F000h
        mov [coresize], eax
        add eax, CORE_POOL + 4096
        shr eax, 10
        mov [emb_kb], ax
        mov dx, ax
        mov ah, 09h
        call [xmsentry]
        cmp ax, 1
        jne .noemb
        mov [emb_handle], dx
        mov ah, 0Ch
        call [xmsentry]
        cmp ax, 1
        jne .noemb
        mov word ptr [emb_phys+0], bx
        mov word ptr [emb_phys+2], dx
        mov eax, [emb_phys]
        add eax, 0FFFh
        and ax, 0F000h
        mov [pd_phys], eax
        sub eax, [emb_phys]
        mov [emb_off], eax
        ; image: rewind and copy the file in 16K chunks to EMB, starting at offset 4000h
        mov bx, [fhandle]
        mov ax, 4200h
        xor cx, cx
        xor dx, dx
        int 21h
        mov edi, [emb_off]
        add edi, 4000h     ;offset 0-3fffh is used for page tables
.rd:    mov bx, [fhandle]
        mov ah, 3Fh
        mov cx, 4000h
        mov dx, offset initbuf
        int 21h
        jc .nofile
        test ax, ax
        jz .eof
        movzx ecx, ax
        inc ecx
        and ecx, not 1
        push edi
        push ecx
        call bufptr         ;far16 ptr initbuf into esi
        call xms_to_emb     ;copy ecx bytes from esi to edi
        pop ecx
        pop edi
        jc .noemb
        add edi, ecx
        jmp .rd
.eof:   mov bx, [fhandle]
        mov ah, 3Eh
        int 21h
        ; zero bss and stack
        mov bx, 4000h
        call clrbuf
        mov edi, [emb_off]
        add edi, 4000h
        add edi, [filesize]
        and edi, not 1
        mov edx, [emb_off]
        add edx, 4000h
        add edx, [imgtotal]
.z:     cmp edi, edx
        jae .zd
        mov ecx, edx
        sub ecx, edi
        cmp ecx, 4000h
        jbe .zl
        mov ecx, 4000h
.zl:    inc ecx
        and ecx, not 1
        push edi
        push edx
        push ecx
        call bufptr        ; get far16 ptr initbuf into ESI
        call xms_to_emb
        pop ecx
        pop edx
        pop edi
        add edi, ecx
        jmp .z
.zd:    mov eax, [pd_phys]
        mov [cb.core_phys], eax
        mov eax, [coresize]
        mov [cb.core_size], eax
        ; pool parameters (core window linear / physical)
        mov eax, [coresize]
        add eax, 80000000h
        mov [params.pool_lin], eax
        mov eax, [pd_phys]
        add eax, [coresize]
        mov [params.pool_phys], eax
        mov [params.pool_size], CORE_POOL
        mov eax, [cb.cb_lin]
        mov [params.cb_lin], eax
        clc
        ret
.nofile:
        mov dx, offset msg_nofile
        call print
        stc
        ret
.bad:   mov dx, offset msg_badfile
        call print
        stc
        ret
.noemb: mov dx, offset msg_noemb
        call print
        stc
        ret
load_core endp

; build descriptors, IDT, page tables and the VCPI switch structure
; set_desc: BX = selector, EAX = base, ECX = limit (20 bit), DL = access, DH = flags (G/D in bits 7/6)
set_desc proc
        mov word ptr [bx+0], cx
        mov word ptr [bx+2], ax
        shr eax, 16
        mov byte ptr [bx+4], al
        mov byte ptr [bx+5], dl
        shr ecx, 16
        and cl, 0Fh
        or cl, dh
        mov byte ptr [bx+6], cl
        mov byte ptr [bx+7], ah
        ret
set_desc endp

setup_pm proc
        mov bx, offset gdt + SEL_CODE32
        xor eax, eax
        mov ecx, 0FFFFFh
        mov dx, 0C09Ah      ;code32
        call set_desc
        add bx, 8
        xor eax, eax
        mov ecx, 0FFFFFh
        mov dx, 0C092h      ;data32
        call set_desc
        add bx, 8
        mov eax, [drv_lin]
        mov ecx, 0FFFFh
        mov dx, 009Ah       ;code16
        call set_desc
        add bx, 8
        mov eax, [drv_lin]
        mov ecx, 0FFFFFh    ;data16 with 4Gb limit
        mov dx, 8092h
        call set_desc
        add bx, 8
        mov eax, [drv_lin]  ;TSS
        add eax, offset tss
        mov ecx, 67h
        mov dx, 0089h
        call set_desc
        ; gdtr / idtr / far pointers
        mov eax, [drv_lin]
        add dword ptr [pm_gdtr+2], eax
        add dword ptr [pm_idtr+2], eax
        add [pm_target], eax
        add [vsw_eip], eax
        add [vsw_gdtr], eax
        add [vsw_idtr], eax
        add [vcpi_sw_lin], eax
        mov eax, [pd_phys]
        mov [vsw_cr3], eax
        ; exception gates
        mov cx, 32
        mov esi, offset exc0
        mov bx, offset pm_idt
.g:
        mov eax, esi
        add eax, [drv_lin]
        mov word ptr [bx+0], ax
        mov word ptr [bx+2], SEL_CODE32
        mov word ptr [bx+4], 8E00h
        shr eax, 16
        mov word ptr [bx+6], ax
        add bx, 8
        add esi, size_excstub
        loop .g

ifdef ?KD

;--- init int 41h in case no PL0 debugger is loaded.
        add bx, 21h*8  ;position to int 41h
        mov eax, offset int41
        add eax, [drv_lin]
        mov word ptr [bx+0], ax
        mov word ptr [bx+2], SEL_CODE32
        mov word ptr [bx+4], 8E00h
        shr eax, 16
        mov word ptr [bx+6], ax

D386_Identify       equ 43h	; returns debugger identification
D386_Prepare_PMode  equ 44h	; partially prepare for protected mode operation
D386_Real_Mode_Init equ 45h	; tell kd we're done
PMINIT_INIT_IDT     equ 0	; (ES:EDI) = pointer to PM IDT
D386_Id             equ 0F386h ; debugger identification code
	mov ah,D386_Identify
	int 68h
	cmp ax,D386_Id
	jnz @F
	mov bx, SEL_DATA32
	mov cx, KDSEL
	mov dx, 0	; no GDT sel
	mov si, offset gdt	; ds:si=gdt
	mov di, offset pm_idt	; es:di=idt
	mov ah, D386_Prepare_PMode
	push es
	int 68h
	mov dword ptr [DbgEntry+0], edi
	mov  word ptr [DbgEntry+4], es
	pop es
@@:
endif
        ; page table 0: identity (real mode) or the VCPI server's first table
        mov bx, 4096
        call clrbuf
        cmp [vcpi_ok], 0
        je .ident
        push es
        push cs
        pop es
        mov di, offset initbuf
        mov si, offset gdt+SEL_VCPI
        mov ax, 0DE01h
        int 67h
        pop es
        test ah, ah
        jnz .fail
        mov [vcpi_pmentry], ebx
        or word ptr [cb.flags], CBF_VCPI
        jmp .pt0
.ident: xor eax, eax
        mov di, offset initbuf
        mov cx, 1024
.i:     mov edx, eax
        or edx, 1+2+4
        mov [di], edx
        add eax, 1000h
        add di, 4
        loop .i
.pt0:
;--- ofs 1000: PT0
;--- ofs 2000: core (80000000)
;--- ofs 3000: MMIO
;--- ofs 0000: page dir

        call bufptr         ; get far16 ptr initbuf into ESI
        mov edi, [emb_off]
        add edi, 1000h
        mov ecx, 4096
        call xms_to_emb     ;copy ecx bytes esi->edi
        jc .fail

        ; core window page table: 80000000h -> EMB
        mov bx, 4096
        call clrbuf
        mov eax, [pd_phys]
        mov di, offset initbuf
        mov edx, [coresize]
        add edx, CORE_POOL
        shr edx, 12
        cmp edx, 1024
        jbe .wl
        mov edx, 1024
.wl:    mov cx, dx
.w:     mov ebx, eax
        or ebx, 1+2
        mov [di], ebx
        add eax, 1000h
        add di, 4
        loop .w
        call bufptr        ; get far16 ptr initbuf into ESI
        mov edi, [emb_off]
        add edi, 2000h
        mov ecx, 4096
        call xms_to_emb
        jc .fail

        ; MMIO page table: empty
        mov bx, 4096
        call clrbuf
        call bufptr        ; get far16 ptr initbuf into ESI
        mov edi, [emb_off]
        add edi, 3000h
        mov ecx, 4096
        call xms_to_emb
        jc .fail

        ; page directory
        mov eax, [pd_phys]
        add eax, 1000h+1+2+4
        mov dword ptr [initbuf], eax         ;00000000
        mov eax, [pd_phys]
        add eax, 2000h+1+2
        mov dword ptr [initbuf+512*4], eax   ;80000000
        mov eax, [pd_phys]
        add eax, 3000h+1+2
        mov dword ptr [initbuf+768*4], eax   ;C0000000
        call bufptr        ; get far16 ptr initbuf into ESI
        mov edi, [emb_off]
        mov ecx, 4096
        call xms_to_emb
        jc .fail
        clc
        ret
.fail:  mov dx, offset msg_noemb
        call print
        stc
        ret
setup_pm endp

; MBR of every BIOS hard disk (for detecting disks DOS already uses)
read_bios_mbrs proc
        mov ah, 08h
        mov dl, 80h
        push es
        int 13h
        pop es
        jc .none
        cmp dl, WIN_MAXBIOSDISKS
        jbe .n
        mov dl, WIN_MAXBIOSDISKS
.n:     mov [cb.nbios], dl
        movzx cx, dl
        jcxz .none
        mov dl, 80h
        mov bx, offset mbrbuf
.l:     push cx
        push bx
        push dx
        push cs
        pop es
        mov ax, 0201h
        mov cx, 0001h
        mov dh, 0
        int 13h
        pop dx
        jnc @F
        @dprintf CStr("error reading MBR of disk %X",10), dl
        mov di,bx
        mov cx,512/2
        mov ax,-1
        rep stosw
@@:
        pop bx
        pop cx
        call bios_geom
        add bx, 512
        inc dl
        loop .l
.none:  ret
read_bios_mbrs endp

geom_drv db 0

; DL = BIOS drive: INT 13h AH=08h geometry into cb.biosgeom (for the FastDisk of the VxD)
bios_geom proc
        pusha
        push es
        mov [cs:geom_drv], dl
        mov ah, 08h
        int 13h
        jc .x
        movzx bx, [cs:geom_drv]
        sub bl, 80h
        cmp bl, 8     ;# of entries in cb.biosgeom[]
        jae .x
        shl bx, 2     ;4 = sizeof struct wingeom
        mov al, cl
        and al, 3Fh
        mov [cb.biosgeom.spt+bx], al   ; sectors per track
        inc dh
        mov [cb.biosgeom.heads+bx], dh ; heads
        mov al, cl
        shr al, 6
        xchg al, ah
        mov al, ch
        inc ax
        mov [cb.biosgeom.cyls+bx], ax  ; cylinders
.x:     pop es
        popa
        ret
bios_geom endp

DDT struct	;DOS disk table
pNext    dd ?	;+0 far16 format
bPhysU   db ?	;+4 physical unit (80h=hd0, ... )
bLogU    db ?	;+5 logical unit (0=A:, ... )
;--- BPB
bps      dw ?	;+6 bytes/sector
spc      db ?	;+8 sectors/cluster
rsvdsec  dw ?	;+9 reserved sectors
nFats    db ?	;+11 number of FATs
nrootdir dw ?	;+12 number of root dir entries (0 for FAT32)
nSectors dw ?	;+14 number of sectors (FAT12)
md       db ?	;+16 media descriptor
secfat   dw ?	;+17 sectors/fat
sectrk   dw ?	;+19 sectors/track
heads    dw ?	;+21 heads
hidden   dd ?	;+23 hidden sectors
;...
DDT ends

; partitions DOS already mounted from BIOS disks (INT 2Fh AX=0803h drive data tables)
read_bds proc uses ds
        mov ax, 0803h
        int 2Fh
        ; DS:DI = first table
        xor bx, bx
.l:     cmp di, -1
        je .x
        mov al, [di].DDT.bPhysU
        cmp al, 80h
        jb .nx
        cmp bx, 16 * sizeof winmount   ;16=# of items in cb.mounted[]
        jae .x
        mov [cs:cb.mounted.biosdrv+bx], al
        mov al, [di].DDT.bLogU
        mov [cs:cb.mounted.letter+bx], al
        mov eax, [di].DDT.hidden
        mov [cs:cb.mounted.start+bx], eax
        add bx, sizeof winmount  ;=8
        inc [cs:cb.nmounted]
.nx:    lds di, [di].DDT.pNext
        jmp .l
.x:
        ret
read_bds endp

show_units proc
        mov dx, offset msg_units1
        call print
        movzx cx, [cb.nunits]
        mov bl, [cb.firstdrive]
        add bl, 'A'
.l:     mov dl, bl
        mov ah, 02h
        int 21h
        mov dx, offset msg_units2
        call print
        mov dl, ' '
        mov ah, 02h
        int 21h
        inc bl
        loop .l
        mov dx, offset msg_crlf
        call print
        ret
show_units endp

ifdef ?MZ
	.stack 256
	.dosseg
startlbl textequ <_start>
_start:
	push cs
	pop ds
	mov dx,offset startmsg
	mov ah,9
	int 21h
	mov ax,4c00h
	int 21h
	.data
startmsg db "DAIUSB.SYS must be launched by a DEVICE= line in CONFIG.SYS",13,10,'$'
_BSS segment para public 'BSS'
_BSS ends
	.data?
mbrbuf  db WIN_MAXBIOSDISKS * 512 dup (?)
initbuf db 4096 dup (?)
else
startlbl textequ <>
        align 16
mbrbuf  db WIN_MAXBIOSDISKS * 512 dup (0)
initbuf label byte
endif

	end startlbl
