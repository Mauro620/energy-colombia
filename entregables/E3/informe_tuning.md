# Entrega 3: tuning de consultas (antes y despues)

Base `energia_db` (PostgreSQL 16, local en Docker). Tamano: generacion horaria 2 695 786 filas (247 MB), generacion diaria 323 995 (27 MB), registros rechazados 624 541 (283 MB).
Metodo: `EXPLAIN (ANALYZE, BUFFERS)` de cada consulta, 3 corridas seguidas antes y 3 despues de crear los indices; se compara la **menor** (datos en memoria, sin efecto de cache fria).
Reproducir: `bash scripts/tuning_e3.sh` (quita los indices, mide, los crea, mide otra vez). SQL en `sql/08_tuning/` (`081` consultas, `082` indices, `083` revertir). Logs en `evidencias/E3/tuning_*.log`.

## Resultados

| Consulta | Antes (ms) | Despues (ms) | Mejora | Indice |
|---|---:|---:|---:|---|
| A. Rechazos de la planta `3RKP` buscando dentro del JSON | 90,3 | 0,4 | **226x** | GIN (jsonb_path_ops) |
| B. Q01: tecnologias con mas de 5 000 GWh | 618,7 | 428,3 | 1,4x | B-Tree que cubre (INCLUDE) |
| C. Q05: variacion mensual de la generacion | 552,6 | 444,3 | 1,2x | el mismo de B |
| D. 5 plantas con mas energia horaria en TX3 desde 2026-10-01 | 55,3 | 10,6 | **5,2x** | parcial + cubre |
| E. Control negativo: cruce DQ15 (pruebas de calidad Q4) | 476,6 | 527,3 | 0,9x | ninguno ayuda |
| F. Control negativo: total horario por mes | 945,7 | 917,0 | 1,0x | ninguno ayuda |

En la primera corrida, con cache fria, la consulta A tardaba 227 ms (lectura de 283 MB desde disco) y pasa a 1,4 ms.

## Indices creados (`sql/08_tuning/082_indices.sql`)

**A. GIN sobre `control.registro_rechazado.registro` (26 MB).** El JSON del registro rechazado guarda el dato original, y diagnosticar un rechazo exige buscar por contenido (`registro @> '{"codigoplanta": "3RKP"}'`). Un B-Tree no sirve para eso. Con GIN el plan pasa de `Parallel Seq Scan on registro_rechazado` (lee toda la tabla) a `Bitmap Index Scan on ix_registro_rechazado_registro_gin`.

**B y C. B-Tree que cubre `generacion_diaria_planta (fecha) INCLUDE (planta_id, programada_*, real_estimada_kwh)` (14 MB).** La vista `v_generacion_diaria_tecnologia` agrega las columnas de energia por fecha. El plan pasa de `Index Scan using ix_generacion_diaria_fecha` (va a la tabla por cada fila) a `Index Only Scan using ix_generacion_diaria_fecha_cubre` (no toca la tabla). La mejora es modesta (1,2x a 1,4x) porque el costo restante es, probablemente, agrupar 324 mil filas y buscar su planta y tecnologia que el indice no elimina (no se midio por separado).

**D. Indice parcial `generacion_horaria_planta (fecha_hora, planta_id) INCLUDE (energia_kwh) WHERE version_codigo = 'TX3'` (61 MB).** Solo indexa las horas de la version TX3 (65 % de la tabla). El plan pasa de `Bitmap Heap Scan` sobre la tabla a `Parallel Index Only Scan using ix_generacion_horaria_tx3_cubre`.

Todos se construyen con `CREATE INDEX IF NOT EXISTS`, y despues `VACUUM (ANALYZE)` actualiza el mapa de visibilidad, que necesita el index-only scan.

## Lo que se probo y no sirvio (controles negativos)

- **E. Cruce DQ15.** Un indice parcial por expresion `((registro->>'fila_origen')) WHERE regla = 'DQ15'` no cambio el plan ni el tiempo (730 ms contra 737 ms, en una prueba manual que no quedo en los logs): la consulta necesita cerca del 80 % de las filas de ambas tablas, y en ese caso recorrer todo es mas barato que ir por el indice.
- **F. Total horario por mes.** Un indice de cobertura sobre `fecha_hora` no se uso: el planificador sigue leyendo la tabla completa porque agrega las 2,7 millones de filas.

## Limitaciones

- Los tiempos son de una maquina local con la base completa en cache; en RDS los valores absolutos seran distintos. Los planes y las proporciones deberian mantenerse, pero **no se midio en RDS**.
- Costo de los indices: 101 MB de disco en total y escritura mas lenta en las tres tablas. La carga de `generacion_horaria_planta` (la mas grande) paga el indice parcial en cada insercion TX3.
- B y C no alcanzan una reduccion "sustancial". La opcion siguiente seria una vista materializada de la generacion diaria por tecnologia, que no se implemento.
