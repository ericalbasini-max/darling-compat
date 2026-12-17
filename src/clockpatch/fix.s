.intel_syntax noprefix
.set clock_calend, 0x6f6f28
.set ticks_per_sec, 0x6f6f20
.set plt_clock_gettime, 0x989f0
.set fn_clock_oldinit, 0x1aad40
.set cave, 0x4f9200

.section .text
.org cave
.global patch_start
patch_start:
    sub rsp, 0x38
    xor eax, eax
    lea rdi, [rip + clock_calend]
    mov ecx, 12
    rep stosq
    mov eax, 1000000000
    mov [rip + ticks_per_sec], rax
    mov [rip + clock_calend], rax
    movabs rax, 18446744072
    mov [rip + clock_calend + 16], rax
    xor edi, edi
    mov rsi, rsp
    call plt_clock_gettime
    mov edi, 1
    lea rsi, [rsp + 16]
    call plt_clock_gettime
    mov rax, [rsp + 16]
    movabs rcx, 1000000000
    imul rax, rcx
    add rax, [rsp + 24]
    mov [rip + clock_calend + 24], rax
    mov rax, [rsp]
    mov [rip + clock_calend + 48], rax
    mov [rip + clock_calend + 64], rax
    mov eax, dword ptr [rsp + 8]
    shl rax, 32
    mov ecx, 1000000000
    xor edx, edx
    div rcx
    shl rax, 32
    mov [rip + clock_calend + 56], rax
    mov [rip + clock_calend + 72], rax
    add rsp, 0x38
    jmp fn_clock_oldinit
patch_end:
