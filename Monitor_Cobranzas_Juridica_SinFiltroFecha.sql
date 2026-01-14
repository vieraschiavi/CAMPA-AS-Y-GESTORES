/*
================================================================================
SCRIPT MAESTRO - MONITOR COBRANZAS Y JURIDICA (SIN FILTRO DE FECHA)
================================================================================
Incluye:
1. Sábana Campaña x Mes
2. Sábana Totales por Campaña
3. Sábana Totales por Mes
4. Vista Adaptada (replica MonitorCobranzasV)
5. Verificación contra Tableau

Basado en: [BI_Analisis].[dbo].[MonitorCobranzasV]
Adaptación: Reemplaza [cash-dwh-3].bi_analisis.MonitorCobranzas por tablas locales

MODIFICACIONES:
- Sin filtro de año (se incluyen todas las fechas disponibles)
- Sin filtro de realizador único (incluye Cobranza y Juridica)

FUENTES DE DATOS:
- GestionadosPorCampanaDiario: Funcionarios, Contactabilidad
- GestionResultado: Sistema (idUsuario=2)
- DatosMonitorCobranza: Montos ACobrar/Cobrado
- GestionesLlamadoFlujoCJV: Filtro campañas Cobranza
- PromesaPago: Efectividad de promesas
================================================================================
*/

USE Cash;
GO

PRINT '================================================================================';
PRINT 'SÁBANA 1: CAMPAÑA x MES (Detalle completo - Cobranza y Juridica)';
PRINT '================================================================================';

-- ============================================================================
-- SÁBANA 1: CAMPAÑA x MES
-- ============================================================================
;WITH
Funcionarios AS (
    SELECT
        g.descripcion AS Campaña,
        g.realizador AS Realizador,
        CONVERT(VARCHAR(7), gpcd.fechaEmision, 120) AS AñoMes,
        COUNT(*) AS Funcionario,
        SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
    FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
    INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
    GROUP BY g.descripcion, g.realizador, CONVERT(VARCHAR(7), gpcd.fechaEmision, 120)
),
Sistema AS (
    SELECT
        g.descripcion AS Campaña,
        g.realizador AS Realizador,
        CONVERT(VARCHAR(7), gr.fechaEmision, 120) AS AñoMes,
        COUNT(*) AS Sistema
    FROM GestionResultado gr WITH(NOLOCK)
    INNER JOIN Gestion g ON gr.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gr.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
      AND gr.idSucursal != 81 AND gr.idUsuario = 2
    GROUP BY g.descripcion, g.realizador, CONVERT(VARCHAR(7), gr.fechaEmision, 120)
),
Montos AS (
    SELECT
        Campaña,
        Sucursal AS Realizador,
        CONVERT(VARCHAR(7), FechaObservacion, 120) AS AñoMes,
        SUM(carga) AS Carga,
        SUM(Gestionados) AS Gestionados,
        SUM(MontoaCobrar) AS MontoACobrar,
        SUM(MontoCobrado) AS MontoCobrado,
        SUM(PagoCuota) AS PagoCuota
    FROM DatosMonitorCobranza WITH(NOLOCK)
    WHERE Sucursal IN ('cobranza', 'juridica')
    GROUP BY Campaña, Sucursal, CONVERT(VARCHAR(7), FechaObservacion, 120)
)

SELECT
    COALESCE(f.Campaña, s.Campaña, m.Campaña) AS Campaña,
    COALESCE(f.Realizador, s.Realizador, m.Realizador) AS Realizador,
    COALESCE(f.AñoMes, s.AñoMes, m.AñoMes) AS AñoMes,

    -- Métricas de Gestión
    ISNULL(m.Carga, 0) AS Carga,
    ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0) AS Completados,
    ISNULL(f.Funcionario, 0) AS Funcionario,
    ISNULL(s.Sistema, 0) AS Sistema,
    ISNULL(f.Contactados, 0) AS Contactados,
    ISNULL(f.Funcionario, 0) - ISNULL(f.Contactados, 0) AS NoContactados,
    ISNULL(s.Sistema, 0) AS BajadosSistema,

    -- Métricas Financieras
    ISNULL(m.MontoACobrar, 0) AS MontoACobrar,
    ISNULL(m.MontoCobrado, 0) AS MontoCobrado,
    ISNULL(m.PagoCuota, 0) AS CantidadPagos,

    -- RATIOS
    CASE WHEN ISNULL(m.Carga, 0) > 0
         THEN CAST((ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) * 100.0 / m.Carga AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Completado,
    CASE WHEN (ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) > 0
         THEN CAST(ISNULL(f.Funcionario, 0) * 100.0 / (ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Funcionario,
    CASE WHEN (ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) > 0
         THEN CAST(ISNULL(s.Sistema, 0) * 100.0 / (ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Sistema,
    CASE WHEN ISNULL(f.Funcionario, 0) > 0
         THEN CAST(ISNULL(f.Contactados, 0) * 100.0 / f.Funcionario AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Contactabilidad,
    CASE WHEN ISNULL(m.MontoACobrar, 0) > 0
         THEN CAST(ISNULL(m.MontoCobrado, 0) * 100.0 / m.MontoACobrar AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Cobrado,
    CASE WHEN ISNULL(f.Contactados, 0) > 0
         THEN CAST(ISNULL(m.PagoCuota, 0) * 100.0 / f.Contactados AS DECIMAL(5,1))
         ELSE NULL END AS Pct_EfectividadPago,
    CASE WHEN (ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) > 0
         THEN CAST(ISNULL(m.MontoCobrado, 0) * 1.0 / (ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) AS DECIMAL(12,2))
         ELSE NULL END AS RecuperoXGestion

FROM Funcionarios f
FULL OUTER JOIN Sistema s ON f.Campaña = s.Campaña AND f.Realizador = s.Realizador AND f.AñoMes = s.AñoMes
FULL OUTER JOIN Montos m ON COALESCE(f.Campaña, s.Campaña) = m.Campaña
                         AND LOWER(COALESCE(f.Realizador, s.Realizador)) = LOWER(m.Realizador)
                         AND COALESCE(f.AñoMes, s.AñoMes) = m.AñoMes
ORDER BY Realizador, Campaña, AñoMes;


PRINT '================================================================================';
PRINT 'SÁBANA 2: TOTALES POR CAMPAÑA (Sin filtro de fecha)';
PRINT '================================================================================';

-- ============================================================================
-- SÁBANA 2: TOTALES POR CAMPAÑA
-- ============================================================================
;WITH
Funcionarios AS (
    SELECT
        g.descripcion AS Campaña,
        g.realizador AS Realizador,
        COUNT(*) AS Funcionario,
        SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
    FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
    INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
    GROUP BY g.descripcion, g.realizador
),
Sistema AS (
    SELECT
        g.descripcion AS Campaña,
        g.realizador AS Realizador,
        COUNT(*) AS Sistema
    FROM GestionResultado gr WITH(NOLOCK)
    INNER JOIN Gestion g ON gr.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gr.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
      AND gr.idSucursal != 81 AND gr.idUsuario = 2
    GROUP BY g.descripcion, g.realizador
),
Montos AS (
    SELECT
        Campaña,
        Sucursal AS Realizador,
        SUM(carga) AS Carga,
        SUM(Gestionados) AS Gestionados,
        SUM(MontoaCobrar) AS MontoACobrar,
        SUM(MontoCobrado) AS MontoCobrado,
        SUM(PagoCuota) AS PagoCuota
    FROM DatosMonitorCobranza WITH(NOLOCK)
    WHERE Sucursal IN ('cobranza', 'juridica')
    GROUP BY Campaña, Sucursal
)

SELECT
    COALESCE(f.Campaña, s.Campaña, m.Campaña) AS Campaña,
    COALESCE(f.Realizador, s.Realizador, m.Realizador) AS Realizador,

    -- Métricas de Gestión
    ISNULL(m.Carga, 0) AS Carga,
    ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0) AS Completados,
    ISNULL(f.Funcionario, 0) AS Funcionario,
    ISNULL(s.Sistema, 0) AS Sistema,
    ISNULL(f.Contactados, 0) AS Contactados,
    ISNULL(f.Funcionario, 0) - ISNULL(f.Contactados, 0) AS NoContactados,

    -- Métricas Financieras
    ISNULL(m.MontoACobrar, 0) AS MontoACobrar,
    ISNULL(m.MontoCobrado, 0) AS MontoCobrado,
    ISNULL(m.PagoCuota, 0) AS CantidadPagos,

    -- RATIOS
    CASE WHEN ISNULL(m.Carga, 0) > 0
         THEN CAST((ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) * 100.0 / m.Carga AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Completado,
    CASE WHEN (ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) > 0
         THEN CAST(ISNULL(f.Funcionario, 0) * 100.0 / (ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Funcionario,
    CASE WHEN ISNULL(f.Funcionario, 0) > 0
         THEN CAST(ISNULL(f.Contactados, 0) * 100.0 / f.Funcionario AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Contactabilidad,
    CASE WHEN ISNULL(m.MontoACobrar, 0) > 0
         THEN CAST(ISNULL(m.MontoCobrado, 0) * 100.0 / m.MontoACobrar AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Cobrado

FROM Funcionarios f
FULL OUTER JOIN Sistema s ON f.Campaña = s.Campaña AND f.Realizador = s.Realizador
FULL OUTER JOIN Montos m ON COALESCE(f.Campaña, s.Campaña) = m.Campaña
                         AND LOWER(COALESCE(f.Realizador, s.Realizador)) = LOWER(m.Realizador)
ORDER BY Realizador, Campaña;


PRINT '================================================================================';
PRINT 'SÁBANA 3: TOTALES POR MES (Sin filtro de fecha)';
PRINT '================================================================================';

-- ============================================================================
-- SÁBANA 3: TOTALES POR MES
-- ============================================================================
;WITH
Funcionarios AS (
    SELECT
        g.realizador AS Realizador,
        CONVERT(VARCHAR(7), gpcd.fechaEmision, 120) AS AñoMes,
        COUNT(*) AS Funcionario,
        SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
    FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
    INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
    GROUP BY g.realizador, CONVERT(VARCHAR(7), gpcd.fechaEmision, 120)
),
Sistema AS (
    SELECT
        g.realizador AS Realizador,
        CONVERT(VARCHAR(7), gr.fechaEmision, 120) AS AñoMes,
        COUNT(*) AS Sistema
    FROM GestionResultado gr WITH(NOLOCK)
    INNER JOIN Gestion g ON gr.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gr.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
      AND gr.idSucursal != 81 AND gr.idUsuario = 2
    GROUP BY g.realizador, CONVERT(VARCHAR(7), gr.fechaEmision, 120)
),
Montos AS (
    SELECT
        Sucursal AS Realizador,
        CONVERT(VARCHAR(7), FechaObservacion, 120) AS AñoMes,
        SUM(carga) AS Carga,
        SUM(Gestionados) AS Gestionados,
        SUM(MontoaCobrar) AS MontoACobrar,
        SUM(MontoCobrado) AS MontoCobrado,
        SUM(PagoCuota) AS PagoCuota
    FROM DatosMonitorCobranza WITH(NOLOCK)
    WHERE Sucursal IN ('cobranza', 'juridica')
    GROUP BY Sucursal, CONVERT(VARCHAR(7), FechaObservacion, 120)
)

SELECT
    COALESCE(f.Realizador, s.Realizador, m.Realizador) AS Realizador,
    COALESCE(f.AñoMes, s.AñoMes, m.AñoMes) AS AñoMes,

    -- Métricas de Gestión
    ISNULL(m.Carga, 0) AS Carga,
    ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0) AS Completados,
    ISNULL(f.Funcionario, 0) AS Funcionario,
    ISNULL(s.Sistema, 0) AS Sistema,
    ISNULL(f.Contactados, 0) AS Contactados,

    -- Métricas Financieras
    ISNULL(m.MontoACobrar, 0) AS MontoACobrar,
    ISNULL(m.MontoCobrado, 0) AS MontoCobrado,
    ISNULL(m.PagoCuota, 0) AS CantidadPagos,

    -- RATIOS
    CASE WHEN ISNULL(m.Carga, 0) > 0
         THEN CAST((ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) * 100.0 / m.Carga AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Completado,
    CASE WHEN ISNULL(f.Funcionario, 0) > 0
         THEN CAST(ISNULL(f.Contactados, 0) * 100.0 / f.Funcionario AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Contactabilidad,
    CASE WHEN ISNULL(m.MontoACobrar, 0) > 0
         THEN CAST(ISNULL(m.MontoCobrado, 0) * 100.0 / m.MontoACobrar AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Cobrado

FROM Funcionarios f
FULL OUTER JOIN Sistema s ON f.Realizador = s.Realizador AND f.AñoMes = s.AñoMes
FULL OUTER JOIN Montos m ON LOWER(COALESCE(f.Realizador, s.Realizador)) = LOWER(m.Realizador)
                         AND COALESCE(f.AñoMes, s.AñoMes) = m.AñoMes
ORDER BY Realizador, AñoMes;


PRINT '================================================================================';
PRINT 'SÁBANA 4: TOTALES GENERALES (Cobranza + Juridica)';
PRINT '================================================================================';

-- ============================================================================
-- SÁBANA 4: TOTALES GENERALES
-- ============================================================================
;WITH
Funcionarios AS (
    SELECT
        g.realizador AS Realizador,
        COUNT(*) AS Funcionario,
        SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
    FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
    INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
    GROUP BY g.realizador
),
Sistema AS (
    SELECT
        g.realizador AS Realizador,
        COUNT(*) AS Sistema
    FROM GestionResultado gr WITH(NOLOCK)
    INNER JOIN Gestion g ON gr.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gr.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
      AND gr.idSucursal != 81 AND gr.idUsuario = 2
    GROUP BY g.realizador
),
Montos AS (
    SELECT
        Sucursal AS Realizador,
        SUM(carga) AS Carga,
        SUM(Gestionados) AS Gestionados,
        SUM(MontoaCobrar) AS MontoACobrar,
        SUM(MontoCobrado) AS MontoCobrado,
        SUM(PagoCuota) AS PagoCuota
    FROM DatosMonitorCobranza WITH(NOLOCK)
    WHERE Sucursal IN ('cobranza', 'juridica')
    GROUP BY Sucursal
)

SELECT
    COALESCE(f.Realizador, s.Realizador, m.Realizador) AS Realizador,

    -- Métricas de Gestión
    ISNULL(m.Carga, 0) AS Carga,
    ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0) AS Completados,
    ISNULL(f.Funcionario, 0) AS Funcionario,
    ISNULL(s.Sistema, 0) AS Sistema,
    ISNULL(f.Contactados, 0) AS Contactados,

    -- Métricas Financieras
    ISNULL(m.MontoACobrar, 0) AS MontoACobrar,
    ISNULL(m.MontoCobrado, 0) AS MontoCobrado,
    ISNULL(m.PagoCuota, 0) AS CantidadPagos,

    -- RATIOS
    CASE WHEN ISNULL(m.Carga, 0) > 0
         THEN CAST((ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) * 100.0 / m.Carga AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Completado,
    CASE WHEN ISNULL(f.Funcionario, 0) > 0
         THEN CAST(ISNULL(f.Contactados, 0) * 100.0 / f.Funcionario AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Contactabilidad,
    CASE WHEN ISNULL(m.MontoACobrar, 0) > 0
         THEN CAST(ISNULL(m.MontoCobrado, 0) * 100.0 / m.MontoACobrar AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Cobrado

FROM Funcionarios f
FULL OUTER JOIN Sistema s ON f.Realizador = s.Realizador
FULL OUTER JOIN Montos m ON LOWER(COALESCE(f.Realizador, s.Realizador)) = LOWER(m.Realizador)

UNION ALL

-- Gran Total
SELECT
    'TOTAL GENERAL' AS Realizador,
    SUM(ISNULL(m.Carga, 0)) AS Carga,
    SUM(ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) AS Completados,
    SUM(ISNULL(f.Funcionario, 0)) AS Funcionario,
    SUM(ISNULL(s.Sistema, 0)) AS Sistema,
    SUM(ISNULL(f.Contactados, 0)) AS Contactados,
    SUM(ISNULL(m.MontoACobrar, 0)) AS MontoACobrar,
    SUM(ISNULL(m.MontoCobrado, 0)) AS MontoCobrado,
    SUM(ISNULL(m.PagoCuota, 0)) AS CantidadPagos,
    CASE WHEN SUM(ISNULL(m.Carga, 0)) > 0
         THEN CAST(SUM(ISNULL(f.Funcionario, 0) + ISNULL(s.Sistema, 0)) * 100.0 / SUM(ISNULL(m.Carga, 0)) AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Completado,
    CASE WHEN SUM(ISNULL(f.Funcionario, 0)) > 0
         THEN CAST(SUM(ISNULL(f.Contactados, 0)) * 100.0 / SUM(ISNULL(f.Funcionario, 0)) AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Contactabilidad,
    CASE WHEN SUM(ISNULL(m.MontoACobrar, 0)) > 0
         THEN CAST(SUM(ISNULL(m.MontoCobrado, 0)) * 100.0 / SUM(ISNULL(m.MontoACobrar, 0)) AS DECIMAL(5,1))
         ELSE NULL END AS Pct_Cobrado
FROM Funcionarios f
FULL OUTER JOIN Sistema s ON f.Realizador = s.Realizador
FULL OUTER JOIN Montos m ON LOWER(COALESCE(f.Realizador, s.Realizador)) = LOWER(m.Realizador)

ORDER BY
    CASE WHEN Realizador = 'TOTAL GENERAL' THEN 2 ELSE 1 END,
    Realizador;


PRINT '================================================================================';
PRINT 'FIN DEL SCRIPT - Monitor Cobranzas y Juridica (Sin filtro de fecha)';
PRINT '================================================================================';
