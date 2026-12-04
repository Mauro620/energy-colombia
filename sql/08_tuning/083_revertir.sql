-- Tuning 3/3: deshace 082_indices.sql (vuelve al estado "antes"). Idempotente.
DROP INDEX IF EXISTS control.ix_registro_rechazado_registro_gin;
DROP INDEX IF EXISTS energia.ix_generacion_diaria_fecha_cubre;
DROP INDEX IF EXISTS energia.ix_generacion_horaria_tx3_cubre;
