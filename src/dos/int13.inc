
ifndef PKG_AUDIO

	.code _RDATA

old13s   dd 0
 if I13BIOSV86
wbm      winbiosmap <>
i13req   winapireq <>
i13stat  db WIN_MAXBIOSDISKS dup (0)   ;last status, returned by int13, ah=
 else
i13entry dd 0
 endif
 
	.code

 ife I13BIOSV86

int13s proc
        cmp dl, 80h
        jb .pass
        cmp dl, 80h+WIN_MAXBIOSDISKS
        jae .pass
        push bx
        movzx bx, dl
        and bl,7Fh
        cmp [cs:cb.wbm.disks+bx], 0
        pop bx
        jnz .ours
.pass:  jmp [cs:old13s]
.ours:
        jmp [cs:i13entry]
int13s endp

else

int13s proc
        cmp dl, 80h
        jb .pass
        cmp dl, 80h+WIN_MAXBIOSDISKS
        jae .pass
        push bx
        movzx bx, dl
        cmp [cs:wbm.disk+bx-80h], 0
        pop bx
        jne .ours
.pass:  jmp [cs:old13s]

; BP frame

I13FR struct
	org -14
lpBuffer dd ?
lba      dd ?,?
SecsLeft dw ?
rDi    dw ?,?
rSi    dw ?,?
rBp    dw ?,?
       dw ?,?
rBx    dw ?,?
union
rDx    dw ?,?
struct
rDl    db ?
rDh    db ?
ends
ends
union
rCx    dw ?,?
rCl_   db ?
ends
union
rAx    dw ?,?
struct
rAl    db ?
rAh    db ?
ends
ends
rIp    dw ?
rCs    dw ?
rFlags dw ?
I13FR ends

.ours:
        pushad
        mov bp,sp
        sti
        movzx si, dl
        and si, 7fh
        cmp ah, 02h
        je .chs
        cmp ah, 03h
        je .chs
        cmp ah, 42h
        je .ext
        cmp ah, 43h
        je .ext
        cmp ah, 08h
        je .geom
        cmp ah, 15h
        je .type_
        cmp ah, 41h
        je .edd
        cmp ah, 48h
        je .params
        cmp ah, 01h
        je .status
        mov di, offset okfns
        mov cx, okfns_n
.f:     cmp ah, [cs:di]
        je .ok
        inc di
        loop .f
        mov al, 01h                     ; invalid function
        jmp .err_

;--- AH=01: return last status
.status:
        mov al, [cs:i13stat+si]
        test al, al
        jnz .err_
.ok:    xor al, al
.err_:  ; AL = status
        mov [cs:i13stat+si], al
        mov [bp].I13FR.rAh, al          ; AH of the caller
        and [bp].I13FR.rFlags, not 1	; CF=0
        test al, al
        jz .ret
        or  [bp].I13FR.rFlags, 1
.ret:
        mov sp,bp
        popad
        iret

;--- AH=02/03
;--- in: AL sectors
;---     CH cylinder low
;---     CL bits 7-6 cylinder high, 5-0 sector
;---     DH head
.chs:
        movzx ax, al
        push ax                         ; [bp].SecsLeft
        mov di, si
        shl di, 2
        movzx eax, cl
        shl eax, 2
        mov al, ch                      ; EAX = cylinder (bits 9-8 from CL 7-6)
        and eax, 3FFh
        movzx ebx, [cs:cb.biosgeom+di].heads
        mul ebx                         ; * heads
        movzx ebx, [bp].I13FR.rDh
        add eax, ebx
        movzx ebx, [cs:cb.biosgeom+di].spt
        mul ebx                         ; * sectors per track
        movzx ebx, [bp].I13FR.rCl_ 
        and bl, 3Fh
        jz .badsec
        dec ebx
        add eax, ebx
        pushd 0                         ;[bp].lba high
        push eax                        ;[bp].lba low
        push es
        push [bp].I13FR.rBx             ;[bp].lpBuffer
        @dprintf CStr("int13s: AH=2/3, disk=%u start=%lu secs=%u buffer=%lX",10), si, [bp].I13FR.lba, [bp].I13FR.SecsLeft, [bp].I13FR.lpBuffer
        call i13xfer
        jc .err_
        mov [bp].I13FR.rAl, cl          ; AL=sectors read/write
        jmp .ok
.badsec:
        mov al, 04h
        jmp .err_

DAP struct
bSize       db ?    ;+0 size of structure
bRes        db ?    ;+1 reserved
wNumSec     dw ?    ;+2 sectors to transfer
dwBuffer    dd ?    ;+4 transfer buffer SSSS:OOOO (or -1)
union
dqStartSec  dq ?    ;+8
struct
dwStartLow  dd ?    ;+8 start sector low
dwStartHigh dd ?    ;+12 start sector high
ends
ends
;dqAddr     dq ?    ;+16 EDD 3.0: 64bit flat transfer buffer address if dwBuffer is FFFF:FFFF
DAP ends

;--- AH=42h/43h
;--- in: DS:SI -> packet

.ext:
        mov bx, [bp].I13FR.rSi
        cmp [bx].DAP.dwBuffer, -1            ; 64-bit flat buffer: not supported
        je .inval
        push [bx].DAP.wNumSec                ;[bp].SecsLeft
        push [bx].DAP.dwStartHigh            ;[bp].lba high
        push [bx].DAP.dwStartLow             ;[bp].lba low
        push [bx].DAP.dwBuffer               ;[bp].lpBuffer
        call i13xfer
        jc .err_
        mov [bx].DAP.wNumSec, cx
        jmp .ok
.inval: mov al, 01h
        jmp .err_

;--- AH=08h
;--- the BIOS geometry recorded at the start
;--- out: CL= 0-5: max sector#; 6-7: max cyl# [8-9]
;---      CH= max cyl# bits [0-7]
;---      DL= #drives
;---      DH= max head#
;---      BL= drive type (0-6 floppies); floppies only?

.geom:  mov di, si
        shl di, 2
        mov cx, [cs:cb.biosgeom+di].cyls  ; cylinders
        dec cx
        xchg cl, ch
        ror cl, 2
        and cl, 0C0h
        or cl, [cs:cb.biosgeom+di].spt
        mov [bp].I13FR.rCx, cx
        mov dh, [cs:cb.biosgeom+di].heads
        dec dh
        mov dl, [cs:cb.nbios]
        mov [bp].I13FR.rDx, dx
;        mov byte ptr [bp].I13FR.rBx, 0    ; BL?
        mov [bp].I13FR.rAl, 0
        jmp .ok

;--- AH=15h
;--- out: AH=disk type
;---      CX:DX=sectors

.type_: mov di, si
        shl di, 2
        mov ax, word ptr [cs:wbm.sectors+di+2]
        mov [bp].I13FR.rCx, ax            ; CX:DX sectors
        mov ax, word ptr [cs:wbm.sectors+di+0]
        mov [bp].I13FR.rDx, ax
        mov [cs:i13stat+si], 0
        mov [bp].I13FR.rAh, 03h           ; AH = 3: fixed disk
        and [bp].I13FR.rFlags, not 1
        jmp .ret

;--- AH=41h
;--- BX=55AAh
;--- out:
;--- AH=major version of extension
;--- CX=API bitmap support subset
;---  b0: 42h-44h
;---  b1: removable functions (45h/46h)
;---  b2: EDD (48h,4Eh)

.edd:   cmp bx, 55AAh
        jne .inval
        mov [bp].I13FR.rBx, 0AA55h
        mov [bp].I13FR.rCx, 1 or 4        ; 42,43,48
        mov [cs:i13stat+si], 0
        mov [bp].I13FR.rAh, 21h           ; AH: EDD 1.1
        and [bp].I13FR.rFlags, not 1
        jmp .ret

EDD struct ;v1.0
wSize	dw ?	;+0
wFlags	dw ?	;+2
dwCyl	dd ?	;+4
dwHeads	dd ?	;+8
dwSecs	dd ?	;+12
dwNSecsL dd ?	;+16
dwNSecsH dd ?	;+20
wSecSiz	dw ?	;+24
EDD ends

EDDF_DMATP      equ 000001b  ; DMA handled transparently
EDDF_GEOMVALID  equ 000010b
EDDF_REMOVABLE  equ 000100b
EDDF_VERIFY     equ 001000b
EDDF_CHANGELINE equ 010000b  ; if bit 2=1
EDDF_LOCKABLE   equ 100000b  ; if bit 2=1

;--- AH=48h
;--- in: DS:SI -> EDD

.params:
        mov bx, [bp].I13FR.rSi
        cmp [bx].EDD.wSize, sizeof EDD
        jb .inval
        mov [bx].EDD.wSize, sizeof EDD
        mov [bx].EDD.wFlags, EDDF_GEOMVALID or EDDF_REMOVABLE
        mov di, si
        shl di, 2
        movzx eax, [cs:cb.biosgeom+di].cyls
        mov [bx].EDD.dwCyl, eax
        movzx eax, [cs:cb.biosgeom+di].heads
        mov [bx].EDD.dwHeads, eax
        movzx eax, [cs:cb.biosgeom+di].spt
        mov [bx].EDD.dwSecs, eax
        mov eax, [cs:wbm.sectors+di]
        mov [bx].EDD.dwNSecsL, eax
        mov eax, [cs:wbm.sectorshi+di]
        mov [bx].EDD.dwNSecsH, eax
        mov [bx].EDD.wSecSiz, 512
        jmp .ok
int13s endp

	.code _RDATA

okfns    db 00h, 04h, 09h, 0Ch, 0Dh, 10h, 11h, 14h, 44h, 47h
okfns_n  equ $ - okfns

	.code

; transfer [bp].SecsLeft sectors at [bp].lba to/from [bp].lpBuffer;
; out: NC = ok, then CX = sectors
;       C = error, then AL = error code
; DS, BX and SI must be preserved
i13xfer proc
        push bx
        xor cx, cx
.lp:    cmp [bp].I13FR.SecsLeft, 0
        je .done
        ; normalize [bp].lpBuffer (the core reads at most 64K - 16 at a time)
        mov ax, word ptr [bp].I13FR.lpBuffer+0
        mov dx, word ptr [bp].I13FR.lpBuffer+2
        mov bx, ax
        shr ax, 4
        add dx, ax
        shl edx, 16
        and bx, 0Fh
        mov dx, bx
        movzx bx, [bp].I13FR.rDl
        movzx eax, [cs:wbm.disk+bx-80h]
        dec eax
        test [bp].I13FR.rAh, 1   ;02/03/42/43
        je .rd
        or eax, 80000000h
.rd:    mov [cs:i13req.fn], WINF_RAWIO
        mov [cs:i13req.status], 0FFFFh
        mov [cs:i13req.arg0], eax
        mov eax, [bp].I13FR.lba+0
        mov [cs:i13req.arg1], eax
        mov eax, [bp].I13FR.lba+4
        mov [cs:i13req.arg2], eax
        movzx eax, [bp].I13FR.SecsLeft
        cmp eax, 127
        jbe .n
        mov eax, 127
.n:     shl eax, 9
        mov [cs:i13req.buflen], eax 
        mov [cs:i13req.retlen], 0
        mov [cs:i13req.buf], edx        ; buf seg:off

; the request i13req to the core: the DOS core, or the VxD while Windows runs

  if WINENH
        test byte ptr [cs:cb.flags], CBF_VXD
        jz .core
        push es
        mov bx, offset i13req
        push cs
        pop es
        mov ax, 1
        call [cs:cb.vxd_entry]
        pop es
        jmp .calldone
  endif        
.core:  mov bx, cs
        movzx ebx, bx
        shl ebx, 4
        add ebx, offset i13req
        mov ax, FN_API
        call callcore
.calldone:
        cmp [cs:i13req.status], 0
        jne .ioerr
        mov eax, [cs:i13req.retlen]     ; bytes done
        shr eax, 9
        jz .ioerr
        add cx, ax
        sub [bp].I13FR.SecsLeft, ax
        add [bp].I13FR.lba+0, eax
        adc [bp].I13FR.lba+4, 0
        shl ax, 5                       ; paragraphs
        add word ptr [bp].I13FR.lpBuffer+2, ax
        jmp .lp
.ioerr:
        mov al,080h                     ; disk not ready
        cmp byte ptr cs:[i13req.status], WINE_NODEV
        jz .x
        mov al, 04h                     ; sector not found / read error
        test [bp].I13FR.rAh, 1          ; read or write?
        je .x
        mov al, 0CCh                    ; write fault
.x:
        stc
.done:
        pop bx
        ret
i13xfer endp

 endif
 
	.code _ITEXT

 if I13BIOSV86
;--- get BIOS map;
;--- this code runs after the core init call
;--- the BIOS disks on controllers the core took over: their INT 13h is served here

get_biosmap proc
        mov [i13req.fn], WINF_BIOSMAP
        mov [i13req.status], 0FFFFh
        mov [i13req.buflen], sizeof winbiosmap
        mov ax, cs
        shl eax, 16
        mov ax, offset wbm
        mov [i13req.buf], eax   ; SSSS:OOOO format
        mov bx, cs
        movzx ebx, bx
        shl ebx, 4
        add ebx, offset i13req
        mov [cb.wbm_lin],ebx
        mov ax, FN_API
        call callcore
        cmp [i13req.status], 0
        jne .noi13
        mov al,0
        xor bx, bx
.ci:    cmp [wbm.disk+bx], 0
        jz @F
        bts ax,bx
@@:
        inc bx
        cmp bx, 8
        jb .ci
        ret
.noi13:
        mov al,0
        ret
get_biosmap endp

 endif
endif
