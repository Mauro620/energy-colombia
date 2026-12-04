-- RBAC 2/3: GRANT/REVOKE por esquema, tabla, secuencia y funcion. Idempotente. Parte del principio de minimo privilegio:
-- primero se quita todo a PUBLIC y despues cada rol recibe solo lo que necesita.
--
--   Esquema      lectura          operador                                dba_admin
--   energia      SELECT           SELECT, INSERT, UPDATE (sin DELETE)     ALL
--   analitica    SELECT           SELECT                                  ALL
--   staging      -                SELECT, INSERT, UPDATE, DELETE, TRUNCATE  ALL
--   control      -                SELECT, INSERT, UPDATE + EXECUTE        ALL
-- Los objetos son de postgres: por eso el DBA tiene DML y CREATE, pero ALTER/DROP de tablas existentes sigue siendo de postgres.
\set ON_ERROR_STOP on

-- 1. Cerrar lo que PUBLIC (todos los roles) recibe por defecto
REVOKE ALL ON DATABASE energia_db FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA control FROM PUBLIC;
REVOKE EXECUTE ON ALL PROCEDURES IN SCHEMA control FROM PUBLIC;

-- 2. Conexion y esquema public (unaccent vive ahi: normalizar_texto lo necesita)
GRANT CONNECT ON DATABASE energia_db TO rol_lectura, rol_operador, rol_dba_admin;
GRANT USAGE ON SCHEMA public TO rol_lectura, rol_operador, rol_dba_admin;

-- 3. rol_lectura: solo leer el modelo y las vistas
GRANT USAGE ON SCHEMA energia, analitica TO rol_lectura;
GRANT SELECT ON ALL TABLES IN SCHEMA energia, analitica TO rol_lectura;

-- 4. rol_operador: carga y operacion diaria
GRANT USAGE ON SCHEMA energia, analitica, staging, control TO rol_operador;
GRANT SELECT ON ALL TABLES IN SCHEMA analitica TO rol_operador;
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA energia, control TO rol_operador;
GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE ON ALL TABLES IN SCHEMA staging TO rol_operador;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA energia, control TO rol_operador;  -- sin esto no puede insertar en tablas con ID autonumerico
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA control TO rol_operador;
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA control TO rol_operador;

-- 5. rol_dba_admin: administra los esquemas del proyecto
GRANT ALL ON SCHEMA energia, analitica, staging, control TO rol_dba_admin;
GRANT ALL ON ALL TABLES IN SCHEMA energia, analitica, staging, control TO rol_dba_admin;
GRANT ALL ON ALL SEQUENCES IN SCHEMA energia, control TO rol_dba_admin;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA control TO rol_dba_admin;
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA control TO rol_dba_admin;

-- 6. Objetos futuros: lo que cree postgres desde ahora hereda los mismos permisos
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA energia, analitica GRANT SELECT ON TABLES TO rol_lectura;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA analitica GRANT SELECT ON TABLES TO rol_operador;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA energia, control GRANT SELECT, INSERT, UPDATE ON TABLES TO rol_operador;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA staging GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE ON TABLES TO rol_operador;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA energia, control GRANT USAGE, SELECT ON SEQUENCES TO rol_operador;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA energia, analitica, staging, control GRANT ALL ON TABLES TO rol_dba_admin;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA energia, control GRANT ALL ON SEQUENCES TO rol_dba_admin;
