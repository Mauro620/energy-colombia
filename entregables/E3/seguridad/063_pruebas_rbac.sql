-- RBAC 3/3: reporte de lo configurado + bateria de pruebas por rol. No modifica datos: cada caso corre en una subtransaccion
-- que SIEMPRE se revierte. Ejecutar como postgres sobre energia_db:
--   docker compose exec -T db psql -v ON_ERROR_STOP=1 -U postgres -d energia_db -f /sql/06_seguridad/063_pruebas_rbac.sql
-- Cada caso se ejecuta como el usuario real (SET LOCAL ROLE user_*), asi se prueba la herencia usuario -> rol -> permiso.
-- Resultado: 'denegado' = PostgreSQL responde 42501 (insufficient_privilege). 'permitido' = pasa la verificacion de permisos
-- (la sentencia se escribe para no tocar filas: WHERE false / SELECT ... WHERE false, asi no se consumen secuencias).
\set ON_ERROR_STOP on
\pset null '(nulo)'

\echo '=== Roles y usuarios'
SELECT rolname AS rol, rolcanlogin AS login, rolsuper AS superusuario, rolcreatedb AS crea_bd, rolcreaterole AS crea_roles, rolconnlimit AS limite_conexiones
FROM pg_roles WHERE rolname ~ '^(rol|user)_(lectura|operador|dba_admin)$' ORDER BY rolname;

\echo '=== Membresias (usuario -> rol)'
SELECT u.rolname AS miembro, g.rolname AS rol
FROM pg_auth_members m JOIN pg_roles g ON g.oid = m.roleid JOIN pg_roles u ON u.oid = m.member
WHERE u.rolname ~ '^(rol|user)_(lectura|operador|dba_admin)$' ORDER BY u.rolname, g.rolname;

\echo '=== Permisos sobre tablas por rol y esquema'
SELECT grantee AS rol, table_schema AS esquema, string_agg(DISTINCT privilege_type, ', ' ORDER BY privilege_type) AS privilegios, count(DISTINCT table_name) AS tablas
FROM information_schema.role_table_grants
WHERE grantee IN ('rol_lectura', 'rol_operador', 'rol_dba_admin') AND table_schema IN ('energia', 'analitica', 'staging', 'control')
GROUP BY grantee, table_schema ORDER BY grantee, table_schema;

CREATE TEMP TABLE resultados (n serial, usuario text, caso text, esperado text, obtenido text, ok boolean);

CREATE FUNCTION pg_temp.probar(p_usuario text, p_caso text, p_esperado text, p_sql text) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE v_obtenido text;
BEGIN
  BEGIN
    EXECUTE format('SET LOCAL ROLE %I', p_usuario);
    EXECUTE p_sql;
    v_obtenido := 'permitido';
    RAISE EXCEPTION 'rollback de la prueba' USING ERRCODE = 'RB001';
  EXCEPTION
    WHEN SQLSTATE 'RB001' THEN NULL;
    WHEN insufficient_privilege THEN v_obtenido := 'denegado';
    WHEN OTHERS THEN v_obtenido := 'permitido';   -- fallo por datos o reglas (NOT NULL, FK...) = el permiso si paso
  END;
  INSERT INTO resultados (usuario, caso, esperado, obtenido, ok) VALUES (p_usuario, p_caso, p_esperado, v_obtenido, v_obtenido = p_esperado);
  RAISE NOTICE '% | % | esperado % obtenido % -> %', p_usuario, p_caso, p_esperado, v_obtenido, CASE WHEN v_obtenido = p_esperado THEN 'PASS' ELSE 'FAIL' END;
END $$;

\echo '=== user_lectura'
\o /dev/null
SELECT pg_temp.probar('user_lectura', 'SELECT energia.planta', 'permitido', 'SELECT 1 FROM energia.planta LIMIT 0');
SELECT pg_temp.probar('user_lectura', 'SELECT vista analitica', 'permitido', 'SELECT 1 FROM analitica.v_generacion_diaria_tecnologia LIMIT 0');
SELECT pg_temp.probar('user_lectura', 'SELECT staging', 'denegado', 'SELECT 1 FROM staging.stg_estacion LIMIT 0');
SELECT pg_temp.probar('user_lectura', 'SELECT control (cuarentena)', 'denegado', 'SELECT 1 FROM control.registro_rechazado LIMIT 0');
SELECT pg_temp.probar('user_lectura', 'INSERT energia', 'denegado', 'INSERT INTO energia.tecnologia (nombre) SELECT ''x'' WHERE false');
SELECT pg_temp.probar('user_lectura', 'UPDATE energia', 'denegado', 'UPDATE energia.planta SET nombre = nombre WHERE false');
SELECT pg_temp.probar('user_lectura', 'DELETE energia', 'denegado', 'DELETE FROM energia.planta WHERE false');
SELECT pg_temp.probar('user_lectura', 'TRUNCATE energia', 'denegado', 'TRUNCATE energia.observacion');
SELECT pg_temp.probar('user_lectura', 'CREATE TABLE en energia', 'denegado', 'CREATE TABLE energia.t_prueba (x int)');
SELECT pg_temp.probar('user_lectura', 'monitoreo del servidor (pg_monitor)', 'denegado', 'SELECT 1 FROM pg_ls_waldir() LIMIT 0');

\o
\echo '=== user_operador'
\o /dev/null
SELECT pg_temp.probar('user_operador', 'SELECT energia.planta', 'permitido', 'SELECT 1 FROM energia.planta LIMIT 0');
SELECT pg_temp.probar('user_operador', 'INSERT energia', 'permitido', 'INSERT INTO energia.tecnologia (nombre) SELECT ''x'' WHERE false');
SELECT pg_temp.probar('user_operador', 'UPDATE energia', 'permitido', 'UPDATE energia.planta SET nombre = nombre WHERE false');
SELECT pg_temp.probar('user_operador', 'DELETE energia', 'denegado', 'DELETE FROM energia.planta WHERE false');
SELECT pg_temp.probar('user_operador', 'TRUNCATE energia', 'denegado', 'TRUNCATE energia.observacion');
SELECT pg_temp.probar('user_operador', 'TRUNCATE staging', 'permitido', 'TRUNCATE staging.stg_estacion');
SELECT pg_temp.probar('user_operador', 'INSERT control.carga_lote', 'permitido', 'INSERT INTO control.carga_lote (fuente) SELECT ''x'' WHERE false');
SELECT pg_temp.probar('user_operador', 'CREATE TABLE en energia', 'denegado', 'CREATE TABLE energia.t_prueba (x int)');
SELECT pg_temp.probar('user_operador', 'DROP TABLE energia', 'denegado', 'DROP TABLE energia.planta');
SELECT pg_temp.probar('user_operador', 'CREATE ROLE', 'denegado', 'CREATE ROLE rol_intruso');

\o
\echo '=== user_dba_admin'
\o /dev/null
SELECT pg_temp.probar('user_dba_admin', 'SELECT energia.planta', 'permitido', 'SELECT 1 FROM energia.planta LIMIT 0');
SELECT pg_temp.probar('user_dba_admin', 'DELETE energia', 'permitido', 'DELETE FROM energia.planta WHERE false');
SELECT pg_temp.probar('user_dba_admin', 'monitoreo del servidor (pg_monitor)', 'permitido', 'SELECT 1 FROM pg_ls_waldir() LIMIT 0');
SELECT pg_temp.probar('user_dba_admin', 'TRUNCATE staging', 'permitido', 'TRUNCATE staging.stg_estacion');
SELECT pg_temp.probar('user_dba_admin', 'CREATE TABLE en energia', 'permitido', 'CREATE TABLE energia.t_prueba (x int)');
SELECT pg_temp.probar('user_dba_admin', 'DROP TABLE de otro dueno', 'denegado', 'DROP TABLE energia.planta');
SELECT pg_temp.probar('user_dba_admin', 'CREATE ROLE', 'denegado', 'CREATE ROLE rol_intruso');
SELECT pg_temp.probar('user_dba_admin', 'ejecutar comandos del servidor (solo superusuario)', 'denegado', 'COPY (SELECT 1) TO PROGRAM ''true''');

\o
\echo '=== Resumen'
SELECT usuario, count(*) AS casos, count(*) FILTER (WHERE ok) AS pass, count(*) FILTER (WHERE NOT ok) AS fail FROM resultados GROUP BY usuario ORDER BY usuario;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM resultados WHERE NOT ok) THEN RAISE EXCEPTION 'RBAC: hay casos FAIL'; END IF;
  RAISE NOTICE 'RBAC: % casos, todos PASS', (SELECT count(*) FROM resultados);
END $$;
