/*
================================================================================
RÉPLICA EXACTA DE MonitorCobranzasV - BI_Analisis
================================================================================
Basado en: [BI_Analisis].[dbo].[MonitorCobranzasV]
Objetivo: Replicar la lógica exacta para Cobranza y Juridica SIN filtro de fecha

DIFERENCIAS IDENTIFICADAS:
- Tableau usa CreCuotas/CreTotalOperaciones para montos (no DatosMonitorCobranza)
- Tableau usa [cash-dwh-3].bi_analisis.MonitorCobranzas para gestiones
- Montos calculados con fórmula compleja incluyendo compensatorios, punitorios, IVA
- Período: últimos 12 meses dinámicos con EOMONTH
================================================================================
*/

USE Cash;
GO

PRINT '================================================================================';
PRINT 'PARTE 1: MONTOS - Réplica exacta de cálculo Tableau';
PRINT '================================================================================';

-- ============================================================================
-- 1. TOTAL A COBRAR (réplica exacta de Tableau)
-- ============================================================================
SELECT
    'TOTAL_A_COBRAR_TABLEAU' AS Metrica,
    SUM(TotalACobrar) AS Valor
FROM (
    SELECT
        FechaConfig = EOMONTH(FecVto),
        TotalACobrar = ISNULL(SUM(monto), 0),
        Suc.Nombre AS SucursalACob,
        ct.IdSucursal
    FROM CashAnalisis.dbo.CreCuotas cc WITH(NOLOCK)
    JOIN CashAnalisis.dbo.CreTotalOperaciones ct WITH(NOLOCK)
        ON ct.NumOpe = cc.NumOpe
    JOIN CashAnalisis.dbo.Sucursal suc WITH(NOLOCK)
        ON suc.IdSucursal = ct.IdSucursal
    JOIN CashAnalisis.dbo.PlanesCreditos pc WITH(NOLOCK)
        ON ct.IdTipoCredito = pc.IdPlan
    WHERE cc.Anulada = 0
      AND ct.Anulada = '0'
      AND ct.IdMoneda = 1
      AND ct.IdSucursal != 81
      AND ISNULL(IdTiposPlanesCredito, 1) != 2
      -- Sin filtro de fecha para ver todo
    GROUP BY Suc.Nombre, ct.IdSucursal, EOMONTH(FecVto)
) aCobrar;


-- ============================================================================
-- 2. TOTAL COBRADO (réplica exacta de fórmula Tableau)
-- ============================================================================
SELECT
    'TOTAL_COBRADO_TABLEAU' AS Metrica,
    SUM(TotalCobrado) AS Valor
FROM (
    SELECT
        FechaConfig = EOMONTH(FecCob),
        Sucursal = suc.Nombre,
        ct.IdSucursal,
        TotalCobrado = ISNULL(SUM(
            cc.Monto +
            cc.Compensatorios +
            cc.IvaCompen +
            cc.Punitorios +
            cc.IvaPunitorios +
            ISNULL(cc.DevSeguro, 0) +
            ISNULL(cc.DevGastosLey, 0) +
            ISNULL(cc.DevIvaGastosLey, 0) +
            ISNULL(cc.DevCapital, 0) +
            ISNULL(cc.MultaCancelacionAnticipada, 0) +
            ISNULL(cc.IvaMultaCancelacionAnticipada, 0)
        ), 0)
    FROM CashAnalisis.dbo.CreCuotas cc WITH(NOLOCK)
    JOIN CashAnalisis.dbo.CreTotalOperaciones ct WITH(NOLOCK)
        ON ct.NumOpe = cc.NumOpe
    JOIN CashAnalisis.dbo.Sucursal suc WITH(NOLOCK)
        ON suc.IdSucursal = ct.IdSucursal
    JOIN CashAnalisis.dbo.PlanesCreditos pc WITH(NOLOCK)
        ON ct.IdTipoCredito = pc.IdPlan
    WHERE cc.Anulada = 0
      AND ct.Anulada = '0'
      AND ct.IdSucursal != 81
      AND ct.IdMoneda = 1
      AND pc.IdTiposPlanesCredito != 2
      AND cc.FecCob IS NOT NULL
      -- Sin filtro de fecha para ver todo
    GROUP BY suc.Nombre, ct.IdSucursal, EOMONTH(FecCob)
) cobrado;


PRINT '================================================================================';
PRINT 'PARTE 2: MONTOS con filtro últimos 12 meses (como Tableau)';
PRINT '================================================================================';

-- ============================================================================
-- 3. TOTAL A COBRAR - Últimos 12 meses (lógica Tableau)
-- ============================================================================
SELECT
    'ACOBRAR_12_MESES' AS Metrica,
    SUM(TotalACobrar) AS Valor
FROM (
    SELECT
        FechaConfig = EOMONTH(FecVto),
        TotalACobrar = ISNULL(SUM(monto), 0)
    FROM CashAnalisis.dbo.CreCuotas cc WITH(NOLOCK)
    JOIN CashAnalisis.dbo.CreTotalOperaciones ct WITH(NOLOCK)
        ON ct.NumOpe = cc.NumOpe
    JOIN CashAnalisis.dbo.PlanesCreditos pc WITH(NOLOCK)
        ON ct.IdTipoCredito = pc.IdPlan
    WHERE cc.Anulada = 0
      AND ct.Anulada = '0'
      AND ct.IdMoneda = 1
      AND ct.IdSucursal != 81
      AND ISNULL(IdTiposPlanesCredito, 1) != 2
      AND FecVto >= CONVERT(VARCHAR(10), EOMONTH(DATEADD(MM, -12, GETDATE())), 112)
      AND FecVto < CONVERT(DATE, DATEADD(D, 1, EOMONTH(GETDATE())))
    GROUP BY EOMONTH(FecVto)
) aCobrar;


-- ============================================================================
-- 4. TOTAL COBRADO - Últimos 12 meses (lógica Tableau)
-- ============================================================================
SELECT
    'COBRADO_12_MESES' AS Metrica,
    SUM(TotalCobrado) AS Valor
FROM (
    SELECT
        FechaConfig = EOMONTH(FecCob),
        TotalCobrado = ISNULL(SUM(
            cc.Monto +
            cc.Compensatorios +
            cc.IvaCompen +
            cc.Punitorios +
            cc.IvaPunitorios +
            ISNULL(cc.DevSeguro, 0) +
            ISNULL(cc.DevGastosLey, 0) +
            ISNULL(cc.DevIvaGastosLey, 0) +
            ISNULL(cc.DevCapital, 0) +
            ISNULL(cc.MultaCancelacionAnticipada, 0) +
            ISNULL(cc.IvaMultaCancelacionAnticipada, 0)
        ), 0)
    FROM CashAnalisis.dbo.CreCuotas cc WITH(NOLOCK)
    JOIN CashAnalisis.dbo.CreTotalOperaciones ct WITH(NOLOCK)
        ON ct.NumOpe = cc.NumOpe
    JOIN CashAnalisis.dbo.PlanesCreditos pc WITH(NOLOCK)
        ON ct.IdTipoCredito = pc.IdPlan
    WHERE cc.Anulada = 0
      AND ct.Anulada = '0'
      AND ct.IdSucursal != 81
      AND ct.IdMoneda = 1
      AND pc.IdTiposPlanesCredito != 2
      AND cc.FecCob >= CONVERT(VARCHAR(10), EOMONTH(DATEADD(MM, -12, GETDATE())), 112)
    GROUP BY EOMONTH(FecCob)
) cobrado;


PRINT '================================================================================';
PRINT 'PARTE 3: GESTIONES desde MonitorCobranzas (fuente Tableau)';
PRINT '================================================================================';

-- ============================================================================
-- 5. Verificar estructura de MonitorCobranzas (fuente real de Tableau)
-- ============================================================================

-- 5.1 Conteo total de MonitorCobranzas para Cobranza y Juridica
SELECT
    'GESTIONES_MONITOR_COBRANZAS' AS Fuente,
    realizador,
    COUNT(*) AS Total,
    SUM(CASE WHEN Contactado = 1 THEN 1 ELSE 0 END) AS Contactados,
    SUM(CASE WHEN EstadoResultado = 'Completado' THEN 1 ELSE 0 END) AS Completados
FROM [cash-dwh-3].bi_analisis.dbo.MonitorCobranzas WITH(NOLOCK)
WHERE realizador IN ('Cobranza', 'Juridica')
GROUP BY realizador;

-- 5.2 Por año/mes
SELECT
    realizador,
    YEAR(fechaEmision) AS Anio,
    MONTH(fechaEmision) AS Mes,
    COUNT(*) AS Total,
    SUM(CASE WHEN Contactado = 1 THEN 1 ELSE 0 END) AS Contactados
FROM [cash-dwh-3].bi_analisis.dbo.MonitorCobranzas WITH(NOLOCK)
WHERE realizador IN ('Cobranza', 'Juridica')
  AND YEAR(fechaEmision) >= 2024
GROUP BY realizador, YEAR(fechaEmision), MONTH(fechaEmision)
ORDER BY realizador, Anio, Mes;


PRINT '================================================================================';
PRINT 'PARTE 4: COMPARACIÓN - DatosMonitorCobranza vs CreCuotas';
PRINT '================================================================================';

-- Verificar si los datos de DatosMonitorCobranza coinciden
SELECT
    'DATOS_MONITOR_COBRANZA' AS Fuente,
    Sucursal,
    SUM(MontoaCobrar) AS MontoACobrar,
    SUM(MontoCobrado) AS MontoCobrado
FROM DatosMonitorCobranza WITH(NOLOCK)
WHERE Sucursal IN ('cobranza', 'juridica')
GROUP BY Sucursal;


PRINT '================================================================================';
PRINT 'PARTE 5: RÉPLICA COMPLETA DE MonitorCobranzasV (Solo Cobranza + Juridica)';
PRINT '================================================================================';

-- ============================================================================
-- RÉPLICA SIMPLIFICADA DE LA VISTA PARA COBRANZA Y JURIDICA
-- ============================================================================

;WITH
-- Montos A Cobrar por Sucursal y Mes
ACobrar AS (
    SELECT
        FechaConfig = EOMONTH(FecVto),
        SucursalACob = Suc.Nombre,
        ct.IdSucursal,
        TotalACobrar = ISNULL(SUM(monto), 0)
    FROM CashAnalisis.dbo.CreCuotas cc WITH(NOLOCK)
    JOIN CashAnalisis.dbo.CreTotalOperaciones ct WITH(NOLOCK)
        ON ct.NumOpe = cc.NumOpe
    JOIN CashAnalisis.dbo.Sucursal suc WITH(NOLOCK)
        ON suc.IdSucursal = ct.IdSucursal
    JOIN CashAnalisis.dbo.PlanesCreditos pc WITH(NOLOCK)
        ON ct.IdTipoCredito = pc.IdPlan
    WHERE cc.Anulada = 0
      AND ct.Anulada = '0'
      AND ct.IdMoneda = 1
      AND ct.IdSucursal != 81
      AND ISNULL(IdTiposPlanesCredito, 1) != 2
    GROUP BY Suc.Nombre, ct.IdSucursal, EOMONTH(FecVto)
),

-- Montos Cobrados por Sucursal y Mes
Cobrado AS (
    SELECT
        FechaConfig = EOMONTH(FecCob),
        Sucursal = suc.Nombre,
        ct.IdSucursal,
        TotalCobrado = ISNULL(SUM(
            cc.Monto +
            cc.Compensatorios +
            cc.IvaCompen +
            cc.Punitorios +
            cc.IvaPunitorios +
            ISNULL(cc.DevSeguro, 0) +
            ISNULL(cc.DevGastosLey, 0) +
            ISNULL(cc.DevIvaGastosLey, 0) +
            ISNULL(cc.DevCapital, 0) +
            ISNULL(cc.MultaCancelacionAnticipada, 0) +
            ISNULL(cc.IvaMultaCancelacionAnticipada, 0)
        ), 0)
    FROM CashAnalisis.dbo.CreCuotas cc WITH(NOLOCK)
    JOIN CashAnalisis.dbo.CreTotalOperaciones ct WITH(NOLOCK)
        ON ct.NumOpe = cc.NumOpe
    JOIN CashAnalisis.dbo.Sucursal suc WITH(NOLOCK)
        ON suc.IdSucursal = ct.IdSucursal
    JOIN CashAnalisis.dbo.PlanesCreditos pc WITH(NOLOCK)
        ON ct.IdTipoCredito = pc.IdPlan
    WHERE cc.Anulada = 0
      AND ct.Anulada = '0'
      AND ct.IdSucursal != 81
      AND ct.IdMoneda = 1
      AND pc.IdTiposPlanesCredito != 2
      AND cc.FecCob IS NOT NULL
    GROUP BY suc.Nombre, ct.IdSucursal, EOMONTH(FecCob)
),

-- Montos Unidos
MontosUnidos AS (
    SELECT
        COALESCE(a.FechaConfig, c.FechaConfig) AS FechaConfig,
        COALESCE(a.IdSucursal, c.IdSucursal) AS IdSucursal,
        COALESCE(a.SucursalACob, c.Sucursal) AS Sucursal,
        ISNULL(a.TotalACobrar, 0) AS TotalACobrar,
        ISNULL(c.TotalCobrado, 0) AS TotalCobrado
    FROM ACobrar a
    FULL OUTER JOIN Cobrado c
        ON a.FechaConfig = c.FechaConfig
        AND a.IdSucursal = c.IdSucursal
),

-- Gestiones de MonitorCobranzas
Gestiones AS (
    SELECT
        realizador,
        EOMONTH(fechaEmision) AS FechaConfig,
        IdSuc,
        COUNT(*) AS TotalGestiones,
        SUM(CASE WHEN Contactado = 1 THEN 1 ELSE 0 END) AS Contactados,
        SUM(CASE WHEN EstadoResultado = 'Completado' THEN 1 ELSE 0 END) AS Completados,
        SUM(CASE WHEN Usuarios = 'Sistema' THEN 1 ELSE 0 END) AS Sistema,
        SUM(CASE WHEN Usuarios != 'Sistema' THEN 1 ELSE 0 END) AS Funcionario
    FROM [cash-dwh-3].bi_analisis.dbo.MonitorCobranzas WITH(NOLOCK)
    WHERE realizador IN ('Cobranza', 'Juridica')
    GROUP BY realizador, EOMONTH(fechaEmision), IdSuc
)

-- RESULTADO FINAL: Unión de Gestiones con Montos
SELECT
    g.realizador AS Realizador,
    g.FechaConfig AS Periodo,
    YEAR(g.FechaConfig) AS Anio,
    MONTH(g.FechaConfig) AS Mes,

    -- Gestiones
    g.TotalGestiones,
    g.Funcionario,
    g.Sistema,
    g.Contactados,
    g.Completados,

    -- Montos
    ISNULL(m.TotalACobrar, 0) AS MontoACobrar,
    ISNULL(m.TotalCobrado, 0) AS MontoCobrado,

    -- Ratios
    CASE WHEN ISNULL(m.TotalACobrar, 0) > 0
         THEN CAST(ISNULL(m.TotalCobrado, 0) * 100.0 / m.TotalACobrar AS DECIMAL(5,2))
         ELSE NULL END AS PctCobrado,
    CASE WHEN g.TotalGestiones > 0
         THEN CAST(g.Contactados * 100.0 / g.TotalGestiones AS DECIMAL(5,2))
         ELSE NULL END AS PctContactabilidad

FROM Gestiones g
LEFT JOIN MontosUnidos m
    ON g.FechaConfig = m.FechaConfig
    AND g.IdSuc = m.IdSucursal
ORDER BY g.realizador, g.FechaConfig;


PRINT '================================================================================';
PRINT 'PARTE 6: TOTALES CONSOLIDADOS para comparar con Tableau';
PRINT '================================================================================';

-- Totales para Cobranza y Juridica (para comparar con Tableau)
SELECT
    'TOTALES_COBRANZA_JURIDICA' AS Resumen,
    SUM(Funcionario) AS Funcionario,
    SUM(Sistema) AS Sistema,
    SUM(Contactados) AS Contactados,
    SUM(TotalGestiones) AS TotalGestiones
FROM (
    SELECT
        realizador,
        COUNT(*) AS TotalGestiones,
        SUM(CASE WHEN Contactado = 1 THEN 1 ELSE 0 END) AS Contactados,
        SUM(CASE WHEN Usuarios = 'Sistema' THEN 1 ELSE 0 END) AS Sistema,
        SUM(CASE WHEN Usuarios != 'Sistema' THEN 1 ELSE 0 END) AS Funcionario
    FROM [cash-dwh-3].bi_analisis.dbo.MonitorCobranzas WITH(NOLOCK)
    WHERE realizador IN ('Cobranza', 'Juridica')
    GROUP BY realizador
) x;


PRINT '================================================================================';
PRINT 'FIN DE LA RÉPLICA';
PRINT '================================================================================';
