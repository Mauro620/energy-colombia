-- Tuning 2/3: indices estrategicos. Idempotente (IF NOT EXISTS). Cada uno responde a una consulta medida en 081.
-- Se usa CREATE INDEX normal: bloquea escrituras mientras se construye (segundos aqui). En produccion, usar CREATE INDEX CONCURRENTLY.
-- Para revertir: 083_revertir.sql.
\set ON_ERROR_STOP on

-- A. GIN sobre el jsonb de los rechazos: acelera busquedas por contenido (registro @> '{"clave": "valor"}'). jsonb_path_ops: mas chico y rapido que el
--    operador por defecto, y solo soporta @> (suficiente aqui).
CREATE INDEX IF NOT EXISTS ix_registro_rechazado_registro_gin ON control.registro_rechazado USING gin (registro jsonb_path_ops);

-- B y C. B-Tree que cubre la vista v_generacion_diaria_tecnologia: filtra/agrupa por fecha y lleva dentro las columnas que se suman.
CREATE INDEX IF NOT EXISTS ix_generacion_diaria_fecha_cubre ON energia.generacion_diaria_planta (fecha)
  INCLUDE (planta_id, programada_despacho_kwh, programada_redespacho_kwh, real_estimada_kwh);

-- D. Parcial: solo las horas de la version TX3 (la mas reciente, 65 % de la tabla), por fecha y planta, con la energia incluida.
CREATE INDEX IF NOT EXISTS ix_generacion_horaria_tx3_cubre ON energia.generacion_horaria_planta (fecha_hora, planta_id)
  INCLUDE (energia_kwh) WHERE version_codigo = 'TX3';

-- Un index-only scan necesita el mapa de visibilidad al dia (VACUUM) y estadisticas frescas (ANALYZE)
VACUUM (ANALYZE) control.registro_rechazado;
VACUUM (ANALYZE) energia.generacion_diaria_planta;
VACUUM (ANALYZE) energia.generacion_horaria_planta;

SELECT indexrelid::regclass AS indice, pg_size_pretty(pg_relation_size(indexrelid)) AS tamano
FROM pg_index WHERE indexrelid::regclass::text IN ('control.ix_registro_rechazado_registro_gin', 'energia.ix_generacion_diaria_fecha_cubre', 'energia.ix_generacion_horaria_tx3_cubre');
