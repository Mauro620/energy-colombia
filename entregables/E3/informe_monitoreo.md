# Entrega 3: monitoreo y diagnostico

Scripts en `sql/07_monitoreo/` (solo lectura, se ejecutan como `user_dba_admin`, miembro de `pg_monitor`), `scripts/demo_bloqueo.sh` e `infra/aws/monitoreo.sh`. Evidencia en `evidencias/E3/`.

## 1. Motor PostgreSQL (base local, `monitoreo_local_*.log`)

| Script | Vista del sistema | Que responde |
|---|---|---|
| `071_sesiones.sql` | `pg_stat_activity` | Conexiones por usuario y estado, uso frente a `max_connections`, consultas activas de mas de 5 s, transacciones "idle in transaction" |
| `072_bloqueos.sql` | `pg_locks`, `pg_blocking_pids()` | Quien bloquea a quien, locks pendientes, locks concedidos por modo |
| `073_estadisticas_bd.sql` | `pg_stat_database`, `pg_stat_user_tables`, `pg_stat_user_indexes` | Tamano, commits/rollbacks, deadlocks, cache hit ratio, lecturas secuenciales vs por indice, filas muertas, indices sin uso |
| `074_consultas_lentas.sql` | `pg_stat_statements` | Top de consultas por tiempo total. Si la extension no existe, lo avisa |

**Hallazgos de la base local**
- Cache hit ratio **96,39 %**: aceptable, en el limite bajo para una base transaccional. Lo explican las cargas masivas.
- **121 archivos temporales (8,1 GB)**: las cargas de `staging` a `energia` agregan mas de lo que cabe en `work_mem`. Esperable en una carga por lotes, no en operacion diaria.
- 0 deadlocks, 5 rollbacks sobre 18 618 commits.
- `pg_stat_statements` **no esta cargada** en la base local (falta `shared_preload_libraries`), asi que las consultas lentas historicas se ven solo en RDS; en local solo las que estan corriendo (071).

## 2. Diagnostico de un bloqueo (`demo_bloqueo_*.log`)

`scripts/demo_bloqueo.sh` reproduce el caso: `user_operador` abre una transaccion y retiene una fila 25 s; otra sesion de `user_operador` intenta la misma fila y queda esperando. Desde `user_dba_admin`:
1. `072_bloqueos.sql` muestra la sesion bloqueada, la que la bloquea y sus consultas.
2. Se libera con `pg_terminate_backend(pid)` sobre la sesion bloqueadora (permitido por `pg_signal_backend`, no requiere superusuario).
3. La consulta final confirma 0 sesiones bloqueadas. Todo se revierte; no cambia datos.

Esta demo tambien prueba el RBAC: sin `pg_monitor` el DBA veria `<insufficient privilege>` en vez del texto de las consultas (error que aparecio y se corrigio en `061_roles_usuarios.sql`).

## 3. Instancia RDS (CloudWatch, `monitoreo_rds_*.log`)

`energia-db`: `db.t4g.micro`, PostgreSQL 16.13, 20 GB, Performance Insights activo. Ultimas 6 horas, periodo de 5 min:

| Metrica | Promedio | Maximo | Lectura |
|---|---:|---:|---|
| CPUUtilization (%) | 4,06 | 7,18 | Sin presion de CPU |
| CPUCreditBalance | 288 | 288 | Creditos de la instancia burstable intactos |
| DatabaseConnections | 0 | 0 | Sin clientes conectados en la ventana |
| FreeableMemory (MB) | 179 | 196 | **Poca**: la instancia tiene 1 GB |
| SwapUsage (MB) | 196,8 | 197,1 | **Usa swap de forma sostenida**: senal de falta de memoria |
| FreeStorageSpace (GB) | 14,55 | 14,55 | Quedan 14,5 de 20 GB |
| ReadIOPS / WriteIOPS | 0,19 / 2,39 | 6,4 / 10,4 | Muy bajo |
| ReadLatency / WriteLatency (ms) | 0,27 / 0,72 | 10 / 9,7 | Bien |

**Diagnostico:** la instancia esta holgada en CPU, disco e I/O, pero con memoria justa (1 GB con swap en uso). Para consultas pesadas como las del tuning conviene mas memoria o `work_mem` ajustado; no se cambio nada.

## 4. Motor PostgreSQL en RDS (`monitoreo_rds_20261204_182030.log`)

Mismos scripts 071 y 073 contra `energia-db` (como `energia_admin`, el usuario maestro de RDS).

| Dato | Valor | Lectura |
|---|---|---|
| Conexiones en uso / maximo | 9 / 79 (11,4 %) | Holgado |
| Tamano de `energia_db` | 2572 MB | Datos completos de E2 |
| Cache hit ratio | **80,16 %** | **Bajo** (local: 96,39 %). Con 1 GB de RAM no cabe el conjunto de trabajo; coincide con el swap en uso |
| Archivos temporales | 28 (236 MB) | Menos que local, mismo origen: cargas por lotes |
| Deadlocks / rollbacks | 0 / 5 | Sin problemas |
| Filas muertas notables | `generacion_diaria_planta` 18 766 | Autovacuum pendiente desde 2026-11-26 |
| Indices sin uso | `ix_generacion_horaria_fecha_hora` (18 MB), `ix_observacion_sensor_fecha`, `ix_planta_agente`, `ix_planta_tecnologia` | Candidatos a eliminar; no se tocaron |

`pg_stat_statements` no esta instalada en RDS: activarla requiere `shared_preload_libraries` en el grupo de parametros y reinicio; no se hizo.

## 5. Pendiente y limites
- Los indices de tuning (082) **no se crearon en RDS**: el tuning se midio solo en local.
- `FreeableMemory` y `SwapUsage` vienen de una ventana de 6 horas con la instancia casi en reposo; con carga real los valores cambiaran.
- Las capturas de la consola de CloudWatch y Performance Insights las debe tomar el equipo: el script solo trae las cifras.
- Para consultar RDS desde otra IP: `bash infra/aws/mi_ip.sh`, agregarla a `allowed_cidrs` en `terraform.tfvars` y `terraform apply`.
