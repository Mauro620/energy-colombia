# Entrega 3: seguridad (RBAC), monitoreo y tuning (energia_db)

Evidencia: scripts `.sql` de seguridad y administracion, informe "Antes y Despues" del tuning y logs de ejecucion. Informes: `informe_tuning.md`, `informe_monitoreo.md`.

| Carpeta | Contenido |
|---|---|
| `seguridad/` | `061` roles y usuarios, `062` GRANT/REVOKE, `063` pruebas por rol (28 casos) + `rbac_*.log` |
| `monitoreo/` | `071` sesiones, `072` bloqueos, `073` estadisticas, `074` consultas lentas; `demo_bloqueo.sh`, `monitoreo.sh` (RDS + CloudWatch) y sus logs |
| `tuning/` | `081` consultas con EXPLAIN ANALYZE, `082` indices, `083` revertir; `tuning_e3.sh` y los logs antes/despues |

## Como ejecutar (sobre `energia_db` ya cargada con `make e1`)

```bash
# Seguridad. Las claves van por variables de entorno (no estan en el repo)
docker compose exec -T -e PWD_USER_LECTURA=... -e PWD_USER_OPERADOR=... -e PWD_USER_DBA_ADMIN=... db \
  psql -v ON_ERROR_STOP=1 -U postgres -d energia_db -f /sql/06_seguridad/061_roles_usuarios.sql
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U postgres -d energia_db -f /sql/06_seguridad/062_permisos.sql
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U postgres -d energia_db -f /sql/06_seguridad/063_pruebas_rbac.sql

bash scripts/demo_bloqueo.sh     # bloqueo y su diagnostico (monitoreo local)
bash scripts/tuning_e3.sh        # mide antes, crea los indices, mide despues
bash infra/aws/monitoreo.sh 6    # CloudWatch + estadisticas del motor en RDS (ultimas 6 horas)
bash scripts/empaquetar_e3.sh    # arma esta carpeta
```

## Limitaciones
- Estadisticas del motor en RDS (`071`, `073`) recogidas el 2026-12-04 tras autorizar la IP del equipo con `terraform apply`; `074` no aplica (sin `pg_stat_statements` en RDS).
- El tuning se midio en la base local, no en RDS. Dos de las tres mejoras son grandes (226x y 5,2x); la tercera es modesta (1,2x a 1,4x).
- El DBA (`user_dba_admin`) no es superusuario ni dueno de las tablas: puede leer, escribir y crear, pero no hacer `DROP`/`ALTER` de tablas existentes.
