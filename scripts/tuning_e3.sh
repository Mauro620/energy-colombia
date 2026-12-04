#!/usr/bin/env bash
# Mide el tuning de la Entrega 3: quita los indices, corre sql/08_tuning/081 (ANTES), crea los indices y vuelve a correr 081 (DESPUES).
# Guarda los logs en evidencias/E3/ e imprime la tabla comparativa (menor de 3 corridas por consulta). Requiere energia_db cargada (make e1).
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env ] && set -a && . ./.env && set +a
export UID_GID="$(id -u):$(id -g)"
: "${POSTGRES_USER:?defina POSTGRES_USER}"
T=$(date +%Y%m%d_%H%M%S); mkdir -p evidencias/E3
ANTES="evidencias/E3/tuning_antes_$T.log"; DESPUES="evidencias/E3/tuning_despues_$T.log"
psql_db() { docker compose exec -T db psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d energia_db "$@"; }

psql_db -f /sql/08_tuning/083_revertir.sql >/dev/null
psql_db -c "VACUUM (ANALYZE) control.registro_rechazado, energia.generacion_diaria_planta, energia.generacion_horaria_planta" >/dev/null
psql_db -f /sql/08_tuning/081_consultas_explain.sql > "$ANTES" 2>&1
psql_db -f /sql/08_tuning/082_indices.sql 2>&1 | tee "evidencias/E3/tuning_indices_$T.log"
psql_db -f /sql/08_tuning/081_consultas_explain.sql > "$DESPUES" 2>&1

minimos() { awk '/^=== /{h=$0} /Execution Time:/{t=$3+0; if(!(h in m)||t<m[h])m[h]=t; if(!(h in o)){o[h]=++n}} END{for(h in m) printf "%d\t%s\t%.1f\n", o[h], h, m[h]}' "$1" | sort -n | cut -f2-; }
paste <(minimos "$ANTES") <(minimos "$DESPUES" | cut -f2) | awk -F'\t' 'BEGIN{printf "%-50s %12s %12s %8s\n","consulta","antes_ms","despues_ms","veces"} {printf "%-50s %12.1f %12.1f %7.1fx\n", substr($1,5), $2, $3, $2/$3}'
