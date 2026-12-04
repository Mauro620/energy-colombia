-- Monitoreo 4/4: consultas lentas HISTORICAS con pg_stat_statements (las de 071 son solo las que corren ahora). Solo lectura.
-- pg_stat_statements guarda tiempo total y promedio por consulta. En RDS viene precargada; local requiere shared_preload_libraries.
-- Ademas, RDS registra en su log toda consulta de mas de 500 ms (log_min_duration_statement, ver infra/terraform/rds.tf) y Performance Insights las agrupa.
\pset null '(nulo)'
\pset format wrapped
\pset columns 170

SELECT EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_stat_statements') AS hay_pss \gset
\if :hay_pss
  /* Las 10 consultas que mas tiempo total consumen. total_exec_time en ms; mean = promedio por llamada. */
  \echo '=== Top 10 consultas por tiempo total (pg_stat_statements)'
  SELECT calls AS llamadas, round(total_exec_time::numeric, 1) AS total_ms, round(mean_exec_time::numeric, 2) AS promedio_ms, rows AS filas, left(query, 90) AS consulta
  FROM pg_stat_statements
  WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
  ORDER BY total_exec_time DESC
  LIMIT 10;
\else
  \echo 'pg_stat_statements no esta instalada en esta base. Para activarla: CREATE EXTENSION pg_stat_statements; (requiere shared_preload_libraries = pg_stat_statements).'
\endif
