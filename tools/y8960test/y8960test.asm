; y8960test.asm -- a test ROM for the Y8960 Cartridge (HRA!) and anything that emulates it.
;
; SPDX-License-Identifier: 0BSD
; Copyright (C) 2026 muhanpong
; Permission to use, copy, modify, and/or distribute this software for any purpose with or
; without fee is hereby granted.  THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS
; ALL WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
; MERCHANTABILITY AND FITNESS.  IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL,
; DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS
; OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS
; ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
;
; Written from the cartridge's public description (github.com/hra1129/Y8960_Cartridge:
; doc/spec/system_controller.md, ioport.txt, memory_map.txt) and openMSX's Y8960Cartridge
; model.  It contains no code or data of the cartridge's BIOS.
;
; Use: the 128 KB image goes where the cartridge's BIOS ROM goes (MiSTer MSX core: OSD
; "Load Y8960 BIOS ROM", slot type Y8960; openMSX: -cart y8960test.rom -romtype
; Y8960Cartridge).  At boot its INIT runs every test, prints PASS / FAIL per line, keeps a
; result table in RAM (RESTAB) and waits for a key; the key continues the boot.
;
; Image: 16 banks of 8 KB.  Bank 0 holds this code (4000h-5EFFh); every bank n carries a
; tag at offset 1F00h ("Y8TAG", n, n xor FFh, 5Ah) so the mapper tests can tell the banks
; apart.  The code runs from 4000h-5FFFh (region 2, bank 0, never switched); the tests
; switch regions 3 (6000h), 4 (8000h) and 5 (A000h).  Variables live in page 3 RAM.

        DEVICE NOSLOT64K

; ---- BIOS ----
ENASLT  equ 0024h
CHGET   equ 009Fh
CHPUT   equ 00A2h
INITXT  equ 006Ch
RSLREG  equ 0138h
LINL40  equ 0F3AEh
EXPTBL  equ 0FCC1h
SLTTBL  equ 0FCC5h
CSRY    equ 0F3DCh

; ---- RAM (page 3) ----
RESTAB  equ 0C000h          ; "Y8RS", count, then one byte per test: 1 pass, 2 fail, 3 n/a
NTEST   equ RESTAB+4
RESULTS equ RESTAB+5
MYSLOT  equ 0C080h          ; this cartridge's slot id (page 1)
P2SLOT  equ 0C081h          ; page 2's slot before the tests
SYSSAV  equ 0C082h          ; 40h as found (the switched I/O device selected)
NFAIL   equ 0C083h
TMPB    equ 0C084h          ; scratch
FW20    equ 0C085h          ; 10h: 7FFFh bit 4 (OPL2_SEL) is there, cartridge v0.9.20 or later; else 0
DETAIL  equ 0C090h          ; three bytes of detail for the failing line
BUF     equ 0C100h          ; 256 bytes

TAGOFS  equ 1F00h

        ORG 4000h
        db "AB"
        dw init
        dw 0,0,0
        ds 6,0

; =========================================================================================
init:
        di
        push af
        push bc
        push de
        push hl
        push ix
        push iy
        ld a,40
        ld (LINL40),a
        call INITXT
        ld hl,RESTAB
        ld (hl),'Y'
        inc hl
        ld (hl),'8'
        inc hl
        ld (hl),'R'
        inc hl
        ld (hl),'S'
        xor a
        ld (NTEST),a
        ld (NFAIL),a
        ld hl,s_title
        call puts
        ld b,1
        call getslot
        ld (MYSLOT),a
        ld b,2
        call getslot
        ld (P2SLOT),a
        ld hl,s_slot
        call puts
        ld a,(MYSLOT)
        call puthex
        call crlf
        ; page 2 = this cartridge, for regions 4 and 5
        ld a,(MYSLOT)
        ld h,80h
        call ENASLT
        di
        ; a known mapper state: regions 3-5 = banks 1-3, normal mode, enablers off
        xor a
        ld (48FBh),a
        ld a,1
        ld (7000h),a
        ld a,2
        ld (9000h),a
        ld a,3
        ld (0B000h),a
        xor a
        ld (7FFFh),a
        ld (7FF6h),a

        call t_sysctl
        call t_board
        call t_enabler
        call t_rombank
        call t_mirror
        call t_regions
        call t_ramwp
        call t_ramrw
        call t_scc
        call t_closed
        call t_oplid
        call t_opltim
        call t_oplmm
        call t_adpcm
        call t_pcmbsy
        call t_opm
        call t_opmmm
        call t_timer
        call t_opl2sel
        call t_pcm

        ; leave the cartridge as reset left it
        xor a
        ld (48FBh),a
        ld (7FFFh),a
        ld (7FF6h),a
        ld a,1
        ld (7000h),a
        ld a,2
        ld (9000h),a
        ld a,3
        ld (0B000h),a
        ; summary (24 lines with the title: no empty line)
        ld a,(NFAIL)
        or a
        ld hl,s_allok
        jr z,.sum
        ld hl,s_fails
        call puts
        ld a,(NFAIL)
        call putdec
        ld hl,s_failt
.sum:   call puts
        ld hl,s_key
        call puts
        ld a,(P2SLOT)
        ld h,80h
        call ENASLT
        ei
        call CHGET
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        pop af
        ret

; =========================================================================================
; Result helpers.  A test sets DETAIL (three bytes) before calling fail.
begin:  ; HL = name.  Prints it padded to 27 columns.
        push hl
        call puts
        pop hl
        ld b,0
.len:   ld a,(hl)
        or a
        jr z,.pad
        inc hl
        inc b
        jr .len
.pad:   ld a,27
        sub b
        ret c
        ret z
        ld b,a
.pl:    ld a,'.'
        call putc
        djnz .pl
        ret
record: ; A = code
        push af
        push hl
        push de
        ld e,a
        ld a,(NTEST)
        ld l,a
        ld h,0
        ld bc,RESULTS
        add hl,bc
        ld (hl),e
        inc a
        ld (NTEST),a
        pop de
        pop hl
        pop af
        ret
pass:   ld a,1
        call record
        ld hl,s_pass
        jp puts
na:     ld a,3
        call record
        ld hl,s_na
        jp puts
fail:   ld a,2
        call record
        ld a,(NFAIL)
        inc a
        ld (NFAIL),a
        ld hl,s_fail
        call puts
        ld a,(DETAIL)
        call puthex
        ld a,(DETAIL+1)
        call puthex
        ld a,(DETAIL+2)
        call puthex
        jp crlf
setdet: ; DETAIL = A (got), B (want), C (where)
        ld (DETAIL),a
        ld a,b
        ld (DETAIL+1),a
        ld a,c
        ld (DETAIL+2),a
        ret

; =========================================================================================
; 1. System controller: switched I/O id 80h, board 02h (spec system_controller.md)
t_sysctl:
        ld hl,n_sysctl
        call begin
        in a,(40h)
        cpl
        ld (SYSSAV),a           ; the device that was selected (FFh -> 00h: none)
        ld a,80h
        out (40h),a
        in a,(40h)
        ld bc,7F01h
        cp 7Fh
        jr nz,.bad
        ld a,81h                ; another id: not this device
        out (40h),a
        in a,(40h)
        ld bc,7E02h
        cp 7Eh                  ; (81h selected: 7Eh if a device 81h exists, else FFh)
        jr z,.bad
        call sysrest
        jp pass
.bad:   call setdet
        call sysrest
        jp fail
sysrest:
        ld a,(SYSSAV)
        out (40h),a
        ret

t_board:
        ld hl,n_board
        call begin
        ld a,80h
        out (40h),a
        in a,(41h)              ; no board selected yet
        ld bc,0FF01h
        cp 0FFh
        jr nz,.bad
        ld a,02h
        out (41h),a
        in a,(41h)
        ld bc,0FD02h
        cp 0FDh
        jr nz,.bad
        in a,(42h)              ; no function selected: FFh
        ld bc,0FF03h
        cp 0FFh
        jr nz,.bad
        ld a,03h                ; another board id deselects
        out (41h),a
        in a,(41h)
        ld bc,0FF04h
        cp 0FFh
        jr nz,.bad
        call sysrest
        jp pass
.bad:   call setdet
        call sysrest
        jp fail

; =========================================================================================
; 2. I/O Enabler2 at 7FFFh: readable, bits 0, 1, 2, 7, and from cartridge v0.9.20 bit 4
;    (OPL2_SEL); the others read 0
t_enabler:
        ld hl,n_enabler
        call begin
        ld a,10h
        ld (7FFFh),a
        ld a,(7FFFh)
        and 10h
        ld (FW20),a             ; which of the two it is
        ld hl,tab_en
.lp:    ld a,(hl)
        cp 0AAh                 ; end
        jr z,.ok
        ld (7FFFh),a
        ld c,a
        ld a,(FW20)
        and c                   ; bit 4 as written, where there is one
        inc hl
        or (hl)
        ld b,a
        inc hl
        ld a,(7FFFh)
        cp b
        jr z,.lp
        ld c,l
        call setdet
        xor a
        ld (7FFFh),a
        jp fail
.ok:    xor a
        ld (7FFFh),a
        jp pass
tab_en: ; written, read (without bit 4)
        db 00h,00h, 87h,87h, 78h,00h, 01h,01h, 7Dh,05h, 80h,80h, 0FFh,87h, 00h,00h, 0AAh

; =========================================================================================
; 3. Mapper: ROM banks 0-15 through region 4 (bank register 9000h)
chktag: ; HL = tag address, A = bank expected.  Z = ok.  A = bank found (or FEh: no tag)
        ld c,a
        ld a,(hl)
        cp 'Y'
        jr nz,.no
        inc hl
        inc hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)               ; bank number
        inc hl
        ld b,(hl)               ; its complement
        ld e,a
        cpl
        cp b
        jr nz,.no
        ld a,e
        cp c
        ret
.no:    ld a,0FEh
        or a
        ret
t_rombank:
        ld hl,n_rombank
        call begin
        ld d,0
.lp:    ld a,d
        ld (9000h),a
        push de
        ld hl,8000h+TAGOFS
        ld a,d
        call chktag
        pop de
        jr nz,.bad
        inc d
        ld a,d
        cp 16
        jr nz,.lp
        ld a,2
        ld (9000h),a
        jp pass
.bad:   ld b,d
        ld c,1
        call setdet
        ld a,2
        ld (9000h),a
        jp fail

; the bank number keeps 6 bits: 32-47 and 64+n show bank n (n < 16)
t_mirror:
        ld hl,n_mirror
        call begin
        ld hl,tab_mir
.lp:    ld a,(hl)
        cp 0AAh
        jr z,.ok
        ld (9000h),a
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push de
        ld hl,8000h+TAGOFS
        ld a,d
        call chktag
        pop de
        pop hl
        jr nz,.bad
        jr .lp
.ok:    ld a,2
        ld (9000h),a
        jp pass
.bad:   ld b,d
        ld c,2
        call setdet
        ld a,2
        ld (9000h),a
        jp fail
tab_mir: db 32,0, 37,5, 47,15, 64,0, 79,15, 0C5h,5, 0AAh

; regions 3 (7000h) and 5 (B000h) switch on their own
t_regions:
        ld hl,n_regions
        call begin
        ld a,9
        ld (0B000h),a
        ld a,12
        ld (7000h),a
        ld hl,0A000h+TAGOFS
        ld a,9
        call chktag
        ld bc,0905h
        jr nz,.bad
        ld hl,6000h+TAGOFS
        ld a,12
        call chktag
        ld bc,0C03h
        jr nz,.bad
        ld hl,8000h+TAGOFS      ; region 4 untouched (bank 2)
        ld a,2
        call chktag
        ld bc,0204h
        jr nz,.bad
        ld a,1
        ld (7000h),a
        ld a,3
        ld (0B000h),a
        jp pass
.bad:   call setdet
        ld a,1
        ld (7000h),a
        ld a,3
        ld (0B000h),a
        jp fail

; =========================================================================================
; 4. RAM (banks 16-31): read-only in normal mode, writable in RAM mode (48FBh bit 0,
;    bank registers then at 48FCh-48FFh)
t_ramwp:
        ld hl,n_ramwp
        call begin
        ld a,16
        ld (9000h),a
        ld a,(8123h)
        ld b,a
        cpl
        ld (8123h),a
        ld a,(8123h)
        cp b
        ld c,1
        jr nz,.bad
        ld a,2
        ld (9000h),a
        jp pass
.bad:   call setdet
        ld a,2
        ld (9000h),a
        jp fail

t_ramrw:
        ld hl,n_ramrw
        call begin
        ld a,1
        ld (48FBh),a            ; RAM mode
        ; bank 16+n: 8000h = n xor 3Ch, 9FFFh = n xor C3h
        ld d,0
.w:     ld a,d
        add a,16
        ld (48FEh),a            ; region 4
        ld a,d
        xor 3Ch
        ld (8000h),a
        ld a,d
        xor 0C3h
        ld (9FFFh),a
        inc d
        ld a,d
        cp 16
        jr nz,.w
        ld d,0
.r:     ld a,d
        add a,16
        ld (48FEh),a
        ld a,d
        xor 3Ch
        ld b,a
        ld a,(8000h)
        cp b
        jr nz,.bad
        ld a,d
        xor 0C3h
        ld b,a
        ld a,(9FFFh)
        cp b
        jr nz,.bad
        inc d
        ld a,d
        cp 16
        jr nz,.r
        ; region 3 and 5 reach the same RAM: bank 21 through 48FDh (6000h) and 48FFh (A000h)
        ld a,21
        ld (48FDh),a
        ld (48FFh),a
        ld a,(6000h)
        ld b,5 xor 3Ch
        cp b
        ld d,33h
        jr nz,.bad
        ld a,(0BFFFh)
        ld b,5 xor 0C3h
        cp b
        ld d,35h
        jr nz,.bad
        ; RAM mode off: the data stays readable through the normal bank registers
        ld a,1
        ld (48FDh),a
        ld a,3
        ld (48FFh),a
        ld a,2
        ld (48FEh),a
        xor a
        ld (48FBh),a
        ld a,16+7
        ld (9000h),a
        ld a,(8000h)
        ld b,7 xor 3Ch
        cp b
        ld d,40h
        jr nz,.bad2
        ld a,2
        ld (9000h),a
        jp pass
.bad:   push af
        ld a,1
        ld (48FDh),a
        ld a,3
        ld (48FFh),a
        ld a,2
        ld (48FEh),a
        xor a
        ld (48FBh),a
        pop af
.bad2:  ld c,d
        call setdet
        ld a,2
        ld (9000h),a
        jp fail

; =========================================================================================
; 5. SCC: bank 3Fh in region 4 shows the SCC at 9800h-9FFFh; wave memory 9800h-987Fh
t_scc:
        ld hl,n_scc
        call begin
        ld a,3Fh
        ld (9000h),a
        ld hl,9800h
        ld b,80h
.w:     ld a,l
        xor 5Ah
        ld (hl),a
        inc hl
        djnz .w
        ld hl,9800h
        ld b,80h
.r:     ld a,l
        xor 5Ah
        ld c,a
        ld a,(hl)
        cp c
        jr nz,.bad
        inc hl
        djnz .r
        ; quiet the channels (key off) and leave the SCC bank
        xor a
        ld (988Fh),a
        ld a,2
        ld (9000h),a
        jp pass
.bad:   ld b,c
        ld c,l
        call setdet
        xor a
        ld (988Fh),a
        ld a,2
        ld (9000h),a
        jp fail

; =========================================================================================
; 6. Ports closed after reset / with the enablers off: C0h (OPL2), 7Fh (OPM), B0h (timer)
t_closed:
        ld hl,n_closed
        call begin
        xor a
        ld (7FFFh),a
        in a,(0C0h)
        ld bc,0FFC0h
        cp 0FFh
        jr nz,.bad
        in a,(7Fh)
        ld bc,0FF7Fh
        cp 0FFh
        jr nz,.bad
        in a,(0B2h)
        ld bc,0FFB2h
        cp 0FFh
        jr nz,.bad
        jp pass
.bad:   call setdet
        jp fail

; =========================================================================================
; OPL2 helpers (ports C0h / C1h)
dly:    push bc
        ld b,60
.l:     djnz .l
        pop bc
        ret
oplw:   ; register D <- E through the ports
        ld a,d
        out (0C0h),a
        call dly
        ld a,e
        out (0C1h),a
        jp dly
oplmw:  ; register D <- E through 7FF2h / 7FF3h
        ld a,d
        ld (7FF2h),a
        call dly
        ld a,e
        ld (7FF3h),a
        jp dly
oplr:   ; A = register D
        ld a,d
        out (0C0h),a
        call dly
        in a,(0C1h)
        ret
oplq:   ; quiet: flags reset, all masked, timers stopped, ADPCM reset
        ld de,0478h
        call oplw
        ld de,0480h
        call oplw
        ld de,0701h
        call oplw
        ld de,0700h
        jp oplw

; 7. status register: bits 2-1 = 11 with nothing pending (the MSX-AUDIO detection test)
t_oplid:
        ld hl,n_oplid
        call begin
        ld a,01h
        ld (7FFFh),a
        call oplq
        in a,(0C0h)
        and 07h
        ld bc,0601h
        cp 06h
        jr nz,.bad
        jp pass
.bad:   call setdet
        jp fail

; 8. timer 1 through the ports: R#02 = F0h (16 x 80 us), R#04 = 01h, wait for status bit 6
opltimer:       ; Z = the flag came and went as it should.  Writes with the routine in IX.
        ld de,0478h             ; all masked, stopped
        call jpix
        ld de,0480h             ; flags reset
        call jpix
        ld de,0438h             ; T1 unmasked (T2, EOS, BUF_RDY masked: BUF_RDY is up
        call jpix               ; whenever the ADPCM is idle and would hold the IRQ)
        ld de,02F0h
        call jpix
        ld de,0439h             ; start timer 1
        call jpix
        ld hl,0
.w:     in a,(0C0h)
        bit 6,a
        jr nz,.got
        dec hl
        ld a,h
        or l
        jr nz,.w
        ld bc,0001h             ; never came
        or 1
        ret
.got:   ld (TMPB),a
        ld de,0478h             ; stop, mask all
        call jpix
        ld de,0480h             ; reset the flags
        call jpix
        in a,(0C0h)
        and 0C0h                ; IRQ and T1 gone
        ld bc,0002h
        ret nz
        ld a,(TMPB)
        and 80h                 ; IRQ was up with the flag
        ld bc,0003h
        jr z,.noirq
        xor a
        ret
.noirq: or 1
        ret
jpix:   jp (ix)

t_opltim:
        ld hl,n_opltim
        call begin
        ld ix,oplw
        call opltimer
        push af
        call oplq
        pop af
        jp z,pass
        call setdet
        jp fail

; 9. the same with the writes through 7FF2h / 7FF3h (status still read at C0h)
t_oplmm:
        ld hl,n_oplmm
        call begin
        ld ix,oplmw
        call opltimer
        push af
        call oplq
        pop af
        jp z,pass
        call setdet
        jp fail

; =========================================================================================
; 10. ADPCM sample RAM, 256 KB: five 4-byte blocks at 00000h, 10000h, 20000h, 30000h,
;     3FFFCh, written with distinct data, read back.  A smaller or folded RAM fails.
bufrdy: ; wait for BUF_RDY (status bit 3).  NZ on timeout
        push hl
        ld hl,0
.w:     in a,(0C0h)
        and 08h
        jr nz,.ok
        dec hl
        ld a,h
        or l
        jr nz,.w
        pop hl
        or 1
        ret
.ok:    pop hl
        xor a
        ret
adpaddr:        ; start = stop = unit HL (4-byte units)
        ld d,09h
        ld e,l
        call oplw
        ld d,0Ah
        ld e,h
        call oplw
        ld d,0Bh
        ld e,l
        call oplw
        ld d,0Ch
        ld e,h
        jp oplw
adpwr:  ; write the 4 bytes at (IY) to unit HL
        push hl
        ld de,0701h
        call oplw
        ld de,0760h             ; REC + MEMORY DATA: write
        call oplw
        ld de,0800h             ; RAM, 256 kbit chips
        call oplw
        pop hl
        call adpaddr
        ld a,0Fh
        out (0C0h),a
        call dly
        ld b,4
.lp:    ld a,(iy+0)
        out (0C1h),a
        call dly
        call bufrdy
        jr nz,.to
        inc iy
        djnz .lp
        ld de,0701h
        call oplw
        xor a
        ret
.to:    ld de,0701h
        call oplw
        or 1
        ret
adprd:  ; read 4 bytes of unit HL to (IY)
        push hl
        ld de,0701h
        call oplw
        ld de,0720h             ; MEMORY DATA: read
        call oplw
        ld de,0800h
        call oplw
        pop hl
        call adpaddr
        ld a,0Fh
        out (0C0h),a
        call dly
        ld b,2                  ; two dummy reads
.dm:    call bufrdy
        jr nz,.to
        in a,(0C1h)
        call dly
        djnz .dm
        ld b,4
.lp:    call bufrdy
        jr nz,.to
        in a,(0C1h)
        ld (iy+0),a
        call dly
        inc iy
        djnz .lp
        ld de,0701h
        call oplw
        xor a
        ret
.to:    ld de,0701h
        call oplw
        or 1
        ret
t_adpcm:
        ld hl,n_adpcm
        call begin
        ld a,01h
        ld (7FFFh),a
        call oplq
        ld de,1200h             ; ADPCM volume 0
        call oplw
        ld de,0470h             ; BUF_RDY unmasked: masked, it does not show in the status
        call oplw
        ld de,0480h
        call oplw
        ; write
        ld ix,tab_adu
        ld iy,tab_adp
.w:     ld l,(ix+0)
        ld h,(ix+1)
        ld a,(ix+2)
        or a
        jr z,.wdone
        call adpwr
        ld c,10h
        jr nz,.bad0
        inc ix
        inc ix
        inc ix
        jr .w
.wdone: ; read back
        ld ix,tab_adu
        ld iy,BUF
.r:     ld a,(ix+2)
        or a
        jr z,.rdone
        ld l,(ix+0)
        ld h,(ix+1)
        call adprd
        ld c,20h
        jr nz,.bad0
        inc ix
        inc ix
        inc ix
        jr .r
.rdone: ld hl,tab_adp
        ld de,BUF
        ld b,20
.c:     ld a,(de)
        cp (hl)
        jr nz,.cbad
        inc hl
        inc de
        djnz .c
        call oplq
        jp pass
.cbad:  ld c,b                  ; 20 - c = byte index; block = index / 4
        ld b,(hl)
        jr .bad1
.bad0:  xor a
        ld b,a
.bad1:  call setdet
        call oplq
        jp fail
tab_adu: dw 0000h                ; byte 00000h
        db 1
        dw 4000h                ; byte 10000h
        db 1
        dw 8000h                ; byte 20000h
        db 1
        dw 0C000h               ; byte 30000h
        db 1
        dw 0FFFFh               ; byte 3FFFCh
        db 1
        dw 0
        db 0
tab_adp: db 11h,22h,33h,44h, 0A5h,5Ah,0C3h,3Ch, 01h,02h,04h,08h, 0FEh,0DCh,0BAh,98h, 76h,54h,32h,10h

; 11. PCM_BSY (status bit 0) follows R#07 START after RESET (the Y8960's rule; a Y8950
;     takes START as written, so A1h would set it there)
t_pcmbsy:
        ld hl,n_pcmbsy
        call begin
        ld a,01h
        ld (7FFFh),a
        call oplq
        ld de,1200h
        call oplw
        ld hl,0                 ; play unit 0..0, silent
        call adpaddr
        ld de,07A0h             ; START + MEMORY DATA
        call oplw
        in a,(0C0h)
        and 01h
        ld bc,0001h
        cp 01h
        jr nz,.bad
        ld de,07A1h             ; START + RESET: the Y8960 clears PCM_BSY
        call oplw
        in a,(0C0h)
        and 01h
        ld bc,0102h
        jr nz,.bad
        ld de,07A0h
        call oplw
        ld de,0701h
        call oplw
        in a,(0C0h)
        and 01h
        ld bc,0103h
        jr nz,.bad
        call oplq
        jp pass
.bad:   call setdet
        call oplq
        jp fail

; =========================================================================================
; 19. 7FFFh bit 4, OPL2_SEL (cartridge v0.9.20): the OPL2 at C2h/C3h, C0h closed
t_opl2sel:
        ld hl,n_opl2sel
        call begin
        ld a,(FW20)
        or a
        jp z,na
        ld a,11h
        ld (7FFFh),a
        in a,(0C0h)
        ld bc,0FFC0h
        cp 0FFh
        jr nz,.bad
        in a,(0C2h)
        and 07h
        ld bc,06C2h
        cp 06h
        jr nz,.bad
        ; timer 1 through C2h/C3h
        ld de,0480h
        call oplw2
        ld de,02FFh
        call oplw2
        ld de,0439h             ; start timer 1, everything else masked
        call oplw2
        ld b,0
.w:     djnz .w
        in a,(0C2h)
        and 0C0h
        ld bc,0C002h
        cp 0C0h
        jr nz,.bad
        call opl2q
        xor a
        ld (7FFFh),a
        jp pass
.bad:   call setdet
        call opl2q
        xor a
        ld (7FFFh),a
        jp fail
opl2q:  ld de,0478h             ; stop, mask all
        call oplw2
        ld de,0480h
oplw2:  ; register D <- E through C2h / C3h
        ld a,d
        out (0C2h),a
        call dly
        ld a,e
        out (0C3h),a
        jp dly

; =========================================================================================
; 20. The turbo R PCM's registers at 7FE0h/7FE1h (cartridge v0.9.20): the control register
;     reads back, the 2-bit counter runs.  Nothing is heard: the level stays the reset one.
t_pcm:
        ld hl,n_pcm
        call begin
        ld a,(FW20)
        or a
        jp z,na
        ld a,03h
        ld (7FE1h),a
        ld a,(7FE1h)
        and 1Fh
        ld bc,0301h
        cp 03h
        jr nz,.bad
        ld a,12h
        ld (7FE1h),a
        ld a,(7FE1h)
        and 1Fh
        ld bc,1202h
        cp 12h
        jr nz,.bad
        ld a,(7FE0h)
        ld bc,0003h
        ld e,a
        and 0FCh
        ld a,e
        jr nz,.bad
        ld hl,0800h             ; a step every 63.5 us
.cnt:   ld a,(7FE0h)
        cp e
        jr nz,.ok
        dec hl
        ld a,h
        or l
        jr nz,.cnt
        ld a,e
        ld bc,0004h
        jr .bad
.ok:    ld a,02h                ; bit 1 = 0 would leave the whole cartridge silent (upstream 1a6e9f9)
        ld (7FE1h),a
        jp pass
.bad:   call setdet
        ld a,02h
        ld (7FE1h),a
        jp fail

; =========================================================================================
; OPM (YM2151): 7Eh address, 7Fh data / status (enabler bit 2); 7FFBh / 7FFCh in memory
opmbusy:
        push hl
        ld hl,0
.w:     in a,(7Fh)
        rlca
        jr nc,.ok
        dec hl
        ld a,h
        or l
        jr nz,.w
.ok:    pop hl
        ret
opmw:   call opmbusy
        ld a,d
        out (7Eh),a
        call dly
        ld a,e
        out (7Fh),a
        jp dly
opmmw:  call opmbusy
        ld a,d
        ld (7FFBh),a
        call dly
        ld a,e
        ld (7FFCh),a
        jp dly
; timer A: N = 1023 (reg 10h = FFh, 11h = 03h), reg 14h = 15h (load, IRQ enable, reset)
opmtimer:
        ld de,1430h             ; reset both flags, stopped
        call jpix
        ld de,10FFh
        call jpix
        ld de,1103h
        call jpix
        ld de,1415h
        call jpix
        ld hl,0
.w:     in a,(7Fh)
        and 01h
        jr nz,.got
        dec hl
        ld a,h
        or l
        jr nz,.w
        ld bc,0001h
        or 1
        ret
.got:   ld de,1430h
        call jpix
        call opmbusy
        in a,(7Fh)
        and 03h
        ld bc,0002h
        ret
t_opm:
        ld hl,n_opm
        call begin
        ld a,04h
        ld (7FFFh),a
        ld ix,opmw
        call opmtimer
        jp z,pass
        call setdet
        jp fail
t_opmmm:
        ld hl,n_opmmm
        call begin
        ld a,04h
        ld (7FFFh),a
        ld ix,opmmw
        call opmtimer
        jp z,pass
        call setdet
        jp fail

; =========================================================================================
; 12. MSX-TIMER (enabler bit 7): B0h index, B1h register, B2h flags (write 1 clears),
;     B3h counter select / count.  Counter 0: no repeat, resolution 0 (1024 clocks of
;     42.95 MHz a count), terminal 10.
t_timer:
        ld hl,n_timer
        call begin
        ld a,80h
        ld (7FFFh),a
        ld a,00h
        out (0B0h),a
        out (0B1h),a            ; reg 0: no repeat, res 0, no interrupt
        ld a,01h
        out (0B0h),a
        ld a,10
        out (0B1h),a            ; reg 1: terminal 10
        ld a,0Fh
        out (0B2h),a            ; clear the flags
        ; registers read back
        ld a,01h
        out (0B0h),a
        in a,(0B1h)
        ld bc,0A01h
        cp 10
        jr nz,.bad
        ld a,02h
        out (0B0h),a
        ld a,03h                ; reg 2: count, clear
        out (0B1h),a
        ld hl,0
.w:     in a,(0B2h)
        and 01h
        jr nz,.got
        dec hl
        ld a,h
        or l
        jr nz,.w
        ld bc,0102h
        jr .bad
.got:   xor a
        out (0B3h),a            ; select counter 0
        in a,(0B3h)
        ld bc,0A03h             ; stopped at the terminal count
        cp 10
        jr nz,.bad
        ld a,01h
        out (0B2h),a            ; clear the flag
        in a,(0B2h)
        and 01h
        ld bc,0004h
        jr nz,.bad
        xor a
        ld (7FFFh),a
        jp pass
.bad:   call setdet
        xor a
        ld (7FFFh),a
        jp fail

; =========================================================================================
; slot id of page B (1-3), ENASLT format: 80h + secondary * 4 + primary if expanded
getslot:
        push bc
        call RSLREG
        pop bc
        push bc
.sh:    rrca
        rrca
        djnz .sh
        pop bc
        and 3
        ld c,a
        ld e,a
        ld d,0
        ld hl,EXPTBL
        add hl,de
        bit 7,(hl)
        ld a,c
        ret z
        ld hl,SLTTBL
        add hl,de
        ld a,(hl)
.s2:    rrca
        rrca
        djnz .s2
        and 3
        rlca
        rlca
        or c
        or 80h
        ret

; =========================================================================================
; text
; CHPUT may enable interrupts; a test leaves a chip's IRQ up for a moment, and the BIOS
; handler would then run for ever.  Every character goes through putc, which disables
; them again.
putc:   call CHPUT
        di
        ret
puts:   ld a,(hl)
        or a
        ret z
        call putc
        inc hl
        jr puts
putdec: ; A < 100, decimal
        ld b,'0'-1
.t:     inc b
        sub 10
        jr nc,.t
        add a,10
        push af
        ld a,b
        cp '0'
        call nz,putc
        pop af
        add a,'0'
        jp putc
crlf:   ld a,13
        call putc
        ld a,10
        jp putc
puthex: push af
        rrca
        rrca
        rrca
        rrca
        call .nib
        pop af
.nib:   and 0Fh
        add a,'0'
        cp '9'+1
        jr c,.p
        add a,7
.p:     jp putc

s_title: db "Y8960 Cartridge spec test 1.2 (0BSD)",13,10,0
s_slot:  db "cartridge slot: ",0
s_pass:  db "PASS",13,10,0
s_na:    db "n/a",13,10,0
s_fail:  db "FAIL ",0
s_allok: db "ALL PASS",13,10,0
s_fails: db "FAILED TESTS: ",0
s_failt: db 13,10,0
s_key:   db "Press a key to continue booting",0

n_sysctl:  db "SysCtl 40h id 80h",0
n_board:   db "SysCtl 41h/42h board 02h",0
n_enabler: db "7FFFh I/O enabler 2",0
n_rombank: db "ROM banks 0-15",0
n_mirror:  db "bank number 6 bits",0
n_regions: db "regions 6000h/A000h",0
n_ramwp:   db "RAM read-only normal mode",0
n_ramrw:   db "RAM mode banks 16-31",0
n_scc:     db "SCC wave RAM (bank 3Fh)",0
n_closed:  db "ports closed when off",0
n_oplid:   db "OPL2 status 06h",0
n_opltim:  db "OPL2 timer1 (C0h/C1h)",0
n_oplmm:   db "OPL2 timer1 (7FF2h/3h)",0
n_adpcm:   db "ADPCM RAM 256KB",0
n_pcmbsy:  db "PCM_BSY Y8960 rule",0
n_opm:     db "OPM timer A (7Eh/7Fh)",0
n_opmmm:   db "OPM timer A (7FFBh/Ch)",0
n_timer:   db "MSX-TIMER counter 0",0
n_opl2sel: db "OPL2 at C2h/C3h (0.9.20)",0
n_pcm:     db "PCM 7FE0h/7FE1h (0.9.20)",0

codeend:
        ASSERT codeend <= 4000h+TAGOFS

; the bank tags (every bank, this one included) are added by pack.py
        SAVEBIN "bank0.bin",4000h,TAGOFS
