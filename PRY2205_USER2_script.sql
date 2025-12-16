/* ============================================================
   Script USER2 (consultas / proceso)
   - Caso 2: SEQ_CONTROL_STOCK + tabla CONTROL_STOCK_LIBROS
   - Se usa SYSDATE para calcular "mes hace 24 meses"
   - Se filtra por empleados 190, 180, 150

   Nota: Se crea la tabla con CTAS (sin WITH).
   Para evitar el ORA-02287, el correlativo se llena después.
   ============================================================ */

-- ------------------------------------------------------------
-- 0) Limpieza (por si se ejecuta más de una vez)
-- ------------------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE CONTROL_STOCK_LIBROS CASCADE CONSTRAINTS';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE SEQ_CONTROL_STOCK';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

-- ------------------------------------------------------------
-- 1) Crear secuencia correlativa
-- ------------------------------------------------------------
CREATE SEQUENCE SEQ_CONTROL_STOCK
  START WITH 1
  INCREMENT BY 1
  NOCACHE;

-- ------------------------------------------------------------
-- 2) Crear tabla con CTAS (SIN NEXTVAL dentro, para que no falle)
-- ------------------------------------------------------------
CREATE TABLE CONTROL_STOCK_LIBROS AS
SELECT
    TO_CHAR(ADD_MONTHS(TRUNC(SYSDATE,'MM'), -24), 'MM-YYYY')          AS fecha_proceso,
    l.libroid                                                        AS libroid,
    l.nombre_libro                                                   AS libro,
    COUNT(e.ejemplarid)                                              AS total_ejemplares,
    -- ejemplares que tuvieron préstamo en el mes objetivo (empleados 190/180/150)
    SUM(CASE WHEN p.prestamoid IS NOT NULL THEN 1 ELSE 0 END)         AS total_ejemplares_prestamo,
    (COUNT(e.ejemplarid) - SUM(CASE WHEN p.prestamoid IS NOT NULL THEN 1 ELSE 0 END))
                                                                     AS total_ejemplares_disponibles,
    ROUND(
      (SUM(CASE WHEN p.prestamoid IS NOT NULL THEN 1 ELSE 0 END) / NULLIF(COUNT(e.ejemplarid),0)) * 100
    )                                                                AS porc_prestamo,
    CASE
      WHEN (COUNT(e.ejemplarid) - SUM(CASE WHEN p.prestamoid IS NOT NULL THEN 1 ELSE 0 END)) > 2 THEN 'S'
      ELSE 'N'
    END                                                              AS ind_stock_critico
FROM
    S_LIBRO l
    JOIN S_EJEMPLAR e ON e.libroid = l.libroid
    LEFT JOIN S_PRESTAMO p
      ON p.libroid = e.libroid
      AND p.ejemplarid = e.ejemplarid
      AND p.empleadoid IN (190,180,150)
      AND p.fecha_inicio >= ADD_MONTHS(TRUNC(SYSDATE,'MM'), -24)
      AND p.fecha_inicio <  ADD_MONTHS(ADD_MONTHS(TRUNC(SYSDATE,'MM'), -24), 1)
GROUP BY
    l.libroid, l.nombre_libro
ORDER BY
    l.libroid;

-- ------------------------------------------------------------
-- 3) Agregar correlativo y poblarlo con la secuencia
-- ------------------------------------------------------------
ALTER TABLE CONTROL_STOCK_LIBROS ADD (correlativo NUMBER);

UPDATE CONTROL_STOCK_LIBROS
SET correlativo = SEQ_CONTROL_STOCK.NEXTVAL;

COMMIT;

-- ------------------------------------------------------------
-- 4) Consultas de verificación (opcional)
-- ------------------------------------------------------------
-- Debiera darte 151 filas (1 por libro)
SELECT COUNT(*) AS filas
FROM CONTROL_STOCK_LIBROS;

SELECT correlativo, fecha_proceso, libroid, libro, ind_stock_critico
FROM CONTROL_STOCK_LIBROS
ORDER BY correlativo;
