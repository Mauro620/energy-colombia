-- RBAC 1/3: roles (grupos de permisos) y usuarios (login). Idempotente. Ejecutar como postgres (o rds_superuser en RDS) sobre energia_db:
--   docker compose exec -T -e PWD_USER_LECTURA=... -e PWD_USER_OPERADOR=... -e PWD_USER_DBA_ADMIN=... db \
--     psql -v ON_ERROR_STOP=1 -U postgres -d energia_db -f /sql/06_seguridad/061_roles_usuarios.sql
-- Las claves NO viven en el repo: se leen de variables de entorno. Si falta una, el usuario se crea sin clave (no puede iniciar sesion).
--
-- Modelo: el permiso se da al ROL (rol_*, NOLOGIN) y el USUARIO (user_*, LOGIN) solo es miembro. Cambiar un permiso es tocar un rol, no N usuarios.
--   rol_lectura    -> user_lectura     consulta el modelo y las vistas analiticas
--   rol_operador   -> user_operador    opera la carga: escribe datos, no cambia la estructura ni borra el modelo
--   rol_dba_admin  -> user_dba_admin   administra el esquema y monitorea; NO es superusuario
\set ON_ERROR_STOP on

DO $$
DECLARE r text;
BEGIN
  FOREACH r IN ARRAY ARRAY['rol_lectura', 'rol_operador', 'rol_dba_admin'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN EXECUTE format('CREATE ROLE %I NOLOGIN', r); END IF;
  END LOOP;
  FOREACH r IN ARRAY ARRAY['user_lectura', 'user_operador', 'user_dba_admin'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN EXECUTE format('CREATE ROLE %I LOGIN', r); END IF;
  END LOOP;
END $$;

-- Atributos explicitos (ninguno es superusuario, ni crea bases, ni crea roles). Se reaplican en cada corrida.
-- rol_dba_admin debe heredar: sin eso no recibe los permisos de pg_monitor ni pg_signal_backend
ALTER ROLE rol_lectura   NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT;
ALTER ROLE rol_operador  NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT;
ALTER ROLE rol_dba_admin NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT;
ALTER ROLE user_lectura   NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT CONNECTION LIMIT 10;
ALTER ROLE user_operador  NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT CONNECTION LIMIT 10;
ALTER ROLE user_dba_admin NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT CONNECTION LIMIT 5;

-- WITH INHERIT TRUE explicito (PostgreSQL 16): la opcion queda fijada en cada GRANT y no depende del atributo del rol al momento de otorgarlo
GRANT rol_lectura   TO user_lectura   WITH INHERIT TRUE;
GRANT rol_operador  TO user_operador  WITH INHERIT TRUE;
GRANT rol_dba_admin TO user_dba_admin WITH INHERIT TRUE;
-- DBA: ver estadisticas y sesiones de todos (pg_monitor) y cancelar sesiones ajenas (pg_signal_backend), sin ser superusuario
GRANT pg_monitor, pg_signal_backend TO rol_dba_admin WITH INHERIT TRUE;

\getenv pwd_lectura PWD_USER_LECTURA
\getenv pwd_operador PWD_USER_OPERADOR
\getenv pwd_dba PWD_USER_DBA_ADMIN
\if :{?pwd_lectura}
  ALTER ROLE user_lectura PASSWORD :'pwd_lectura';
\endif
\if :{?pwd_operador}
  ALTER ROLE user_operador PASSWORD :'pwd_operador';
\endif
\if :{?pwd_dba}
  ALTER ROLE user_dba_admin PASSWORD :'pwd_dba';
\endif
