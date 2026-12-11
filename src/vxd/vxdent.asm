; vxdent.asm - WINCORE.386 VxD entry: DDB, control dispatch, callback thunks
; and VMM/VxD service wrappers callable from C (cdecl).

        .386

_LTEXT segment para public "CODE" flat
_LTEXT ends
_LDATA segment para public "DATA" flat
_LDATA ends

        .model flat

        .xlist
        .xcref
        include vxdsvc.inc
        .list
        .cref

ifndef PKG_USB
ifndef PKG_AUDIO
define PKG_DISK
endif
endif

VMMCALL macro x
        int 20h
        dd x
endm

;_TEXT segment para public "CODE" flat
;_TEXT ends

externdef _vxd_control:near
externdef _vxd_v86api:near
externdef _vxd_pmapi:near
externdef _vxd_timer:near
externdef _vxd_event:near
externdef _vxd_hwint:near
externdef _vxd_vmevent:near
ifdef PKG_DISK
externdef _vxd_int4b:near
externdef _vxd_vdsret:near
externdef _vxd_bdcmd:near
endif
ifndef PKG_AUDIO
externdef _vxd_int13:near
endif
ifndef PKG_AUDIO
externdef _svc_get_version:near
externdef _svc_blk_lookup:near
externdef _svc_blk_io:near
externdef _svc_blk_status:near
externdef _svc_cd_media:near
externdef _svc_cd_command:near
 ifdef PKG_USB
  ifdef WIN9X
externdef _svc_wb_attach:near
externdef _svc_wb_list:near
externdef _svc_wb_desc:near
externdef _svc_wb_queue:near
externdef _svc_wb_cancel:near
externdef _svc_wb_frame:near
externdef _svc_wb_log:near
  endif
 endif
endif

ifdef WIN9X
DDK_Version equ 400h
else
DDK_Version equ 30Ah
endif

ifdef PKG_USB
DeviceID    equ 03D34h
DeviceName  equ <'DAIUSB  '>
elseifdef PKG_AUDIO
DeviceID    equ 03D35h
DeviceName  equ <'DAIAUDIO'>
else
DeviceID    equ 03D33h
DeviceName  equ <'DAIDISK '>
endif

ifdef WIN9X
 ifndef PKG_AUDIO
DevInitOrder  equ 015000000h     ; init order: after VTD, before VXDLDR, CONFIGMG and IOS (static load)
 else
DevInitOrder  equ 0A0000000h     ; init order: after VPICD/VTD/VKD
 endif
else
DevInitOrder  equ 0A0000000h     ; init order: after VPICD/VTD/VKD
endif

VxD_Desc_Block STRUC
DDB_Next				dd  ?
DDB_SDK_Version 		dw  ?	; VMM RESERVED FIELD
DDB_Req_Device_Number	dw  ?
DDB_Dev_Major_Version	db  ?
DDB_Dev_Minor_Version	db  ?
DDB_Flags				dw  ?	; Flags for init calls complete
DDB_Name				db  8 dup (?)
DDB_Init_Order			dd  ?	; Initialization Order
DDB_Control_Proc		dd  ?	; Offset of control procedure
DDB_V86_API_Proc		dd  ?	; Offset of API procedure (or 0)
DDB_PM_API_Proc 		dd  ?	; Offset of API procedure (or 0)
DDB_V86_API_CSIP		dd  ?	; CS:IP of API entry point
DDB_PM_API_CSIP 		dd  ?	; CS:IP of API entry point
DDB_Reference_Data		dd  ?	; Reference data from real mode
DDB_Service_Table_Ptr	dd  ?	; Pointer to service table
DDB_Service_Table_Size	dd  ?	; Number of services
ifdef WIN9X
	dd 6 dup (?)
endif
VxD_Desc_Block ENDS

; ---------------------------------------------------------------------------
_LDATA segment

        public DAICORE_DDB
        public _vxd_refdata

DAICORE_DDB label VxD_Desc_Block
        dd 0                    ; next
        dw DDK_Version
        dw DeviceID
        db 1, 2                 ; version 1.2
        dw 0                    ; flags
        db DeviceName
        dd DevInitOrder
        dd offset Control
        dd offset V86Api
        dd offset PMApi
        dd 0                    ; V86 CSIP
        dd 0                    ; PM CSIP
        dd 0                    ; reference data
ifndef PKG_AUDIO
        dd offset svc_table     ; services for WINUSB.PDR / WINDISK.PDR (Windows 95/98/ME)
        dd svc_count
else
        dd 0,0
endif
ifdef WIN9X
        dd 0                    ; Win32 services
        dd 50726576h            ; 'Prev' as the MASM constant
        dd 80                   ; DDB size (Windows 95 layout)
        dd 52737631h, 52737632h, 52737633h   ; 'Rsv1' 'Rsv2' 'Rsv3'
; right after the DDB: the sound bridge block of this driver, for the other WINDRV VxD
; (Get_DDB), see struct winbridge
endif
        public _vxd_link
_vxd_link label near
        dd 47524257h            ; 'WBRG'
        dd 0                    ; struct winbridge *

ifndef PKG_AUDIO
svc_table label dword
        dd _svc_get_version     ; 0: u32 (void) -> version
        dd _svc_blk_lookup      ; 1: int (u32 devnode, struct pdrinfo *out)
        dd _svc_blk_io          ; 2: int (u32 h, u32 lba_lo, u32 lba_hi, u32 count, void *buf, u32 write)
        dd _svc_blk_status      ; 3: u32 (u32 h) -> PDS_*
        dd _svc_cd_media        ; 4: int (u32 h) -> bit 0 medium, bits 8-15 medium changes
        dd _svc_cd_command      ; 5: int (u32 h, const u8 *cdb, void *buf, u32 len, u8 *sense)
 ifdef PKG_USB
  ifdef WIN9X
        dd _svc_wb_attach       ; 6..11: the USB WDM bridge for WINUSBD.SYS (inc/wdmbr.h)
        dd _svc_wb_list
        dd _svc_wb_desc
        dd _svc_wb_queue
        dd _svc_wb_cancel
        dd _svc_wb_frame
        dd _svc_wb_log          ; 12: void (const char *) -> the driver log
  endif
 endif
svc_count equ ($ - svc_table) / 4
endif

_vxd_refdata    dd 0

_LDATA ends

; uninitialized data: VMM does not clear these pages when Windows is started again,
; Sys_Critical_Init zeroes everything between the two labels. The C data segments are
; declared here first so that DGROUP keeps the order CONST, CONST2, _DATA, _BSS, ZZBSS.
CONST  segment dword public "DATA" flat
CONST  ends
CONST2 segment dword public "DATA" flat
CONST2  ends
_DATA  segment dword public "DATA" flat
_DATA  ends
_BSS   segment para public "BSS"  flat
	public _bss_begin
_bss_begin label byte
_BSS   ends

	option dotname

; ---------------------------------------------------------------------------
_LTEXT segment

Control proc
        pushad
        cld                     ; C code assumes DF = 0
        push edi
        push esi
        push edx
        push ebx
        push eax
        call _vxd_control
        add esp, 20
        cmp dword ptr [esp+28], 22h ; PNP_New_DevNode: EAX = CONFIGRET, carry when not CR_SUCCESS
        jne .plain
        mov [esp+28], eax
        test eax, eax
        popad
        jnz .fail
        clc
        ret
.fail:  stc
        ret
.plain: bt eax, 0               ; return 1 -> carry set (fail)
        popad
        ret
Control endp

V86Api:
        pushad
        cld                     ; C code assumes DF = 0
        push ebp
        push ebx
        call _vxd_v86api
        add esp, 8
        popad
        ret

; Allocate_V86_Call_Back target: the callback must return to the caller itself
_thk_v86api proc
        pushad
        cld                     ; C code assumes DF = 0
        push ebp
        push ebx
        call _vxd_v86api
        add esp, 8
        popad
        VMMCALL SVC_Simulate_Far_Ret
        ret
_thk_v86api endp

PMApi:
        pushad
        cld                     ; C code assumes DF = 0
        push ebp
        push ebx
        call _vxd_pmapi
        add esp, 8
        popad
        ret

_thk_timer proc
        pushad
        cld                     ; C code assumes DF = 0
        push ebp
        push ebx
        call _vxd_timer
        add esp, 8
        popad
        ret
_thk_timer endp

externdef _vxd_pnpbatch:near

_thk_pnpbatch proc
        pushad
        cld
        push ebp
        push ebx
        call _vxd_pnpbatch
        add esp, 8
        popad
        ret
_thk_pnpbatch endp

_thk_event proc
        pushad
        cld                     ; C code assumes DF = 0
        push ebp
        push ebx
        call _vxd_event
        add esp, 8
        popad
        ret
_thk_event endp

_thk_vmevent proc
        pushad
        cld                     ; C code assumes DF = 0
        push ebp
        push ebx
        call _vxd_vmevent
        add esp, 8
        popad
        ret
_thk_vmevent endp

; VPICD hardware interrupt: EAX = IRQ handle, EBX = VM. CF set = not ours.
_thk_hwint proc
        pushad
        cld                     ; C code assumes DF = 0
        push eax
        call _vxd_hwint
        add esp, 4
        bt eax, 0
        popad
        ret
_thk_hwint endp

ifdef PKG_USB
; V86 interrupt chain hook (INT 15h): EBX = VM, EBP -> client registers.
; C returns 0 when it served the call, 1: the next handler runs (CF set).
externdef _vxd_int15:near
_thk_int15 proc
        pushad
        cld
        push ebp
        push ebx
        call _vxd_int15
        add esp, 8
        bt eax, 0
        popad
        ret
_thk_int15 endp
endif

ifdef PKG_AUDIO
; V86 interrupt chain hook (INT 21h): a program of the Sound Blaster's machine ends
externdef _vxd_int21sb:near
_thk_int21sb proc
        pushad
        cld
        push ebp
        push ebx
        call _vxd_int21sb
        add esp, 8
        bt eax, 0
        popad
        ret
_thk_int21sb endp
endif

ifndef PKG_AUDIO
; V86 interrupt chain hook (INT 13h): same convention, C returns 0 when it served the call
_thk_int13 proc
        pushad
        cld
        push ebp
        push ebx
        call _vxd_int13
        add esp, 8
        bt eax, 0
        popad
        ret
_thk_int13 endp
endif

ifdef PKG_DISK
; V86 interrupt chain hook (INT 4Bh): EBX = VM, EBP -> client registers.
; C returns 1: not consumed, the next handler runs (CF set).
_thk_int4b proc
        pushad
        cld
        push ebp
        push ebx
        call _vxd_int4b
        add esp, 8
        bt eax, 0
        popad
        ret
_thk_int4b endp

; V86 callback: return point of a VDS call that needed fixing
_thk_vdsret proc
        pushad
        cld
        push ebp
        push ebx
        call _vxd_vdsret
        add esp, 8
        popad
        ret
_thk_vdsret endp

; BlockDev command entry: EDI -> BDD, ESI -> command block (interrupts disabled)
_thk_bdcmd proc
        pushad
        cld
        push esi
        push edi
        call _vxd_bdcmd
        add esp, 8
        popad
        ret
_thk_bdcmd endp

; BlockDev synchronous commands: only BD_SC_Get_Version
_thk_bdsync proc
        test ax, ax
        jnz .bad
        mov ax, 0100h
        clc
        ret
.bad:   mov ax, 1
        stc
        ret
_thk_bdsync endp

; u32 blockdev_register(void *bdd) -> 0 ok
_blockdev_register proc
        pushad
        mov edi, [esp+36]
        VMMCALL SVC_BlockDev_Register_Device
        popad
        sbb eax, eax
        ret
_blockdev_register endp

; void blockdev_complete(void *bdd, void *cmd)
_blockdev_complete proc
        pushad
        mov edi, [esp+36]
        mov esi, [esp+40]
        VMMCALL SVC_BlockDev_Command_Complete
        popad
        ret
_blockdev_complete endp
endif

ifndef PKG_AUDIO
; _CONFIGMG_Register_Device_Driver(devnode, handler, refdata, flags): the I/O Supervisor's
; registration for the disks of BIOS drives goes through pnp_regdrv_hook (pnpblk.c).
; HOOK_PROC layout: jmp short over "jmp [previous]".
externdef _pnp_regdrv_hook:near

_thk_cmregdrv proc
        jmp short .go
        jmp ds:[cmregdrv_prev]
.go:    lea eax, [esp+4]
        push eax
        call _pnp_regdrv_hook   ; may change the arguments in place
        add esp, 4
        jmp ds:[cmregdrv_prev]
_thk_cmregdrv endp

; u32 vmm_hook_cm_regdrv(void) -> 0 ok
_vmm_hook_cm_regdrv proc
        push esi
        mov eax, 0033000Eh      ; _CONFIGMG_Register_Device_Driver
        mov esi, _thk_cmregdrv
        VMMCALL SVC_Hook_Device_Service
        jc .fail
        mov ds:[cmregdrv_prev], esi
        xor eax, eax
        pop esi
        ret
.fail:  mov eax, 1
        pop esi
        ret
_vmm_hook_cm_regdrv endp

_LDATA segment 
cmregdrv_prev   dd 0
_LDATA ends
endif

; u32 vmm_hook_v86_int(u32 n, void *f) -> 0 ok
_vmm_hook_v86_int proc
        push esi
        mov eax, [esp+8]
        mov esi, [esp+12]
        VMMCALL SVC_Hook_V86_Int_Chain
        sbb eax, eax
        pop esi
        ret
_vmm_hook_v86_int endp

; u32 vmm_profile_bool(const char *key, u32 def): [386Enh] key=on/off
_vmm_profile_bool proc
        push esi
        push edi
        mov edi, [esp+12]
        mov eax, [esp+16]
        xor esi, esi
        VMMCALL SVC_Get_Profile_Boolean
        pop edi
        pop esi
        ret
_vmm_profile_bool endp

; u64 cpu_rdtsc64(void)
_cpu_rdtsc64 proc
        .586
        rdtsc
        .386
        ret
_cpu_rdtsc64 endp

; ---------------------------------------------------------------------------
; service wrappers (cdecl, preserve ebx esi edi ebp)

_vmm_sys_vm proc
        push ebx
        VMMCALL SVC_Get_Sys_VM_Handle
        mov eax, ebx
        pop ebx
        ret
_vmm_sys_vm endp

_vmm_cur_vm proc
        push ebx
        VMMCALL SVC_Get_Cur_VM_Handle
        mov eax, ebx
        pop ebx
        ret
_vmm_cur_vm endp

; u32 vmm_version(void): 0300h Windows 3.0, 030Ah Windows 3.1
_vmm_version proc
        push ecx
        push esi
        VMMCALL SVC_Get_VMM_Version
        movzx eax, ax
        pop esi
        pop ecx
        ret
_vmm_version endp

; u32 vmm_get_ddb(u32 id): DDB of a VxD by device id, 0 none (VMM 4.0)
_vmm_get_ddb proc
        push ebx
        push ecx
        push edi
        mov eax, [esp+16]
        xor edi, edi
        xor ecx, ecx
        VMMCALL SVC_Get_DDB
        mov eax, ecx
        jnc .ok
        xor eax, eax
.ok:    pop edi
        pop ecx
        pop ebx
        ret
_vmm_get_ddb endp

; u32 vmm_init_state(void): VMM_GetSystemInitState of Windows 95/98/ME (VMM 4.0)
_vmm_init_state proc
        push ecx
        push edx
        VMMCALL 00010111h       ; VMM_GetSystemInitState
        pop edx
        pop ecx
        ret
_vmm_init_state endp

_vmm_system_time proc
        VMMCALL SVC_Get_System_Time
        ret
_vmm_system_time endp

; u32 vmm_page_alloc(u32 npages, u32 alignmask, u32 maxphyspg, u32 flags, u32 *phys, u32 *lin)
_vmm_page_alloc proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        push dword ptr [ebp+20]     ; flags
        push dword ptr [ebp+24]     ; PhysAddr ptr
        push dword ptr [ebp+16]     ; maxPhys
        push 0                      ; minPhys
        push dword ptr [ebp+12]     ; AlignMask
        push 0                      ; VM
        push 1                      ; PG_SYS
        push dword ptr [ebp+8]      ; nPages
        VMMCALL SVC__PageAllocate
        add esp, 32
        mov ecx, [ebp+28]
        mov [ecx], edx
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_vmm_page_alloc endp

; void vmm_page_free(u32 handle): _PageFree
_vmm_page_free proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        push 0
        push dword ptr [ebp+8]
        VMMCALL SVC__PageFree
        add esp, 8
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_vmm_page_free endp

; u32 vmm_map_phys(u32 phys, u32 len)
_vmm_map_phys proc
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
_vmm_map_phys endp

; const char *vmm_exec_path(u32 *dirlen): full path of the VMM (WIN386.EXE / VMM32.VXD),
; dirlen = characters before its file name
_vmm_exec_path proc
        push ebx
        VMMCALL SVC_Get_Exec_Path
        mov eax, [esp+8]
        mov [eax], ecx
        mov eax, edx
        pop ebx
        ret
_vmm_exec_path endp

; u32 ifs_r0io(u32 func, u32 ebx, u32 ecx, u32 edx, void *esi, u32 *err): IFSMgr_Ring0_FileIO
; (Windows 95/98/ME); err = 1 when the call failed (carry)
_ifs_r0io proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        mov eax, [ebp+8]
        mov ebx, [ebp+12]
        mov ecx, [ebp+16]
        mov edx, [ebp+20]
        mov esi, [ebp+24]
        int 20h
        dd 00400032h            ; IFSMgr_Ring0_FileIO
        mov ecx, [ebp+28]
        mov dword ptr [ecx], 0
        jnc .ok
        mov dword ptr [ecx], 1
.ok:    pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_ifs_r0io endp

; u32 vmm_copy_page_table(u32 linpg, u32 npages, u32 *buf, u32 flags): _CopyPageTable
_vmm_copy_page_table proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        push dword ptr [ebp+20]
        push dword ptr [ebp+16]
        push dword ptr [ebp+12]
        push dword ptr [ebp+8]
        VMMCALL SVC__CopyPageTable
        add esp, 16
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_vmm_copy_page_table endp

; const char *vmm_profile_string(const char *section, const char *key, const char *def):
; SYSTEM.INI [section] key=; a NULL section means [386Enh]. Returns the value or def.
_vmm_profile_string proc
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
_vmm_profile_string endp

; u32 vmm_heap_alloc(u32 size)
_vmm_heap_alloc proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        push 1            ; HeapZeroInit
        push dword ptr [ebp+8]
        VMMCALL SVC__HeapAllocate
        add esp, 8
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_vmm_heap_alloc endp

; u32 vmm_alloc_v86_cb(void *func, u32 ref)  -> seg:off or 0
_vmm_alloc_v86_cb proc
        push ebx
        push esi
        push edi
        mov esi, [esp+16]
        mov edx, [esp+20]
        VMMCALL SVC_Allocate_V86_Call_Back
        jnc .ok
        xor eax, eax
.ok:    pop edi
        pop esi
        pop ebx
        ret
_vmm_alloc_v86_cb endp

; u32 vmm_set_timeout(u32 ms, void *func, u32 ref) -> handle
_vmm_set_timeout proc
        push ebx
        push esi
        push edi
        mov eax, [esp+16]
        mov esi, [esp+20]
        mov edx, [esp+24]
        VMMCALL SVC_Set_Global_Time_Out
        mov eax, esi
        pop edi
        pop esi
        pop ebx
        ret
_vmm_set_timeout endp

; void vmm_cancel_timeout(u32 h)
_vmm_cancel_timeout proc
        push esi
        mov esi, [esp+8]
        VMMCALL SVC_Cancel_Time_Out
        pop esi
        ret
_vmm_cancel_timeout endp

; u32 vmm_global_event(void *func, u32 ref)
_vmm_global_event proc
        push ebx
        push esi
        push edi
        mov esi, [esp+16]
        mov edx, [esp+20]
        VMMCALL SVC_Schedule_Global_Event
        mov eax, esi
        pop edi
        pop esi
        pop ebx
        ret
_vmm_global_event endp

; u32 vmm_priority_event(u32 boost, u32 vm, u32 flags, u32 ref, void *func, u32 timeout)
_vmm_priority_event proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        mov eax, [ebp+8]
        mov ebx, [ebp+12]
        mov ecx, [ebp+16]
        mov edx, [ebp+20]
        mov esi, [ebp+24]
        mov edi, [ebp+28]
        VMMCALL SVC_Call_Priority_VM_Event
        mov eax, esi
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_vmm_priority_event endp

; void vmm_heap_free(void *p)
_vmm_heap_free proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        push 0
        push dword ptr [ebp+8]
        VMMCALL SVC__HeapFree
        add esp, 8
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_vmm_heap_free endp

; Configuration Manager (Windows 95/98/ME) services: C functions, arguments copied through
CMWRAP macro x1, x2, x3
x1 proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
i = x3
repeat x3
        push dword ptr [ebp + 4 + 4*i]
i = i-1
endm
        int 20h
        dd (033h shl 16) or x2
        add esp, 4*x3
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
x1 endp
endm

CMWRAP _cm_get_version, 0, 0
CMWRAP _cm_locate_devnode, 2, 3
CMWRAP _cm_get_parent, 3, 3
CMWRAP _cm_get_child, 4, 3
CMWRAP _cm_get_sibling, 5, 3
CMWRAP _cm_get_device_id, 7, 4
CMWRAP _cm_create_devnode, 11, 4
CMWRAP _cm_remove_subtree, 13, 2
CMWRAP _cm_register_device_driver, 14, 4
CMWRAP _cm_register_enumerator, 15, 3
CMWRAP _cm_call_at_appy_time, 78, 3
CMWRAP _cm_get_devnode_status, 54, 4
CMWRAP _cm_get_alloc_log_conf, 59, 3
CMWRAP _cm_read_registry_value, 62, 7
CMWRAP _cm_write_registry_value, 63, 7
CMWRAP _cm_set_private_problem, 80, 3

; VMM registry services (C convention, VMM 4.0): arguments copied through
REGWRAP macro x1,x2,x3
x1 proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
i = x3
repeat x3
        push dword ptr [ebp + 4 + 4*i]
i = i - 1
endm
        int 20h
        dd 00010000h or x2
        add esp, 4*x3
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
x1 endp
endm

REGWRAP _vmm_reg_open, 148h, 3
REGWRAP _vmm_reg_close, 149h, 1
REGWRAP _vmm_reg_enum, 14Ch, 4
REGWRAP _vmm_reg_query, 151h, 6

; void mmdevldr_register(u32 dn, void *handler, u32 ref): MMDEVLDR_Register_Device_Driver
; (EAX devnode, EBX configuration handler, ECX reference data)
_mmdevldr_register proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        mov eax, [ebp+8]
        mov ebx, [ebp+12]
        mov ecx, [ebp+16]
        int 20h
        dd 044A0000h
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_mmdevldr_register endp

; CM_Call_At_Appy_Time callback: C function with the reference data on the stack
externdef _vxd_appy:near
_thk_appy proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        cld
        push dword ptr [ebp+8]
        call _vxd_appy
        add esp, 4
        xor eax, eax            ; CR_SUCCESS
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_thk_appy endp

ifdef WIN9X
 ifdef PKG_USB
DSHAL equ <>
 elseifdef PKG_AUDIO
DSHAL equ <>
 endif
endif

ifdef DSHAL
; ---- the DirectSound HAL (dsvxd.c) ----

; u32 vxdldr_load(const char *name): VXDLDR_LoadDevice with initialization, the DDB or 0
_vxdldr_load proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        mov eax, 1                      ; VXDLDR_INIT_DEVICE
        mov edx, [ebp+8]
        int 20h
        dd 00270001h                    ; VXDLDR_LoadDevice
        jnc .ok
        xor eax, eax
.ok:    pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_vxdldr_load endp

; u32 dsound_register(void *drv, u32 flags), dsound_deregister: DSOUND.VXD services (C convention)
DSWRAP macro x1, x2
x1 proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        push dword ptr [ebp+12]
        push dword ptr [ebp+8]
        int 20h
        dd 357E0000h or x2
        add esp, 8
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
x1 endp
endm

DSWRAP _dsound_register, 1
DSWRAP _dsound_deregister, 2

; CM_Call_At_Appy_Time callback of the registration
externdef _vxd_dsappy:near
_thk_dsappy proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        cld
        push dword ptr [ebp+8]
        call _vxd_dsappy
        add esp, 4
        xor eax, eax
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_thk_dsappy endp

endif

; CONFIGMG calls the enumerator handler as a C function
externdef _vxd_cmenum:near
_thk_cmenum proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        cld
        push dword ptr [ebp+24]
        push dword ptr [ebp+20]
        push dword ptr [ebp+16]
        push dword ptr [ebp+12]
        push dword ptr [ebp+8]
        call _vxd_cmenum
        add esp, 20
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_thk_cmenum endp

; CONFIGMG calls the configuration handler as a C function
externdef _vxd_cmconfig:near
_thk_cmconfig proc
        push ebp
        mov ebp, esp
        push ebx
        push esi
        push edi
        cld
        push dword ptr [ebp+24]
        push dword ptr [ebp+20]
        push dword ptr [ebp+16]
        push dword ptr [ebp+12]
        push dword ptr [ebp+8]
        call _vxd_cmconfig
        add esp, 20
        pop edi
        pop esi
        pop ebx
        pop ebp
        ret
_thk_cmconfig endp

; nested execution helpers: all take the client register pointer (crs) last
NESTWRAP macro x1,x2
x1 proc
        push ebp
        push ebx
        mov ebp, [esp+12]
        VMMCALL SVC_Get_Cur_VM_Handle
        VMMCALL x2
        pop ebx
        pop ebp
        ret
x1 endp
endm

NESTWRAP _vmm_begin_nest, SVC_Begin_Nest_Exec
NESTWRAP _vmm_begin_nest_v86, SVC_Begin_Nest_V86_Exec
NESTWRAP _vmm_end_nest, SVC_End_Nest_Exec
NESTWRAP _vmm_resume_exec, SVC_Resume_Exec

; void vmm_far_call(u32 seg, u32 off, void *crs)
_vmm_far_call proc
        push ebp
        push ebx
        mov ecx, [esp+12]
        mov edx, [esp+16]
        mov ebp, [esp+20]
        VMMCALL SVC_Get_Cur_VM_Handle
        VMMCALL SVC_Simulate_Far_Call
        pop ebx
        pop ebp
        ret
_vmm_far_call endp

; void vmm_exec_int(u32 n, void *crs)
_vmm_exec_int proc
        push ebp
        push ebx
        mov eax, [esp+12]
        mov ebp, [esp+16]
        VMMCALL SVC_Get_Cur_VM_Handle
        VMMCALL SVC_Exec_Int
        pop ebx
        pop ebp
        ret
_vmm_exec_int endp

; void vmm_save_client(void *buf, void *crs) / vmm_restore_client(void *buf, void *crs)
_vmm_save_client proc
        push ebp
        push edi
        mov edi, [esp+12]
        mov ebp, [esp+16]
        VMMCALL SVC_Save_Client_State
        pop edi
        pop ebp
        ret
_vmm_save_client endp

_vmm_restore_client proc
        push ebp
        push esi
        mov esi, [esp+12]
        mov ebp, [esp+16]
        VMMCALL SVC_Restore_Client_State
        pop esi
        pop ebp
        ret
_vmm_restore_client endp

; void vmm_begin_crit(void) / vmm_end_crit(void)
_vmm_begin_crit proc
        push ecx
        mov ecx, 1              ; Block_Svc_Ints
        VMMCALL SVC_Begin_Critical_Section
        pop ecx
        ret
_vmm_begin_crit endp

_vmm_end_crit proc
        VMMCALL SVC_End_Critical_Section
        ret
_vmm_end_crit endp

; u32 vpicd_virtualize(void *vid) -> handle or 0
_vpicd_virtualize proc
        push edi
        mov edi, [esp+8]
        VMMCALL SVC_VPICD_Virtualize_IRQ
        jnc .ok
        xor eax, eax
.ok:    pop edi
        ret
_vpicd_virtualize endp

_vpicd_force_default proc
        mov eax, [esp+4]
        VMMCALL SVC_VPICD_Force_Default_Behavior
        ret
_vpicd_force_default endp

_vpicd_phys_eoi proc
        mov eax, [esp+4]
        VMMCALL SVC_VPICD_Phys_EOI
        ret
_vpicd_phys_eoi endp

_vpicd_unmask proc
        mov eax, [esp+4]
        VMMCALL SVC_VPICD_Physically_Unmask
        ret
_vpicd_unmask endp

_vpicd_mask proc
        mov eax, [esp+4]
        VMMCALL SVC_VPICD_Physically_Mask
        ret
_vpicd_mask endp

; int vkd_force_keys(u8 *buf, u32 n) -> number of keys not accepted
_vkd_force_keys proc
        push esi
        mov esi, [esp+8]
        mov ecx, [esp+12]
        VMMCALL SVC_VKD_Force_Keys
        jc .full
        xor ecx, ecx
.full:  mov eax, ecx
        pop esi
        ret
_vkd_force_keys endp

; u32 vkd_kbd_owner(void)
_vkd_kbd_owner proc
        push ebx
        VMMCALL SVC_VKD_Get_Kbd_Owner
        mov eax, ebx
        pop ebx
        ret
_vkd_kbd_owner endp

; void vtd_min_period(u32 ms)
_vtd_min_period proc
        mov eax, [esp+4]
        VMMCALL SVC_VTD_Begin_Min_Int_Period
        ret
_vtd_min_period endp

ifdef PKG_AUDIO
; ---- Sound Blaster emulation ----
; I/O handler: EAX = data (out), EBX = VM, ECX = type, EDX = port, EBP -> client registers.
; Word, dword and string accesses are split into bytes by Simulate_IO.
externdef _vxd_sbio:near
_thk_sbio proc
        test ecx, not 4
        jz .byte
        VMMCALL SVC_Simulate_IO
        ret
.byte:  push ebx
        push ecx
        push edx
        push esi
        push edi
        push ebp
        cld
        push ebx
        and ecx, 4
        push ecx
        push eax
        push edx
        call _vxd_sbio
        add esp, 16
        pop ebp
        pop edi
        pop esi
        pop edx
        pop ecx
        pop ebx
        ret
_thk_sbio endp

; Windows 3.x: general protection faults of V86 and protected-mode code (the 8237 status
; ports, which VDMAD keeps): EBX = VM, EBP -> client registers; handled or on to the next
externdef _vxd_iofault:near
    public _v86gp_prev
    public _pmgp_prev
_v86gp_prev     dd 0
_pmgp_prev      dd 0
_thk_v86gp proc
        pushad
        cld
        push 0
        push ebp
        push ebx
        call _vxd_iofault
        add esp, 12
        test eax, eax
        popad
        jz .chain
        ret
.chain: jmp [_v86gp_prev]
_thk_v86gp endp

_thk_pmgp proc
        pushad
        cld
        push 1
        push ebp
        push ebx
        call _vxd_iofault
        add esp, 12
        test eax, eax
        popad
        jz .chain
        ret
.chain: jmp [_pmgp_prev]
_thk_pmgp endp

; int vmm_hook_fault(u32 pm, u32 vec, void *handler, u32 *prev) -> 0 ok
_vmm_hook_fault proc
        push esi
        mov eax, [esp+12]
        mov esi, [esp+16]
        cmp dword ptr [esp+8], 0
        jne .pm
        VMMCALL SVC_Hook_V86_Fault
        jmp .d
.pm:    VMMCALL SVC_Hook_PM_Fault
.d:     sbb eax, eax
        mov edx, [esp+20]
        mov [edx], esi
        pop esi
        ret
_vmm_hook_fault endp

; u32 vmm_simulate_in(u32 vm, u32 port, void *client): byte input through the port's handler
_vmm_simulate_in proc
        push ebx
        push ebp
        mov ebx, [esp+12]
        mov edx, [esp+16]
        mov ebp, [esp+20]
        xor ecx, ecx
        VMMCALL SVC_Simulate_IO
        movzx eax, al
        pop ebp
        pop ebx
        ret
_vmm_simulate_in endp

; u32 vmm_sel_base(u32 vm, u32 sel): linear base of a selector of the VM (_SelectorMapFlat)
_vmm_sel_base proc
        push 0
        push dword ptr [esp+12]
        push dword ptr [esp+12]
        VMMCALL SVC__SelectorMapFlat
        add esp, 12
        ret
_vmm_sel_base endp

; VDMAD callback: EAX = DMA handle, EBX = VM
externdef _vxd_sbdma:near
_thk_sbdma proc
        pushad
        cld
        push ebx
        push eax
        call _vxd_sbdma
        add esp, 8
        popad
        ret
_thk_sbdma endp

; VPICD EOI of the virtual interrupt: EAX = IRQ handle, EBX = VM
externdef _vxd_sbeoi:near
_thk_sbeoi proc
        pushad
        cld
        push ebx
        push eax
        call _vxd_sbeoi
        add esp, 8
        popad
        ret
_thk_sbeoi endp

; physical interrupts on the line we emulate belong to someone else
_thk_sbhw proc
        stc
        ret
_thk_sbhw endp

; int vmm_install_io(u32 port, void *handler) -> 0 ok
_vmm_install_io proc
        push esi
        mov edx, [esp+8]
        mov esi, [esp+12]
        VMMCALL SVC_Install_IO_Handler
        sbb eax, eax
        pop esi
        ret
_vmm_install_io endp

; int vmm_remove_io(u32 port) -> 0 ok (Remove_IO_Handler, VMM 4.0)
_vmm_remove_io proc
        mov edx, [esp+4]
        VMMCALL 00010116h
        sbb eax, eax
        ret
_vmm_remove_io endp

; u32 vdmad_phys_status(void): AL = 8237 #1 status, AH = #2, as VDMAD keeps them (VDMAD 4.0)
_vdmad_phys_status proc
        VMMCALL 0004001Dh               ; VDMAD_Get_Phys_Status
        movzx eax, ax
        ret
_vdmad_phys_status endp

; void vmm_untrap_io(u32 port)
_vmm_untrap_io proc
        mov edx, [esp+4]
        VMMCALL SVC_Disable_Global_Trapping
        ret
_vmm_untrap_io endp

; u32 vdmad_virtualize(u32 channel, void *callback) -> handle or 0
_vdmad_virtualize proc
        push esi
        mov eax, [esp+8]
        mov esi, [esp+12]
        VMMCALL SVC_VDMAD_Virtualize_Channel
        jnc .ok
        xor eax, eax
.ok:    pop esi
        ret
_vdmad_virtualize endp

; void vdmad_get_state(u32 h, u32 vm, u32 *out) : out[0] address, out[1] count, out[2] mode | flags << 8
_vdmad_get_state proc
        push ebx
        push esi
        push edi
        mov eax, [esp+16]
        mov ebx, [esp+20]
        VMMCALL SVC_VDMAD_Get_Virt_State
        mov edi, [esp+24]
        mov [edi], esi
        mov [edi+4], ecx
        movzx edx, dx
        mov [edi+8], edx
        pop edi
        pop esi
        pop ebx
        ret
_vdmad_get_state endp

; void vdmad_set_state(u32 h, u32 vm, u32 addr, u32 count, u32 modeflags)
_vdmad_set_state proc
        push ebx
        push esi
        push edi
        mov eax, [esp+16]
        mov ebx, [esp+20]
        mov esi, [esp+24]
        mov ecx, [esp+28]
        mov edx, [esp+32]
        VMMCALL SVC_VDMAD_Set_Virt_State
        pop edi
        pop esi
        pop ebx
        ret
_vdmad_set_state endp

; void vpicd_request(u32 irqh, u32 vm, u32 set)
_vpicd_request proc
        push ebx
        mov eax, [esp+8]
        mov ebx, [esp+12]
        cmp dword ptr [esp+16], 0
        je .clr
        VMMCALL SVC_VPICD_Set_Int_Request
        pop ebx
        ret
.clr:   VMMCALL SVC_VPICD_Clear_Int_Request
        pop ebx
        ret
_vpicd_request endp

endif

; u64-free cpu helpers
_cpu_rdtsc_lo proc
        .586
        rdtsc
        .386
        ret
_cpu_rdtsc_lo endp

_LTEXT ends

	end
