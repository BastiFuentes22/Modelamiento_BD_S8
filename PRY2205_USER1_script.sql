/* ============================================================
   Script USER1 (dueño del esquema)
   - Sinónimos públicos (para que USER2 consulte con S_*)
   - Permisos SELECT para USER2
   - Vista VW_DETALLE_MULTAS (Caso 3.1)
   - Índices + plan de ejecución (Caso 3.2)

   Nota: El script ANEXO (CreaEsquemaPoblado) NO va aquí porque
   lo entrega el profesor. Yo solo dejo lo que trabajé.
   ============================================================ */

-- ------------------------------------------------------------
-- 0) Validación rápida (opcional)
-- ------------------------------------------------------------
-- SELECT COUNT(*) FROM LIBRO;

-- ------------------------------------------------------------
-- 1) Crear sinónimos públicos (re-ejecutable con OR REPLACE)
-- ------------------------------------------------------------
CREATE OR REPLACE PUBLIC SYNONYM S_LIBRO            FOR PRY2205_USER1.LIBRO;
CREATE OR REPLACE PUBLIC SYNONYM S_EJEMPLAR         FOR PRY2205_USER1.EJEMPLAR;
CREATE OR REPLACE PUBLIC SYNONYM S_PRESTAMO         FOR PRY2205_USER1.PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM S_ALUMNO           FOR PRY2205_USER1.ALUMNO;
CREATE OR REPLACE PUBLIC SYNONYM S_CARRERA          FOR PRY2205_USER1.CARRERA;
CREATE OR REPLACE PUBLIC SYNONYM S_REBAJA_MULTA     FOR PRY2205_USER1.REBAJA_MULTA;
CREATE OR REPLACE PUBLIC SYNONYM S_VALOR_MULTA_PRE  FOR PRY2205_USER1.VALOR_MULTA_PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM S_EMPLEADO         FOR PRY2205_USER1.EMPLEADO;

-- ------------------------------------------------------------
-- 2) Dar permisos de lectura a USER2 (para que consulte con sinónimos)
-- ------------------------------------------------------------
GRANT SELECT ON PRY2205_USER1.LIBRO                TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.EJEMPLAR             TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.PRESTAMO             TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.ALUMNO               TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.CARRERA              TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.REBAJA_MULTA         TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.VALOR_MULTA_PRESTAMO TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.EMPLEADO             TO PRY2205_USER2;

-- ------------------------------------------------------------
-- 3) Caso 3.1: Vista VW_DETALLE_MULTAS (re-ejecutable)
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW VW_DETALLE_MULTAS AS
SELECT
    p.prestamoid                                               AS prestamoid,
    INITCAP(a.nombre || ' ' || a.apaterno || ' ' || a.amaterno) AS alumno,
    c.descripcion                                              AS carrera,
    l.libroid                                                  AS libroid,
    l.nombre_libro                                             AS libro,
    l.precio                                                   AS precio_libro,
    p.fecha_termino                                            AS fecha_termino,
    p.fecha_entrega                                            AS fecha_entrega,
    (TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino))          AS dias_atraso,
    -- Multa base: 3% del precio por cada día de atraso
    ROUND(l.precio * 0.03 * (TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino))) AS multa_base,
    -- Rebaja según tabla de convenios (si no tiene convenio, queda 0)
    NVL(rm.porc_rebaja_multa, 0)                               AS porc_rebaja_multa,
    -- Multa final aplicando la rebaja
    ROUND(
      (l.precio * 0.03 * (TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino))) *
      (1 - (NVL(rm.porc_rebaja_multa,0)/100))
    )                                                         AS multa_final
FROM
    PRESTAMO p
    JOIN LIBRO l             ON l.libroid    = p.libroid
    JOIN ALUMNO a            ON a.alumnoid   = p.alumnoid
    JOIN CARRERA c           ON c.carreraid  = a.carreraid
    LEFT JOIN REBAJA_MULTA rm ON rm.carreraid = c.carreraid
WHERE
    p.fecha_entrega IS NOT NULL
    AND p.fecha_entrega > p.fecha_termino
    -- “Hace 2 años” como año completo: desde inicio del año (-24 meses) hasta inicio del año (-12 meses)
    AND p.fecha_termino >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -24)
    AND p.fecha_termino <  ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
ORDER BY
    p.fecha_entrega DESC;

-- Si el profesor quiere que USER2 también pueda consultar la vista:
GRANT SELECT ON VW_DETALLE_MULTAS TO PRY2205_USER2;

-- Prueba rápida (opcional)
-- SELECT * FROM VW_DETALLE_MULTAS;

-- ------------------------------------------------------------
-- 4) Caso 3.2: Índices + Plan de ejecución
-- ------------------------------------------------------------

-- Plan de ejecución (antes / después)
EXPLAIN PLAN FOR
SELECT * FROM VW_DETALLE_MULTAS;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- Índices en columnas usadas en filtros por fechas
-- (Los PK ya vienen indexados por defecto, por eso no los repito)
BEGIN
  EXECUTE IMMEDIATE 'DROP INDEX IDX_PRESTAMO_FTERM';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/
CREATE INDEX IDX_PRESTAMO_FTERM  ON PRESTAMO (FECHA_TERMINO);

BEGIN
  EXECUTE IMMEDIATE 'DROP INDEX IDX_PRESTAMO_FENTRE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/
CREATE INDEX IDX_PRESTAMO_FENTRE ON PRESTAMO (FECHA_ENTREGA);

-- Plan de ejecución nuevamente (para comparar)
EXPLAIN PLAN FOR
SELECT * FROM VW_DETALLE_MULTAS;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);
