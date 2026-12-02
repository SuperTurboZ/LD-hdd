#!/bin/sh
case "${1:-}" in
    "") target=hdd ;;
    m2k) target=hddm2k ;;
    m7) target=hddm7 ;;
    *) echo "Usage: $0 [m2k|m7]" >&2; exit 2 ;;
esac
cd "$(dirname "$0")" || exit 1
if [ -z "${AILZ80ASM:-}" ]; then
    AILZ80ASM=AILZ80ASM
    if [ -x ../../tool/AILZ80ASM ]; then AILZ80ASM=../../tool/AILZ80ASM; fi
    if [ -x ../../tool/AILZ80/AILZ80ASM ]; then AILZ80ASM=../../tool/AILZ80/AILZ80ASM; fi
fi
exec "$AILZ80ASM" -f -sym -lst -bin "$target.com" -i "$target.asm"
