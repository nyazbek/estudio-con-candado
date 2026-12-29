#!/bin/bash
# Compila y corre todos los grupos a la vez, con un Cold Turkey simulado. No toca el Cold Turkey real ni ~/.estudio.
cd "$(dirname "$0")/.." || exit 1
swift build 2>&1 | grep -E "error|warning: (var|unused|result)|Compiling|Build" | tail -5
[ "${PIPESTATUS[0]}" = 0 ] || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
declare -a P; mal=0
for g in candado ciclo fallas demoras emergencia; do .build/debug/Pruebas $g > "$T/$g" 2>&1 & P+=($!); done
for p in "${P[@]}"; do wait "$p" || mal=1; done
cat "$T"/*
[ $mal = 0 ] && echo "TODO BIEN" || { echo "HAY FALLAS"; exit 1; }
