; win4g.asm - WIN4G.VXD entry: a small static VxD for Windows 95/98/ME (and 3.1) that
; moves every PCI resource above 4G below 4G in Sys_Critical_Init, before the Plug and Play
; PCI enumerator and the device drivers see the machine. Loaded by SYSTEM.INI
; [386Enh] device=WIN4G.VXD (the WINDRV INF files and installers add the line).

        .386
        option dotname

_LTEXT segment para public flat 'CODE'
_LTEXT ends
_LDATA segment para public flat 'CODE'
_LDATA ends

        .model flat

        .xlist
        .xcref
        include vxdsvc.inc
        .list
        .cref

VMMCALL macro x
        int 20h
        dd x
endm

externdef _w4g_init:near

_LDATA segment
        public WIN4G_DDB
WIN4G_DDB label dword
        dd 0                    ; next
        dw 030Ah                ; SDK version (Windows 3.1 layout, loads on 95/98/ME too)
        dw 0                    ; Undefined_Device_ID: no services
        db 1, 2                 ; version 1.2
        dw 0                    ; flags
        db 'WIN4G   '           ; name
        dd 80000000h            ; Undefined_Init_Order
        dd offset Control
        dd 0, 0                 ; V86 / PM API
        dd 0, 0
        dd 0                    ; reference data
        dd 0, 0                 ; services
_LDATA ends

CONST  segment dword public flat 'DATA'
CONST  ends
CONST2 segment dword public flat 'DATA'
CONST2 ends
_DATA  segment dword public flat 'DATA'
_DATA  ends
_BSS   segment para  public flat 'BSS'
        public _bss_begin
_bss_begin label byte
_BSS   ends

;DGROUP group CONST,CONST2,_DATA,_BSS

_LTEXT segment

Control:
        cmp eax, 0              ; Sys_Critical_Init
        jne .ok
        pushad
        cld
        call _w4g_init
        popad
.ok:    clc
        ret

; u32 w4g_map(u32 phys, u32 len): linear address, 0xFFFFFFFF on failure
        public _w4g_map
_w4g_map:
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        push 0
        push dword ptr [ebp+12]
        push dword ptr [ebp+8]
        VMMCALL SVC__MapPhysToLinear
        add esp, 12
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret

; const char *w4g_profile(const char *section, const char *key, const char *def)
        public _w4g_profile
_w4g_profile:
        push esi
        push edi
        mov esi, [esp+12]
        mov edi, [esp+16]
        mov edx, [esp+20]
        VMMCALL SVC_Get_Profile_String
        mov eax, edx
        pop edi
        pop esi
        ret

_LTEXT ends

        end
