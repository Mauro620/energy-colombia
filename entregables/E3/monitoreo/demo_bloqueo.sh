#!/usr/bin/env bash
# Demo de bloqueo (locks) en la base local: user_operador abre una transaccion y retiene una fila, otro user_operador queda esperando,
# user_dba_admin lo diagnostica con sql/07_monitoreo/072 y libera con pg_terminate_backend. No deja cambios en los datos (todo se revierte).
# Requiere energia_db con los roles de sql/06_seguridad. Guarda evidencias/E3/demo_bloqueo_<fecha>.log
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env ] && set -a && . <(tr -d '\r' < .env) && set +a
export UID_GID="$(id -u):$(id -g)"
mkdir -p evidencias/E3
LOG="evidencias/E3/demo_bloqueo_$(date +%Y%m%d_%H%M%S).log"
exec > >(tee "$LOG") 2>&1

sql() { docker compose exec -T db psql -v ON_ERROR_STOP=1 -U "$1" -d energia_db "${@:2}"; }
FILA="UPDATE energia.tecnologia SET nombre = nombre WHERE tecnologia_id = (SELECT min(tecnologia_id) FROM energia.tecnologia)"

echo "# Demo de bloqueo $(date -Is)"
echo "== Sesion A (user_operador): abre transaccion y retiene la fila 25 s"
sql user_operador -c "BEGIN; $FILA; SELECT pg_sleep(25); ROLLBACK;" >/dev/null & PID_A=$!
sleep 2
echo "== Sesion B (user_operador): intenta la misma fila y queda esperando"
sql user_operador -c "BEGIN; $FILA; ROLLBACK;" >/dev/null & PID_B=$!
sleep 2

echo "== Sesion C (user_dba_admin): diagnostico con 072_bloqueos.sql"
sql user_dba_admin -f /sql/07_monitoreo/072_bloqueos.sql
echo "== Sesion C: libera terminando la sesion bloqueadora (la que no esta esperando)"
sql user_dba_admin -c "SELECT pg_terminate_backend(b.pid) AS terminada, b.usename AS usuario FROM pg_stat_activity a CROSS JOIN LATERAL unnest(pg_blocking_pids(a.pid)) AS x(pid) JOIN pg_stat_activity b ON b.pid = x.pid"
wait "$PID_A" 2>/dev/null || echo "(sesion A terminada, como se esperaba)"
wait "$PID_B"
echo "== Despues: sin bloqueos"
sql user_dba_admin -c "SELECT count(*) AS sesiones_bloqueadas FROM pg_stat_activity WHERE cardinality(pg_blocking_pids(pid)) > 0"
