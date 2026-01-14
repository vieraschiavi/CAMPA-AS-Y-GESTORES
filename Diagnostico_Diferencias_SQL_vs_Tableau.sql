/*
================================================================================
DIAGNÓSTICO: DIFERENCIAS SQL vs TABLEAU - COBRANZAS 2025
================================================================================
Diferencias detectadas:
┌──────────────┬────────────────┬────────────────┬─────────────┬────────┐
│ Métrica      │ SQL            │ Tableau        │ Diferencia  │ % Dif  │
├──────────────┼────────────────┼────────────────┼─────────────┼────────┤
│ Funcionario  │ 135,467        │ 134,521        │ +946        │ +0.70% │
│ Sistema      │ 29,635         │ 29,635         │ 0           │ EXACTO │
│ Contactados  │ 38,418         │ 32,999         │ +5,419      │ +16.4% │
│ MontoACobrar │ $2,504M        │ $2,499M        │ +$4.7M      │ +0.19% │
│ MontoCobrado │ $491M          │ $494M          │ -$2.7M      │ -0.56% │
└──────────────┴────────────────┴────────────────┴─────────────┴────────┘

Objetivo: Identificar la fuente de las diferencias
================================================================================
*/

USE Cash;
GO

PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 1: Verificar filtros de fecha en Funcionarios (GestionadosPorCampanaDiario)';
PRINT '================================================================================';

-- ============================================================================
-- 1. FUNCIONARIOS: Verificar por rangos de fecha
-- ============================================================================

-- 1.1 Total SIN filtro de fecha
SELECT
    'SIN_FILTRO_FECHA' AS Escenario,
    COUNT(*) AS Funcionario,
    SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica');

-- 1.2 Total con filtro 2025 completo
SELECT
    'FILTRO_2025' AS Escenario,
    COUNT(*) AS Funcionario,
    SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND YEAR(gpcd.fechaEmision) = 2025;

-- 1.3 Total con corte Tableau (< 2025-11-14)
SELECT
    'CORTE_TABLEAU_2025' AS Escenario,
    COUNT(*) AS Funcionario,
    SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND gpcd.fechaEmision >= '2025-01-01'
  AND gpcd.fechaEmision < '2025-11-14';


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 2: Desglose por MES 2025 - Funcionarios';
PRINT '================================================================================';

-- 2. Desglose mensual para identificar mes con diferencias
SELECT
    g.realizador AS Realizador,
    MONTH(gpcd.fechaEmision) AS Mes,
    DATENAME(MONTH, gpcd.fechaEmision) AS NombreMes,
    COUNT(*) AS Funcionario,
    SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados,
    MIN(gpcd.fechaEmision) AS FechaMin,
    MAX(gpcd.fechaEmision) AS FechaMax
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND YEAR(gpcd.fechaEmision) = 2025
GROUP BY g.realizador, MONTH(gpcd.fechaEmision), DATENAME(MONTH, gpcd.fechaEmision)
ORDER BY g.realizador, MONTH(gpcd.fechaEmision);


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 3: Verificar registros después del corte Tableau';
PRINT '================================================================================';

-- 3. Registros DESPUÉS del corte de Tableau (posible causa de +946)
SELECT
    'DESPUES_CORTE_TABLEAU' AS Escenario,
    g.realizador AS Realizador,
    COUNT(*) AS Funcionario_Extra,
    SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados_Extra,
    MIN(gpcd.fechaEmision) AS FechaMin,
    MAX(gpcd.fechaEmision) AS FechaMax
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND gpcd.fechaEmision >= '2025-11-14'
GROUP BY g.realizador;


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 4: Verificar MONTOS (DatosMonitorCobranza)';
PRINT '================================================================================';

-- 4.1 Montos SIN filtro de fecha
SELECT
    'SIN_FILTRO_FECHA' AS Escenario,
    Sucursal,
    SUM(MontoaCobrar) AS MontoACobrar,
    SUM(MontoCobrado) AS MontoCobrado,
    COUNT(DISTINCT FechaObservacion) AS DiasConDatos
FROM DatosMonitorCobranza WITH(NOLOCK)
WHERE Sucursal IN ('cobranza', 'juridica')
GROUP BY Sucursal;

-- 4.2 Montos con corte Tableau (<= 2025-09-29)
SELECT
    'CORTE_TABLEAU_MONTOS' AS Escenario,
    Sucursal,
    SUM(MontoaCobrar) AS MontoACobrar,
    SUM(MontoCobrado) AS MontoCobrado,
    COUNT(DISTINCT FechaObservacion) AS DiasConDatos
FROM DatosMonitorCobranza WITH(NOLOCK)
WHERE Sucursal IN ('cobranza', 'juridica')
  AND FechaObservacion <= '2025-09-29'
GROUP BY Sucursal;

-- 4.3 Montos DESPUÉS del corte Tableau
SELECT
    'DESPUES_CORTE_MONTOS' AS Escenario,
    Sucursal,
    SUM(MontoaCobrar) AS MontoACobrar_Extra,
    SUM(MontoCobrado) AS MontoCobrado_Extra,
    MIN(FechaObservacion) AS FechaMin,
    MAX(FechaObservacion) AS FechaMax
FROM DatosMonitorCobranza WITH(NOLOCK)
WHERE Sucursal IN ('cobranza', 'juridica')
  AND FechaObservacion > '2025-09-29'
GROUP BY Sucursal;


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 5: Desglose mensual MONTOS 2025';
PRINT '================================================================================';

SELECT
    Sucursal,
    MONTH(FechaObservacion) AS Mes,
    DATENAME(MONTH, FechaObservacion) AS NombreMes,
    SUM(MontoaCobrar) AS MontoACobrar,
    SUM(MontoCobrado) AS MontoCobrado,
    SUM(Carga) AS Carga,
    SUM(Gestionados) AS Gestionados
FROM DatosMonitorCobranza WITH(NOLOCK)
WHERE Sucursal IN ('cobranza', 'juridica')
  AND YEAR(FechaObservacion) = 2025
GROUP BY Sucursal, MONTH(FechaObservacion), DATENAME(MONTH, FechaObservacion)
ORDER BY Sucursal, MONTH(FechaObservacion);


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 6: Verificar CONTACTABILIDAD - Gran diferencia (+5,419)';
PRINT '================================================================================';

-- La diferencia de +5,419 en Contactados es significativa (16.4%)
-- Posibles causas: definición diferente de "contactabilidad"

-- 6.1 Verificar valores de contactabilidad
SELECT
    'VALORES_CONTACTABILIDAD' AS Diagnostico,
    gpcd.contactabilidad,
    COUNT(*) AS Cantidad
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND YEAR(gpcd.fechaEmision) = 2025
GROUP BY gpcd.contactabilidad
ORDER BY gpcd.contactabilidad;

-- 6.2 Contactados por Realizador
SELECT
    g.realizador AS Realizador,
    COUNT(*) AS TotalFuncionario,
    SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados,
    SUM(CASE WHEN gpcd.contactabilidad = 0 THEN 1 ELSE 0 END) AS NoContactados,
    SUM(CASE WHEN gpcd.contactabilidad IS NULL THEN 1 ELSE 0 END) AS ContactabilidadNULL,
    CAST(SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS PctContactabilidad
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND YEAR(gpcd.fechaEmision) = 2025
GROUP BY g.realizador;


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 7: Verificar posibles DUPLICADOS';
PRINT '================================================================================';

-- 7.1 Buscar duplicados en GestionadosPorCampanaDiario
SELECT
    'POSIBLES_DUPLICADOS_FUNCIONARIO' AS Diagnostico,
    COUNT(*) AS TotalRegistros,
    COUNT(DISTINCT CONCAT(gpcd.idGestion, '-', gpcd.fechaEmision)) AS RegistrosUnicos,
    COUNT(*) - COUNT(DISTINCT CONCAT(gpcd.idGestion, '-', gpcd.fechaEmision)) AS PosiblesDuplicados
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND YEAR(gpcd.fechaEmision) = 2025;


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 8: Verificar filtros adicionales que Tableau podría usar';
PRINT '================================================================================';

-- 8.1 Verificar si hay filtros por Sucursal en Gestiones
SELECT
    'VERIFICAR_SUCURSAL_GESTIONES' AS Diagnostico,
    gr.idSucursal,
    COUNT(*) AS Cantidad
FROM GestionResultado gr WITH(NOLOCK)
INNER JOIN Gestion g ON gr.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gr.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND YEAR(gr.fechaEmision) = 2025
GROUP BY gr.idSucursal
ORDER BY COUNT(*) DESC;

-- 8.2 Verificar idUsuario en Sistema
SELECT
    'VERIFICAR_USUARIO_SISTEMA' AS Diagnostico,
    gr.idUsuario,
    COUNT(*) AS Cantidad
FROM GestionResultado gr WITH(NOLOCK)
INNER JOIN Gestion g ON gr.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gr.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND YEAR(gr.fechaEmision) = 2025
  AND gr.idSucursal != 81
GROUP BY gr.idUsuario
ORDER BY gr.idUsuario;


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 9: COMPARACIÓN EXACTA con parámetros Tableau';
PRINT '================================================================================';

-- Usar los cortes exactos que Tableau parece usar
DECLARE @FechaFinGestion DATE = '2025-11-14';
DECLARE @FechaFinMontos DATE = '2025-09-29';

SELECT 'COMPARACION_EXACTA_TABLEAU' AS Escenario;

-- Funcionarios con corte exacto
SELECT
    'Funcionarios_Corte_Tableau' AS Metrica,
    g.realizador AS Realizador,
    COUNT(*) AS Funcionario,
    SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
WHERE g.realizador IN ('Cobranza', 'Juridica')
  AND gpcd.fechaEmision >= '2025-01-01'
  AND gpcd.fechaEmision < @FechaFinGestion
GROUP BY g.realizador;

-- Montos con corte exacto
SELECT
    'Montos_Corte_Tableau' AS Metrica,
    Sucursal,
    SUM(MontoaCobrar) AS MontoACobrar,
    SUM(MontoCobrado) AS MontoCobrado
FROM DatosMonitorCobranza WITH(NOLOCK)
WHERE Sucursal IN ('cobranza', 'juridica')
  AND FechaObservacion >= '2025-01-01'
  AND FechaObservacion <= @FechaFinMontos
GROUP BY Sucursal;


PRINT '================================================================================';
PRINT 'DIAGNÓSTICO 10: RESUMEN EJECUTIVO';
PRINT '================================================================================';

-- Resumen consolidado
;WITH
Func_SinFiltro AS (
    SELECT
        COUNT(*) AS Funcionario,
        SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
    FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
    INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
),
Func_2025 AS (
    SELECT
        COUNT(*) AS Funcionario,
        SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
    FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
    INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
      AND YEAR(gpcd.fechaEmision) = 2025
),
Func_Corte AS (
    SELECT
        COUNT(*) AS Funcionario,
        SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
    FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
    INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
      AND gpcd.fechaEmision >= '2025-01-01'
      AND gpcd.fechaEmision < '2025-11-14'
),
Montos_SinFiltro AS (
    SELECT
        SUM(MontoaCobrar) AS MontoACobrar,
        SUM(MontoCobrado) AS MontoCobrado
    FROM DatosMonitorCobranza WITH(NOLOCK)
    WHERE Sucursal IN ('cobranza', 'juridica')
),
Montos_Corte AS (
    SELECT
        SUM(MontoaCobrar) AS MontoACobrar,
        SUM(MontoCobrado) AS MontoCobrado
    FROM DatosMonitorCobranza WITH(NOLOCK)
    WHERE Sucursal IN ('cobranza', 'juridica')
      AND FechaObservacion >= '2025-01-01'
      AND FechaObservacion <= '2025-09-29'
)

SELECT
    'FUNCIONARIOS' AS Metrica,
    'Sin Filtro' AS Escenario,
    (SELECT Funcionario FROM Func_SinFiltro) AS Valor,
    134521 AS Tableau,
    (SELECT Funcionario FROM Func_SinFiltro) - 134521 AS Diferencia
UNION ALL
SELECT
    'FUNCIONARIOS',
    '2025 Completo',
    (SELECT Funcionario FROM Func_2025),
    134521,
    (SELECT Funcionario FROM Func_2025) - 134521
UNION ALL
SELECT
    'FUNCIONARIOS',
    'Corte < 2025-11-14',
    (SELECT Funcionario FROM Func_Corte),
    134521,
    (SELECT Funcionario FROM Func_Corte) - 134521
UNION ALL
SELECT
    'CONTACTADOS',
    'Sin Filtro',
    (SELECT Contactados FROM Func_SinFiltro),
    32999,
    (SELECT Contactados FROM Func_SinFiltro) - 32999
UNION ALL
SELECT
    'CONTACTADOS',
    '2025 Completo',
    (SELECT Contactados FROM Func_2025),
    32999,
    (SELECT Contactados FROM Func_2025) - 32999
UNION ALL
SELECT
    'CONTACTADOS',
    'Corte < 2025-11-14',
    (SELECT Contactados FROM Func_Corte),
    32999,
    (SELECT Contactados FROM Func_Corte) - 32999
UNION ALL
SELECT
    'MONTO_A_COBRAR',
    'Sin Filtro',
    (SELECT MontoACobrar FROM Montos_SinFiltro),
    2499823706,
    (SELECT MontoACobrar FROM Montos_SinFiltro) - 2499823706
UNION ALL
SELECT
    'MONTO_A_COBRAR',
    'Corte <= 2025-09-29',
    (SELECT MontoACobrar FROM Montos_Corte),
    2499823706,
    (SELECT MontoACobrar FROM Montos_Corte) - 2499823706
UNION ALL
SELECT
    'MONTO_COBRADO',
    'Sin Filtro',
    (SELECT MontoCobrado FROM Montos_SinFiltro),
    494703097,
    (SELECT MontoCobrado FROM Montos_SinFiltro) - 494703097
UNION ALL
SELECT
    'MONTO_COBRADO',
    'Corte <= 2025-09-29',
    (SELECT MontoCobrado FROM Montos_Corte),
    494703097,
    (SELECT MontoCobrado FROM Montos_Corte) - 494703097;


PRINT '================================================================================';
PRINT 'FIN DEL DIAGNÓSTICO';
PRINT '================================================================================';
PRINT '';
PRINT 'PRÓXIMOS PASOS:';
PRINT '1. Ejecutar este script y comparar resultados';
PRINT '2. Identificar qué escenario coincide mejor con Tableau';
PRINT '3. Ajustar el script principal según los hallazgos';
PRINT '';
