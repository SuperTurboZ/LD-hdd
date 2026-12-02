; LD-hdd target contract.
; Copy this file for a new machine and replace every placeholder with a
; value verified from that machine's DOS map/symbols and hardware manual.
; Do not guess DOS internal addresses.

; TARGET_<machine>       EQU 1
; TARGET_MZ1E30          EQU 1       ; only when the MZ-1E30 polling path is used
; TARGET_DOS_MACHINE     EQU ....h   ; L returned by BDOS function 6Fh
; TARGET_DOS_VERSION     EQU ....h   ; DE returned by BDOS function 6Fh
; TARGET_BDOS_ENTRY      EQU ....h
; TARGET_BDOS_BANK_ENTRY EQU ....h   ; optional BDOS bank-switch stub
; TARGET_BDOS_BANK_PORT  EQU ....h   ; OUT (n),A port used by that stub
; TARGET_BDOS_IMPL       EQU ....h
; TARGET_WBOOT_ENTRY     EQU ....h
; TARGET_WBOOT_IMPL      EQU ....h   ; JP target at TARGET_WBOOT_ENTRY
; TARGET_WBOOT_SP        EQU ....h
; TARGET_WBOOT_PATCH     EQU 0 or 1
; TARGET_WBOOT_CHECK0..5 EQU instruction bytes at TARGET_WBOOT_SP
; TARGET_FFLUSH          EQU ....h
; TARGET_DPB             EQU ....h
; TARGET_LDSYS           EQU ....h
; TARGET_PROGSZ          EQU ....h
; TARGET_CURRENT_DPB     EQU ....h
; TARGET_BPB2DPB         EQU ....h
; TARGET_BPB2DPB_IMPL    EQU ....h
; TARGET_SASI_LIMIT_HI   EQU ....h

; SASI hardware exports used by the common driver.
; SASI_PORT_DATA         EQU ....h
; SASI_PORT_STATUS       EQU ....h
; SASI_PORT_CTRL         EQU ....h
; SASI_BSY               EQU ....h
; SASI_REQ               EQU ....h
; SASI_ACK               EQU ....h
; SASI_PH_CMD            EQU ....h
; SASI_PH_DATA_IN        EQU ....h
; SASI_PH_DATA_OUT       EQU ....h
; SASI_PH_STATUS         EQU ....h
; SASI_PH_MSG            EQU ....h
; SASI_PHASE_MASK        EQU ....h
