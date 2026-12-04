-- Monitoreo 3/4: salud general con pg_stat_database y pg_stat_user_*. Solo lectura. Los contadores son acumulados desde stats_reset.
\pset null '(nulo)'
\pset format wrapped
\pset columns 170

/* Resumen de la base: tamano, transacciones confirmadas y revertidas, deadlocks y archivos temporales (consultas que no cupieron en work_mem). */
\echo '=== pg_stat_database: resumen'
SELECT datname AS base, pg_size_pretty(pg_database_size(datname)) AS tamano, numbackends AS conexiones, xact_commit AS commits, xact_rollback AS rollbacks,
       deadlocks, temp_files AS archivos_temp, pg_size_pretty(temp_bytes) AS bytes_temp, stats_reset
FROM pg_stat_database
WHERE datname = current_database();

/* Cache hit ratio: porcentaje de bloques leidos desde memoria (shared_buffers) y no desde disco. Por debajo de ~95-99 % en una base OLTP indica poca memoria o consultas que leen de mas. */
\echo '=== Cache hit ratio'
SELECT datname AS base, blks_hit AS bloques_en_cache, blks_read AS bloques_de_disco,
       round(100.0 * blks_hit / nullif(blks_hit + blks_read, 0), 2) AS cache_hit_pct
FROM pg_stat_database
WHERE datname = current_database();

/* Tablas mas grandes y como se leen. seq_scan alto sobre una tabla grande = candidata a indice (ver sql/08_tuning).
   n_dead_tup alto = el autovacuum no da abasto. */
\echo '=== Tablas: tamano, lecturas secuenciales vs por indice, filas muertas'
SELECT schemaname AS esquema, relname AS tabla, pg_size_pretty(pg_total_relation_size(relid)) AS tamano, n_live_tup AS filas, seq_scan, idx_scan, n_dead_tup AS filas_muertas, last_autovacuum
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC
LIMIT 10;

/* Indices que nunca se han usado desde el ultimo reinicio de estadisticas: ocupan espacio y frenan las escrituras. Los PK/UNIQUE se omiten (sostienen reglas). */
\echo '=== Indices sin uso (candidatos a eliminar)'
SELECT s.schemaname AS esquema, s.relname AS tabla, s.indexrelname AS indice, pg_size_pretty(pg_relation_size(s.indexrelid)) AS tamano, s.idx_scan AS usos
FROM pg_stat_user_indexes s
JOIN pg_index i ON i.indexrelid = s.indexrelid
WHERE s.idx_scan = 0 AND NOT i.indisunique
ORDER BY pg_relation_size(s.indexrelid) DESC
LIMIT 10;
