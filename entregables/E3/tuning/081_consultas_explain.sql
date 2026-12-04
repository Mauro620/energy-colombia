-- Tuning 1/3: consultas a medir con EXPLAIN (ANALYZE, BUFFERS). Se ejecuta DOS veces, antes y despues de 082_indices.sql, y se comparan los tiempos.
-- Cada consulta corre 3 veces seguidas: la primera calienta la cache y se compara el MENOR de las tres (tiempo con datos en memoria).
-- Las consultas A a D son las candidatas a mejorar (las B y C son Q01 y Q05 de sql/04_consultas). E y F son controles
-- negativos: tambien se probaron y el indice NO ayuda; quedan para mostrar que no todo cuello de botella se arregla con un indice.
-- Salida: ejecutar con scripts/tuning_e3.sh, que guarda los logs en evidencias/E3/ y arma la tabla comparativa.
\set ON_ERROR_STOP on

/* A. Por que se rechazaron los registros de la planta 3RKP? Busca dentro del JSON del registro rechazado (624 mil filas, 283 MB).
      Sin indice: lectura completa de la tabla. Mejora: indice GIN sobre el jsonb (operador @>). */
\echo '=== A rechazos por valor dentro del JSON'
PREPARE q_a AS SELECT regla, count(*) FROM control.registro_rechazado WHERE registro @> '{"codigoplanta": "3RKP"}' GROUP BY regla;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_a;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_a;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_a;

/* B. Q01: tecnologias con mas de 5 000 GWh reales. Lee los 324 mil dias de generacion diaria a traves de la vista.
      Mejora: indice B-Tree que "cubre" la consulta (INCLUDE): se resuelve leyendo solo el indice, sin ir a la tabla. */
\echo '=== B Q01 tecnologias con mas de 5000 GWh'
PREPARE q_b AS SELECT tecnologia, round(sum(real_estimada_kwh) / 1e6, 1) AS real_gwh FROM analitica.v_generacion_diaria_tecnologia
  GROUP BY tecnologia HAVING sum(real_estimada_kwh) / 1e6 > 5000 ORDER BY real_gwh DESC;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_b;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_b;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_b;

/* C. Q05: variacion mensual de la generacion total (misma vista y mismo indice que B). */
\echo '=== C Q05 variacion mensual'
PREPARE q_c AS WITH mensual AS (
  SELECT date_trunc('month', fecha)::date AS mes, sum(real_estimada_kwh) / 1e6 AS gwh FROM analitica.v_generacion_diaria_tecnologia GROUP BY 1)
  SELECT mes, round(gwh, 1), round(lag(gwh) OVER w, 1), round(100 * (gwh - lag(gwh) OVER w) / lag(gwh) OVER w, 1) FROM mensual WINDOW w AS (ORDER BY mes) ORDER BY mes DESC LIMIT 6;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_c;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_c;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_c;

/* D. Que 5 plantas generaron mas energia con la ultima version de liquidacion (TX3) desde el 2026-10-01? Tabla horaria de 2,7 millones de filas.
      Mejora: indice PARCIAL (solo filas TX3) y que cubre energia_kwh: es mas chico que uno completo y permite index-only scan. */
\echo '=== D horaria TX3 desde octubre'
PREPARE q_d AS SELECT p.codigo, count(*) AS horas, sum(h.energia_kwh) AS kwh FROM energia.generacion_horaria_planta h JOIN energia.planta p USING (planta_id)
  WHERE h.version_codigo = 'TX3' AND h.fecha_hora >= '2026-10-01' GROUP BY p.codigo ORDER BY kwh DESC LIMIT 5;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_d;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_d;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_d;

/* E. CONTROL NEGATIVO: observaciones perdidas por estacion sin cruce (052, Q4). Cruza casi toda la tabla contra casi todos los rechazos DQ15:
      un indice no reduce el trabajo porque se necesitan ~80 % de las filas. */
\echo '=== E control negativo: cruce DQ15 (052 Q4)'
PREPARE q_e AS SELECT count(*), count(*) FILTER (WHERE r.regla = 'DQ15') FROM staging.stg_observacion s
  LEFT JOIN control.registro_rechazado r ON r.regla = 'DQ15' AND r.registro->>'fila_origen' = s.fila_origen::text
   AND r.lote_id = (SELECT max(lote_id) FROM control.carga_lote WHERE fuente = 'ideam_observaciones' AND estado = 'ok');
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_e;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_e;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_e;

/* F. CONTROL NEGATIVO: suma de TODA la generacion horaria por mes. Agrega las 2,7 millones de filas: lectura completa inevitable. */
\echo '=== F control negativo: total horario por mes'
PREPARE q_f AS SELECT date_trunc('month', (fecha_hora AT TIME ZONE 'America/Bogota')::date)::date AS mes, sum(energia_kwh) FROM energia.generacion_horaria_planta GROUP BY 1;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_f;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_f;
EXPLAIN (ANALYZE, BUFFERS) EXECUTE q_f;
