; LSX-Dodgers MZ-2000 / MZ-1E30-compatible SASI HDD loader.
; Reuses the X1 driver's SASI ID/LUN and READ/WRITE(6) packet builder.
#if exists TARGET_MZ700
        include "include/ldhdd_target_mz700.inc"
#else
        include "include/ldhdd_target_mz2000.inc"
#endif

; Compatibility flag for the legacy MZ-1E30 polling implementation.
M2K_BUILD       EQU 1
CONFIG_SIZE     EQU 16
; READ(6)/WRITE(6) have a 21-bit LBA in 256-byte physical blocks.
BDOS            EQU 5

        ORG 0100h
start:
        ld a,(BDOS)
        cp 0C3h
        ret nz
        ld a,(0)
        cp 0C3h
        ret nz
        ld sp,installer_stack_end
        ld hl,(BDOS+1)
        ld de,TARGET_LDSYS
        or a
        sbc hl,de
        jr nz,check_dos
        ld hl,installed_id
        ld de,signature
        ld b,signature_end-signature
        call bytes_equal
        jp nz,unsupported
#if TARGET_WBOOT_PATCH > 0
        ld hl,(TARGET_WBOOT_SP+1)
        ld de,TARGET_LDSYS
        or a
        sbc hl,de
        jp nz,unsupported
#endif
        ld a,1
        ld (already_installed),a
        jr parse_arguments

check_dos:
        ld hl,(0001h)
        ld de,TARGET_WBOOT_ENTRY
        or a
        sbc hl,de
        jp nz,unsupported
        ld hl,(BDOS+1)
        ld de,TARGET_BDOS_ENTRY
        or a
        sbc hl,de
        jp nz,unsupported
        ld hl,TARGET_BDOS_ENTRY
        ld de,dos_bdos_entry
        ld b,3
        call bytes_equal
        jp nz,unsupported
#if exists TARGET_BDOS_BANK_ENTRY
        ld hl,TARGET_BDOS_BANK_ENTRY
        ld de,dos_bdos_bank_entry
        ld b,5
        call bytes_equal
        jp nz,unsupported
#endif
        ld hl,TARGET_WBOOT_ENTRY
        ld de,dos_wboot_entry
        ld b,3
        call bytes_equal
        jp nz,unsupported
        ld hl,TARGET_WBOOT_SP
        ld de,dos_wboot_start
        ld b,6
        call bytes_equal
        jp nz,unsupported
        ld hl,TARGET_BPB2DPB
        ld de,dos_bpb_entry
        ld b,3
        call bytes_equal
        jp nz,unsupported
        ld c,06Fh
        call BDOS
        ld a,l
        cp TARGET_DOS_MACHINE
        jp nz,unsupported
        ld hl,TARGET_DOS_VERSION
        or a
        sbc hl,de
        jp nz,unsupported

parse_arguments:
        ; Use the COM tail, bounded by its length byte, not the default FCBs.
        ld hl,0080h
        ld a,(hl)
        cp 128
        jp nc,usage
        inc hl
        ld c,a
        ld b,0
        add hl,bc
        ld (hl),0
        ld hl,0081h
        call skip_spaces
        or a
        jp z,check_slot
        sub '0'
        cp 4
        jp nc,usage
        ld (unit),a
        inc hl
        ld a,(hl)
        or a
        jp z,check_slot
        cp ' '
        jp nz,usage
        call skip_spaces
        cp '0'
        jr c,parse_drive
        cp '9'+1
        jr nc,parse_drive

        ld b,0
offset_digit:
        sub '0'
        ld c,a
        ld a,b
        add a,a
        jp c,usage
        add a,a
        jp c,usage
        add a,b
        jp c,usage
        add a,a
        jp c,usage
        add a,c
        jp c,usage
        ld b,a
        inc hl
        ld a,(hl)
        cp '0'
        jr c,offset_done
        cp '9'+1
        jr c,offset_digit
offset_done:
        ld a,b
        ld (offset_index),a
        ld a,(hl)
        or a
        jp z,check_slot
        cp ' '
        jp nz,usage
        call skip_spaces

parse_drive:
        or a
        jp z,check_slot
        cp '/'
        jr z,parse_write
        and 0DFh
        sub 'A'
        cp 8
        jp nc,usage
        ld (drive),a
        inc hl
        ld a,(hl)
        cp ':'
        jr nz,after_drive
        inc hl
        ld a,(hl)
after_drive:
        or a
        jr z,check_slot
        cp ' '
        jp nz,usage
        call skip_spaces
        or a
        jr z,check_slot
parse_write:
        cp '/'
        jp nz,usage
        inc hl
        ld a,(hl)
        and 0DFh
        cp 'R'
        jr z,parse_read_only
        cp 'W'
        jp nz,usage
        inc hl
        call skip_spaces
        or a
        jp nz,usage
        inc a
        ld (write_enabled),a
        jr check_slot

parse_read_only:
        inc hl
        call skip_spaces
        or a
        jp nz,usage
        xor a
        ld (write_enabled),a

check_slot:
        ld a,(drive)
        ld e,a
        ; GETDPB returns IX for an empty slot too, with carry set.
        ld c,01Fh
        call BDOS
        push ix
        pop hl
        ld a,(drive)
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,high TARGET_DPB
        or a
        sbc hl,de
        jp nz,unsupported
        ld (slot),de
        ld a,(already_installed)
        or a
        jr z,require_empty
        ld l,(ix+2)
        ld h,(ix+3)
        ld de,hdd_read
        or a
        sbc hl,de
        jr z,slot_ready
require_empty:
        ld hl,(slot)
        ld b,32
check_empty:
        ld a,(hl)
        or a
        jp nz,slot_used
        inc hl
        djnz check_empty
slot_ready:
        ld c,05Fh
        call BDOS
        ld a,(already_installed)
        or a
        jr nz,probe_disk

        ; Copy once. Existing drive callbacks reload their saved configuration.
        ld hl,0100h+TARGET_PROGSZ
        ld de,TARGET_LDSYS
        ld bc,mount_configs-TARGET_LDSYS
        ldir
probe_disk:
        ld a,(unit)
        call sasi_set_drive
        call read_offset_header
        jp c,io_error
        call parse_bpb
        jp nc,have_volume
        ld a,(offset_index)
        or a
        jp nz,try_legacy

        ; Disk images with an MBR use 512-byte units in the partition table.
        ld hl,sector+510
        ld de,signature_boot
        ld b,2
        call bytes_equal
        jr nz,try_wrapped
        ld a,(sector+01C2h)
        or a
        jr z,try_wrapped
        cp 0EEh                     ; protective GPT
        jr z,try_wrapped
        ld a,(sector+01C9h)
        or a
        jr nz,try_wrapped
        ld a,(sector+01C8h)
        cp TARGET_SASI_LIMIT_HI/2
        jr nc,try_wrapped
        ld hl,(sector+01C6h)
        add hl,hl
        rla
        ld (candidate_start),hl
        ld (candidate_start+2),a
        or h
        or l
        jr z,try_wrapped
        ld a,(sector+01CDh)
        or a
        jr nz,try_wrapped
        ld a,(sector+01CCh)
        cp TARGET_SASI_LIMIT_HI/2+1
        jr nc,try_wrapped
        ld hl,(sector+01CAh)
        add hl,hl
        rla
        ld (partition_size+2),a
        ld (partition_size),hl
        or h
        or l
        jr z,try_wrapped
        call probe_volume
        jp nc,have_volume

try_wrapped:
        ; X1 probes these additional 512-byte-aligned header offsets.
        xor a
        ld (candidate_start+2),a
        ld (partition_size+2),a
        ld hl,0
        ld (partition_size),hl
        ld hl,wrapped_offsets
try_next_offset:
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        jp z,try_legacy
        ld (candidate_start),de
        push hl
        call probe_volume
        pop hl
        jr c,try_next_offset
        jr have_volume

try_legacy:
        ; Accept the original X1 layout after checking its FAT and extent.
        call read_offset_header
        jp c,io_error
        ld a,(sector)
        cp 0EBh
        jp z,bad_bpb
        cp 0E9h
        jp z,bad_bpb
        ld hl,legacy_dpb
        ld de,dpb
        ld bc,32
        ldir
        ld hl,4096
        ld (volume_size),hl
        xor a
        ld (volume_size+2),a
        ld hl,2
        ld (fat_primary),hl
        ld a,2
        ld (sector_blocks),a
        ld hl,8
        ld (fat_length),hl
        ld a,1
        ld (fat_copies),a
        ld a,0F8h
        ld (expected_media),a
        ld a,1
        ld (legacy_active),a

have_volume:
        ld hl,(candidate_start)
        ld (volume_base),hl
        ld a,(candidate_start+2)
        ld (volume_base+2),a
        ld de,(fat_primary)
        call check_fat
        jp c,io_error
        jp nz,bad_bpb
        ld a,(fat_copies)
        cp 2
        jr nz,checked_fats
        ld hl,(fat_length)
        ld de,(fat_primary)
        add hl,de
        ex de,hl
        call check_fat
        jp c,io_error
        jp nz,bad_bpb
checked_fats:
        ld a,(legacy_active)
        or a
        jr z,publish_volume
        ld bc,0
        ld de,4095
        ld hl,sector
        ld a,08h
        call m2k_rw_sector
        jp c,io_error
publish_volume:
        ld a,(write_enabled)
        ld (resident_write_enabled),a
        ld a,(unit)
        ld (dpb_unit),a
        add a,'0'
        ld (dpb_name+3),a
        ld a,(drive)
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,mount_configs
        add hl,de
        ld (dpb_config),hl

        ; Publish the DPB and both pointers together with interrupts masked.
        ld a,i
        push af
        di
        ld hl,TARGET_LDSYS
#if TARGET_WBOOT_PATCH > 0
        ld (TARGET_WBOOT_SP+1),hl      ; LD SP,nn at the verified warm-boot entry
#endif
        ld (BDOS+1),hl              ; CALL 5 chain and new TPA limit
        ld a,0FFh
        ld (TARGET_CURRENT_DPB),a      ; reload the DOS DPB cache on the next request
        ld hl,resident_write_enabled
        ld de,(dpb_config)
        ld bc,config_end-resident_write_enabled
        ldir
        ld hl,dpb
        ld de,(slot)
        ld bc,32
        ldir
        pop af
        jp po,install_done
        ei
install_done:
        ld de,msg_ok
        ld a,(write_enabled)
        or a
        jp z,finish
        ld de,msg_write
        jp finish

read_offset_header:
        ; Each 2 MiB offset is 8192 physical blocks.
        ld a,(offset_index)
        ld b,a
        and 7
        rrca
        rrca
        rrca
        ld d,a
        ld e,0
        ld (candidate_start),de
        ld a,b
        srl a
        srl a
        srl a
        ld (candidate_start+2),a
        ld c,a
        jp read_header

; CDE = absolute 256-byte block. Read two blocks for BPBs/MBRs.
read_header:
        ld hl,sector
        ld b,c
        ld c,2
        ld a,08h
        jp m2k_rw_absolute

probe_volume:
        ld a,(candidate_start+2)
        ld c,a
        ld de,(candidate_start)
        call read_header
        ret c
        ; Fall through. A bad BPB carries no changes to the DOS DPB.

parse_bpb:
        ld a,(sector)
        cp 0E9h
        jr z,check_bps
        cp 0EBh
        jr z,check_short_jump
        cp 060h                      ; X68000 image
        jp nz,invalid_bpb
check_short_jump:
        ld a,(sector+2)
        cp 090h
        jp nz,invalid_bpb
check_bps:
        ld hl,(sector+11)
        ld a,l
        or a
        jp nz,invalid_bpb
        ld a,h
        cp 8
        jr nz,native_sector_size
        ; As in X1, represent a 2048-byte BPB using 1024-byte DOS sectors.
        call normalize_2048
        jp c,invalid_bpb
        ld a,4
native_sector_size:
        ld b,0
        cp 1
        jr z,save_sector_size
        inc b
        cp 2
        jr z,save_sector_size
        inc b
        cp 4
        jp nz,invalid_bpb
save_sector_size:
        ld (sector_blocks),a
        ld a,b
        ld (sector_shift),a
        ld a,(sector+13)
        or a
        jp z,invalid_bpb
        cp 129
        jp nc,invalid_bpb
        ld b,a
        dec a
        and b
        jp nz,invalid_bpb
        ld hl,(sector+14)
        ld a,h
        or a
        jp nz,invalid_bpb
        or l
        jp z,invalid_bpb
        ld (fat_primary),hl
        ld a,(sector+16)
        dec a
        cp 2
        jp nc,invalid_bpb
        inc a
        ld (fat_copies),a
        ld hl,(sector+22)
        ld de,1
        or a
        sbc hl,de
        jp c,invalid_bpb
        ld a,h
        or a
        jp nz,invalid_bpb
        inc hl
        ld (fat_length),hl
        ld a,(sector+21)
        cp 0F0h
        jp c,invalid_bpb
        ld (expected_media),a
        ld hl,(sector+17)
        ld a,(sector_shift)
        add a,3                      ; log2(sector bytes / directory entry bytes)
        ld b,a
root_shift:
        srl h
        rr l
        jp c,invalid_bpb
        djnz root_shift
        ld a,h
        or a
        jp nz,invalid_bpb
        or l
        jp z,invalid_bpb
        ; DE = first data sector (reserved + FATs + root).
        ld de,(fat_length)
        add hl,de
        ld a,(fat_copies)
        cp 2
        jr nz,one_fat
        add hl,de
one_fat:
        ld de,(fat_primary)
        add hl,de
        ex de,hl
        ld hl,(sector+19)
        ld a,h
        or l
        ld a,0
        jr nz,save_total
        ld a,(sector+35)
        or a
        jp nz,invalid_bpb
        ld hl,(sector+32)
        ld a,(sector+34)
save_total:
        ld (volume_size),hl
        ld (volume_size+2),a
        ; Compute the cluster count in A:HL and require valid FAT12/16 geometry.
        or a
        sbc hl,de
        sbc a,0
        jp c,invalid_bpb
        ld b,a
        ld a,(sector+13)
        ld c,a
        ld a,b
divide_clusters:
        srl c
        jr c,clusters_done
        srl a
        rr h
        rr l
        jr divide_clusters
clusters_done:
        or a
        jp nz,invalid_bpb
        or h
        or l
        jp z,invalid_bpb
        ld de,65525
        or a
        sbc hl,de
        jp nc,invalid_bpb
        add hl,de
        ld a,h
        cp 00Fh
        jr c,fat12_capacity
        jr nz,fat16_capacity
        ld a,l
        cp 0F5h
        jr nc,fat16_capacity
fat12_capacity:
        inc hl
        inc hl
        ld d,h
        ld e,l
        inc de
        srl d
        rr e
        add hl,de                   ; ceil((clusters+2)*3/2) bytes
        ld a,8
        jr check_fat_size
fat16_capacity:
        inc hl
        inc hl                     ; FAT16 entries, 128 per 256-byte block
        ld a,7
check_fat_size:
        ld b,a
        ld a,(sector_shift)
        add a,b
        ld b,a
        dec hl
fat_size_loop:
        srl h
        rr l
        djnz fat_size_loop
        inc hl
        ld de,(fat_length)
        ex de,hl
        or a
        sbc hl,de
        jp c,invalid_bpb

validate_bounds:
        ld hl,(volume_size)
        ld a,(volume_size+2)
        ld b,a
        ld a,(sector_shift)
        ld c,a
        or a
        jr z,physical_size
physical_size_loop:
        add hl,hl
        rl b
        jp c,invalid_bpb
        dec c
        jr nz,physical_size_loop
physical_size:
        ld a,b
        cp TARGET_SASI_LIMIT_HI+1
        jp nc,invalid_bpb
        push bc
        push hl
        ld de,(partition_size)
        ld a,(partition_size+2)
        or d
        or e
        jr z,check_sasi_limit
        ex de,hl
        or a
        sbc hl,de
        ld a,(partition_size+2)
        sbc a,b
        jr c,bounds_error
check_sasi_limit:
        pop hl
        pop bc
        ld de,(candidate_start)
        add hl,de
        ld a,(candidate_start+2)
        adc a,b
        jr c,invalid_bpb
        cp TARGET_SASI_LIMIT_HI
        jr c,make_dpb
        jr nz,invalid_bpb
        ld a,h
        or l
        jr z,make_dpb
        jr invalid_bpb
bounds_error:
        pop hl
        pop bc
        jr invalid_bpb
make_dpb:
        ld iy,sector
        ld ix,dpb
        jp TARGET_BPB2DPB             ; shared LSX FAT12/16 geometry conversion
invalid_bpb:
        scf
        ret

normalize_2048:
        ld a,(sector+13)
        or a
        jr z,invalid_bpb
        cp 65
        jr nc,invalid_bpb
        add a,a
        ld (sector+13),a
        ld a,4
        ld (sector+12),a
        ld hl,(sector+14)
        add hl,hl
        ret c
        ld (sector+14),hl
        ld hl,(sector+22)
        add hl,hl
        ret c
        ld (sector+22),hl
        ld hl,(sector+19)
        ld a,h
        or l
        jr z,normalize_total32
        ld de,0
        ld (sector+19),de
        jr double_total
normalize_total32:
        ld hl,(sector+32)
        ld de,(sector+34)
double_total:
        add hl,hl
        rl e
        rl d
        ret c
        ld (sector+32),hl
        ld (sector+34),de
        or a
        ret

; Carry reports transport failure. NZ with carry clear reports a bad FAT header.
check_fat:
        ld bc,0
        ld hl,sector
        ld a,08h
        call m2k_rw_sector
        ret c
        ld a,(expected_media)
        ld hl,sector
        cp (hl)
        jr nz,fat_checked
        inc hl
        ld a,(hl)
        cp 0FFh
fat_checked:
        scf
        ccf
        ret

bytes_equal:
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz bytes_equal
        ret
skip_spaces:
        ld a,(hl)
        cp ' '
        ret nz
        inc hl
        jr skip_spaces

usage:
        ld de,msg_usage
        jr finish
unsupported:
        ld de,msg_dos
        jr finish
slot_used:
        ld de,msg_slot
        jr finish
io_error:
        ld de,msg_io
        jr finish
bad_bpb:
        ld de,msg_bpb
finish:
        ld c,9
        call BDOS
        jp 0

#if exists TARGET_BDOS_BANK_ENTRY
dos_bdos_entry:  db 0C3h
                 dw TARGET_BDOS_BANK_ENTRY
dos_bdos_bank_entry: db 0D3h,TARGET_BDOS_BANK_PORT,0C3h
                     dw TARGET_BDOS_IMPL
#else
dos_bdos_entry:  db 0C3h,low TARGET_BDOS_IMPL,high TARGET_BDOS_IMPL
#endif
dos_wboot_entry: db 0C3h
                 dw TARGET_WBOOT_IMPL
dos_wboot_start: db TARGET_WBOOT_CHECK0,TARGET_WBOOT_CHECK1
                 db TARGET_WBOOT_CHECK2,TARGET_WBOOT_CHECK3
                 db TARGET_WBOOT_CHECK4,TARGET_WBOOT_CHECK5
dos_bpb_entry:   db 0C3h,low TARGET_BPB2DPB_IMPL,high TARGET_BPB2DPB_IMPL
signature:       db "M2KHD03"
signature_end:
signature_boot:  db 055h,0AAh
wrapped_offsets: dw 2,098h,0120h,0202h,0
candidate_start: db 0,0,0
partition_size: db 0,0,0
expected_media:  db 0
dpb:             dw 0,hdd_read,hdd_write
                 db 0,0,0,0,0,0,0,0,0,0,0,0   ; offsets 06h–11h from BPB2DPB
                 db 9                        ; HDD, geometry validated once
dpb_unit:        db 0
                 dw 0                        ; 14h: data-cluster adjustment
dpb_config:      dw 0                        ; 16h: LD-hdd configuration pointer
                 dw 0,0                      ; 18h: unused, 1Ah: current directory
dpb_name:        db "HDD0"
legacy_dpb:      dw 8,hdd_read,hdd_write
                 db 0F8h,2
                 dw 2048
                 db 0,10,0,0,2,2
                 dw 10
                 db 9,0
                 dw 18,0,0,0
                 db "HDD0"
unit:            db 0
drive:           db 7
offset_index:    db 0
legacy_active:   db 0
sector_shift:    db 0
already_installed: db 0
write_enabled:   db 1
slot:            dw 0
#if exists TARGET_MZ700
msg_usage:       db "Usage: HDDM7 [0-3] [0-255] [drive] [/R|/W]",13,10,"$"
msg_dos:         db "Unsupported LSX-Dodgers MZ-700/1500 build.",13,10,"$"
#else
msg_usage:       db "Usage: HDDM2K [0-3] [0-255] [drive] [/R|/W]",13,10,"$"
msg_dos:         db "Unsupported LSX-Dodgers MZ-2000 build.",13,10,"$"
#endif
msg_slot:        db "Drive is already in use.",13,10,"$"
msg_io:          db "SASI read failed.",13,10,"$"
msg_bpb:         db "Unsupported FAT12/FAT16 BPB, partition or FAT header.",13,10,"$"
msg_ok:          db "SASI drive installed read-only.",13,10,"$"
msg_write:       db "SASI drive installed read/write.",13,10,"$"
installer_end:
        #if installer_end > 0100h+TARGET_PROGSZ
        #error "MZ-2000 installer overlaps the resident payload"
        #endif

        ORG TARGET_LDSYS,TARGET_PROGSZ
        jp TARGET_BDOS_ENTRY
installed_id:
        db "M2KHD03"
resident_write_enabled:
        db 0
volume_base: db 0,0,0
volume_size: db 0,0,0
fat_primary:   dw 0
fat_length:    dw 0
fat_copies:    db 0
sector_blocks: db 2
config_end:

; LSX disk callback: IX=DPB, CDE=logical LBA, B=count (0 means 256),
; HL=buffer. On success advance CDE/HL, preserving B. Carry reports errors.
hdd_write:
        ld a,0Ah
        jr hdd_io
hdd_read:
        ld a,08h
hdd_io:
        push af
        push bc
        push de
        push hl
        ld l,(ix+016h)
        ld h,(ix+017h)
        ld de,resident_write_enabled
        ld bc,config_end-resident_write_enabled
        ldir
        ld a,(ix+013h)
        call sasi_set_drive
        pop hl
        pop de
        pop bc
        pop af
        push af
        cp 0Ah
        jr nz,check_range
        ld a,(resident_write_enabled)
        or a
        jr nz,check_range
        pop af
        scf
        ret
check_range:
        push hl
        push de
        push bc
        ld h,0
        ld l,b
        ld a,b
        or a
        jr nz,check_count
        inc h
check_count:
        add hl,de
        ld a,c
        adc a,0
        jr c,range_error_restore
        ld b,a
        ld a,(volume_size+2)
        cp b
        jr c,range_error_restore
        jr nz,range_ok
        ld de,(volume_size)
        or a
        sbc hl,de
        jr z,range_ok
        jr nc,range_error_restore
range_ok:
        pop bc
        pop de
        pop hl
        pop af
        push bc
sector_loop:
        push bc
        push af
        call m2k_rw_sector
        jr c,callback_error
        pop af
        cp 0Ah
        jr nz,sector_done
        push af
        call mirror_fat
        jr c,callback_error
        pop af
sector_done:
        pop bc
        inc de
        push af
        ld a,d
        or e
        jr nz,lba_advanced
        inc c
lba_advanced:
        ld a,(sector_blocks)
        add a,h
        ld h,a
        pop af
        djnz sector_loop
        pop af                        ; saved BC: restore B, keep advanced C
        ld b,a
        or a
        ret
callback_error:
        pop af
        pop bc
        pop bc
        scf
        ret
range_error_restore:
        pop bc
        pop de
        pop hl
        pop af
        scf
        ret

; DOS flushes only the first FAT. Mirror this part of the volume on write.
mirror_fat:
        ld a,c
        or a
        ret nz
        ld a,(fat_copies)
        cp 2
        jr z,mirror_check
        or a
        ret
mirror_check:
        push hl
        ld h,d
        ld l,e
        ld bc,(fat_primary)
        or a
        sbc hl,bc
        jr c,mirror_skip
        ld bc,(fat_length)
        or a
        sbc hl,bc
        jr nc,mirror_skip
        pop hl
        push de
        ex de,hl
        add hl,bc
        ex de,hl
        ld c,0
        ld a,0Ah
        call m2k_rw_sector
        pop de
        ret
mirror_skip:
        pop hl
        or a
        ret

; A=command, CDE=volume-relative LBA, HL=buffer.
m2k_rw_sector:
        push bc
        push de
        push hl
        push af
        ex de,hl
        ld b,c
        ld a,(sector_blocks)
        ld c,a
lba_to_blocks:
        rrca
        jr c,add_volume_base
        add hl,hl
        rl b
        jr lba_to_blocks
add_volume_base:
        ld de,(volume_base)
        add hl,de
        ld a,(volume_base+2)
        adc a,b
        ld e,a
        jr setup_packet

; A=command, BDE=absolute 256-byte block, C=block count, HL=buffer.
m2k_rw_absolute:
        push bc
        push de
        push hl
        push af
        ex de,hl
        ld e,b
setup_packet:
        pop af
        push af
        call sasi_setup_rw6
        call m2k_send_command
        jr c,rw_done
        pop af
        pop hl
        push hl
        push af
        ld a,(B_SASI_CMD6_NOB)
        ld d,a
        ld e,0
        ld bc,SASI_PORT_DATA
        ld a,(B_SASI_CMD6)
        cp 08h
        jr nz,data_out
data_in:
        ld a,SASI_PH_DATA_IN
        call wait_phase
        jr c,abort_transfer
        in a,(c)
        ld (hl),a
        inc hl
        dec de
        ld a,d
        or e
        jr nz,data_in
        jr close_bus
data_out:
        ld a,SASI_PH_DATA_OUT
        call wait_phase
        jr c,abort_transfer
        ld a,(hl)
        out (c),a
        inc hl
        dec de
        ld a,d
        or e
        jr nz,data_out
close_bus:
        ld a,SASI_PH_STATUS
        call wait_phase
        jr c,abort_transfer
        in a,(c)
        push af
        ld a,SASI_PH_MSG
        call wait_phase
        jr c,abort_status
        in a,(c)
        ld e,a
        call wait_free
        jr c,abort_status
        pop af
        and 3                        ; SASI check condition / parity error
        or e
        jr z,rw_done
        scf
        jr rw_done
abort_status:
        pop af
abort_transfer:
        call reset_bus
rw_done:
        pop bc                       ; discard saved command without changing flags
        pop hl
        pop de
        pop bc
        ret

m2k_send_command:
        call wait_free
        ret c
        ld a,(B_SASI_ID)
        ld bc,SASI_PORT_DATA
        out (c),a
        ld a,020h
        call write_control
        ld a,SASI_BSY
        ld e,SASI_BSY
        call wait_status
        ld a,0                       ; preserve carry from selection wait
        call write_control
        ret c
        ld hl,B_SASI_CMD6
        ld bc,SASI_PORT_DATA
        ld d,6
command_loop:
        ld a,SASI_PH_CMD
        call wait_phase
        jr c,reset_bus
        ld a,(hl)
        out (c),a
        inc hl
        dec d
        jr nz,command_loop
        or a
        ret

wait_free:
        xor a
        push de
        ld e,SASI_BSY
        call wait_status
        pop de
        ret
wait_phase:
        push de
        or SASI_REQ
        ld e,SASI_PHASE_MASK         ; includes ACK, expected clear
        call wait_status
        pop de
        ret
wait_status:
        push bc
        push hl
        ld d,a
        ld b,4
        ld hl,0
poll_status:
        xor a                        ; IN A,(n) drives A on the upper address byte
        in a,(SASI_PORT_STATUS)
        and e
        cp d
        jr z,poll_done
        dec hl
        ld a,h
        or l
        jr nz,poll_status
        djnz poll_status
        scf
poll_done:
        pop hl
        pop bc
        ret
reset_bus:
        ld a,048h
        call write_control
        ld b,0
reset_delay:
        djnz reset_delay
        xor a
        call write_control
        scf
        ret
write_control:
        ld bc,SASI_PORT_CTRL
        out (c),a
        ret

        include "sasi_poll.asm"
mount_configs:
        ds 8*CONFIG_SIZE,0
endadr:
        #if config_end-resident_write_enabled > CONFIG_SIZE
        #error "MZ-2000 per-drive configuration exceeds its slot"
        #endif
        #if endadr > TARGET_BDOS_ENTRY
        #error "MZ-2000 resident payload exceeds its reservation"
        #endif

        ; Transient scratch area, past the input COM's resident payload.
sector              EQU 0100h+TARGET_PROGSZ+(mount_configs-TARGET_LDSYS)
installer_stack_end EQU sector+2048
