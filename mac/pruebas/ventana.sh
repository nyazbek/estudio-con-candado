#!/bin/bash
# Abre la app de verdad con un Cold Turkey simulado, recorre las pantallas y deja las fotos en la carpeta indicada.
# Tapa el escritorio unos segundos y abre la Calculadora para probar la etapa 4. Con "corte" como segundo argumento
# prueba en cambio matar la app en plena sesión y retomarla con Estudio.app. Cada uno tarda cerca de un minuto.
cd "$(dirname "$0")/.." || exit 1
F=${1:-$(mktemp -d)}; H=$(mktemp -d); mkdir -p "$F" "$H/ct" "$H/vault"; trap 'rm -rf "$H"' EXIT
cp .build/debug/ColdTurkeyFalso "$H/ct/falso" || exit 1
echo "{\"ColdTurkey\":\"$H/ct/falso\",\"Vault\":\"$H/vault\",\"GraciaMin\":0.5,\"EsperaMin\":2,\"EmergenciaMin\":0.02}" > "$H/config.json"
export ESTUDIO_HOME=$H
[ "$2" = corte ] || { ESTUDIO_CAPTURAS=$F .build/debug/Estudio; echo "Fotos en $F"; exit; }

mkdir -p "$F/corte"; ESTUDIO_CORTAR=1 ESTUDIO_CAPTURAS=$F/corte .build/debug/Estudio
estado() { "$H/ct/falso" -status "$(plutil -extract bloque raw "$H/sesion.json")" | tail -1; }
ver() { [ "$2" ] && echo "  ok   $1" || echo "  MAL  $1"; }
ver "el candado sigue puesto sin la app" "$(estado | grep Enabled)"
ver "queda registrada para abrirse al iniciar sesión" "$(plutil -lint "$H/agentes/local.estudio.retomar.plist" | grep OK)"
rm "$H"/ct/on-*   # como si el candado se hubiera soltado
Estudio.app/Contents/MacOS/Estudio & P=$!
sleep 14
ver "al reabrir vuelve a poner el candado" "$(estado | grep Enabled)"
ver "y la sesión sigue contando" "$(plutil -extract transcurrido raw "$H/sesion.json" | awk '$1 > 5')"
kill $P; wait $P 2>/dev/null
"$H/emergencia/Abrir candado.command" < /dev/null > /dev/null 2>&1
ver "la salida de emergencia lo abre con la app cerrada" "$(estado | grep Disabled)"
