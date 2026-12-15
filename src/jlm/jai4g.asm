;
; jai4g.asm: a small JLM that moves every PCI resource above 4G below 4G
;
        .386
        .model flat
        option dotname

        .xlist
        .xcref
        include jlm.inc
        .list
        .cref

j4g_init proto c

RELREG equ <>

ifdef _DEBUG
CStr macro text:vararg
local sym
	.const
sym db text,0
	.code
	exitm <offset sym>
endm
kprintf proto fastcall :ptr, :vararg
;--- note: @dprintf won't preserve all registers, eax/ecx/edx are changed!
@dprintf equ <invoke kprintf, >
else
@dprintf equ <;>
endif

        .data

ifdef RELREG
pRegions dd offset Regions
Regions  dd 64 dup (0)
endif

        .code

;--- display a char via DOS

plat_dosout proc c uses ebx char:byte
	pushad
	movzx esi, char
	@VMMCall Get_Cur_VM_Handle
	mov ebp, [ebx].cb_s.CB_Client_Pointer
	@VMMCall Begin_Nest_Exec
	mov eax, esi
	mov byte ptr [ebp].Client_Reg_Struc.Client_EDX, al
	mov byte ptr [ebp].Client_Reg_Struc.Client_EAX+1, 2
	mov eax, 21h
	@VMMCall Exec_Int
	@VMMCall End_Nest_Exec
	popad
	ret
plat_dosout endp

; u32 j4g_map(u32 phys, u32 len): linear address, 0xFFFFFFFF on failure
;--- _MapPhysToLinear() isn't implemented in jload;
;--- but _PageReserve() + _PageCommitPhys() will do the job as well

j4g_map proc c uses ebx physAddr:dword, size_:dword
if 0
        push 0
        push size_
        push physAddr
        @VMMCall _MapPhysToLinear
        add esp, 12
else
        @dprintf CStr("j4g_map(%X, %X)",10), physAddr, size_
;--- don't map addresses in conv. memory
        mov eax, physAddr
        cmp eax, 0100000h
        jb done
        push 0
        mov eax, size_
        add eax, 4096-1
        shr eax, 12
        push eax
        push PR_PRIVATE
        @VMMCall _PageReserve
        add esp, 3*4
        cmp eax, -1
        jz failed
        mov ebx, eax
;--- save mapped region so it can be released
        mov edx, pRegions
        mov [edx], eax
        add pRegions, 4
        push PC_INCR or PC_WRITEABLE
        mov edx, physAddr
        shr edx, 12
        push edx   ;phys page
        mov ecx, size_
        add ecx, 4096-1
        shr ecx, 12
        push ecx   ;pages
        shr eax, 12
        push eax   ;linear page
        @VMMCall _PageCommitPhys
        add esp, 4*4
        mov eax, physAddr
        and eax, 0fffh
        or eax, ebx
failed:
done:
endif
        ret
j4g_map endp

_cstart proc fastcall
        ret
_cstart endp

start proc c
        call j4g_init
ifdef RELREG
        push esi
        mov esi, offset Regions
nextreg:
        cmp esi, pRegions
        jz done
        lodsd
        push 0
        push eax
        @VMMCall _PageFree    ;free region allocated with _PageReserve
        add esp, 2*4
        jmp nextreg
done:
        pop esi
endif
        mov eax, 80000001h
        ret
start endp

        end start
