-- Monitoreo 1/4: sesiones activas y consultas en curso con pg_stat_activity. Solo lectura.
-- Ejecutar como user_dba_admin (miembro de pg_monitor: ve las consultas de todos) o como postgres. Un usuario normal solo ve sus propias sesiones.
\pset null '(nulo)'
\pset format wrapped
\pset columns 170

/* Cuantas conexiones hay y en que estado esta cada una.
   state: active = ejecutando; idle = esperando orden; 'idle in transaction' = abrio transaccion y no la cierra (retiene locks y bloquea VACUUM). */
\echo '=== Conexiones por usuario y estado'
SELECT usename AS usuario, state AS estado, count(*) AS conexiones
FROM pg_stat_activity
WHERE datname = current_database()
GROUP BY usename, state
ORDER BY conexiones DESC;

/* Uso del limite de conexiones: si se acerca a max_connections, nadie mas puede conectarse. */
\echo '=== Conexiones usadas frente al maximo'
SELECT count(*) AS en_uso, current_setting('max_connections')::int AS maximo,
       round(100.0 * count(*) / current_setting('max_connections')::int, 1) AS pct_uso
FROM pg_stat_activity;

/* Consultas que llevan mas de 5 segundos ejecutandose AHORA (las lentas en vivo). now() - query_start es el tiempo transcurrido. */
\echo '=== Consultas activas de mas de 5 segundos'
SELECT pid, usename AS usuario, now() - query_start AS duracion, wait_event_type AS espera_tipo, wait_event AS espera, left(query, 80) AS consulta
FROM pg_stat_activity
WHERE state = 'active' AND pid <> pg_backend_pid() AND now() - query_start > interval '5 seconds'
ORDER BY duracion DESC;

/* Transacciones abiertas sin actividad: suelen ser olvidadas y retienen locks. */
\echo '=== Transacciones "idle in transaction" de mas de 1 minuto'
SELECT pid, usename AS usuario, now() - xact_start AS transaccion_abierta, now() - state_change AS inactiva, left(query, 80) AS ultima_consulta
FROM pg_stat_activity
WHERE state = 'idle in transaction' AND now() - state_change > interval '1 minute'
ORDER BY transaccion_abierta DESC;

/* Detalle de todas las sesiones de la base (excepto la propia). */
\echo '=== Sesiones de la base'
SELECT pid, usename AS usuario, application_name AS aplicacion, client_addr AS cliente, state AS estado, now() - backend_start AS conectada, left(query, 60) AS consulta
FROM pg_stat_activity
WHERE datname = current_database() AND pid <> pg_backend_pid()
ORDER BY backend_start;
