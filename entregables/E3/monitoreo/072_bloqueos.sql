-- Monitoreo 2/4: bloqueos (locks) con pg_locks y pg_blocking_pids(). Solo lectura.
-- Un bloqueo normal dura milisegundos; el problema es una sesion que espera a otra durante segundos o minutos.
\pset null '(nulo)'

/* Quien bloquea a quien. pg_blocking_pids(pid) devuelve los procesos que impiden avanzar a la sesion "pid".
   Si esta consulta devuelve filas, hay sesiones esperando. Para liberar: terminar la sesion que bloquea (ver 075 / demo_bloqueo.sh). */
\echo '=== Sesiones bloqueadas y quien las bloquea'
SELECT espera.pid AS pid_bloqueada, espera.usename AS usuario_bloqueada, now() - espera.query_start AS espera_hace, left(espera.query, 40) AS consulta_bloqueada,
       bloquea.pid AS pid_bloqueadora, bloquea.usename AS usuario_bloqueadora, bloquea.state AS estado_bloqueadora, left(bloquea.query, 40) AS consulta_bloqueadora
FROM pg_stat_activity espera
CROSS JOIN LATERAL unnest(pg_blocking_pids(espera.pid)) AS b(pid)
JOIN pg_stat_activity bloquea ON bloquea.pid = b.pid
ORDER BY espera_hace DESC;

/* Locks que esperan (granted = false): las sesiones que quedaron en cola, con el recurso que piden. */
\echo '=== Locks pendientes'
SELECT l.pid, a.usename AS usuario, l.locktype AS tipo, l.mode AS modo, l.relation::regclass AS tabla, left(a.query, 40) AS consulta
FROM pg_locks l
JOIN pg_stat_activity a ON a.pid = l.pid
WHERE NOT l.granted
ORDER BY l.pid;

/* Resumen de locks sostenidos por tipo de lock y modo. ExclusiveLock/AccessExclusive en una tabla de datos es lo que bloquea lecturas. */
\echo '=== Locks concedidos por modo (esquemas del proyecto)'
SELECT l.mode AS modo, count(*) AS locks, count(DISTINCT l.pid) AS sesiones
FROM pg_locks l
JOIN pg_class c ON c.oid = l.relation
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE l.granted AND n.nspname IN ('energia', 'control', 'staging', 'analitica')
GROUP BY l.mode
ORDER BY locks DESC;
