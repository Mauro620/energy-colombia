#!/usr/bin/env bash
# Arma entregables/E3/ desde el estado actual del repo: por area (seguridad, monitoreo, tuning) los .sql, los scripts que los ejecutan
# y el log MAS RECIENTE de cada evidencia. Los informes (informe_*.md) y README_E3.md se escriben a mano y no se tocan.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=entregables/E3
reciente() { ls -1t evidencias/E3/$1_*.log 2>/dev/null | head -1; }   # reciente <prefijo>: ultimo log o vacio

rm -rf "$OUT/seguridad" "$OUT/monitoreo" "$OUT/tuning"
mkdir -p "$OUT/seguridad" "$OUT/monitoreo" "$OUT/tuning"

cp sql/06_seguridad/*.sql "$OUT/seguridad/"
cp sql/07_monitoreo/*.sql scripts/demo_bloqueo.sh infra/aws/monitoreo.sh "$OUT/monitoreo/"
cp sql/08_tuning/*.sql scripts/tuning_e3.sh "$OUT/tuning/"

faltan=()
copiar() {  # copiar <prefijo del log> <carpeta destino>
  local f; f="$(reciente "$1")"
  if [ -n "$f" ]; then cp "$f" "$OUT/$2/"; else faltan+=("$1"); fi
}
copiar rbac seguridad
copiar monitoreo_local monitoreo; copiar monitoreo_rds monitoreo; copiar demo_bloqueo monitoreo
copiar tuning_antes tuning; copiar tuning_despues tuning; copiar tuning_indices tuning

echo "entregables/E3: $(find "$OUT" -type f | wc -l) archivos"
[ ${#faltan[@]} -eq 0 ] || { echo "sin evidencia (falta ejecutar): ${faltan[*]}"; exit 1; }
