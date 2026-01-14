# ══════════════════════════════════════════════════════════════════════════════
# CASH S.A. - DASHBOARD FUNCIONAL COMPLETO
# 412 Gestores + 245 Campañas | Filtros Globales | Rankings Completos
# Versión: FUNCIONAL - Todas las pestañas implementadas
# ══════════════════════════════════════════════════════════════════════════════

cat("═══════════════════════════════════════════════════════════════════════\n")
cat("🚀 CASH - DASHBOARD FUNCIONAL COMPLETO\n")
cat("═══════════════════════════════════════════════════════════════════════\n")
cat("📂 Directorio:", getwd(), "\n")
cat("📊 8 Tabs Funcionales | Filtros Globales | Rankings Completos\n")
cat("═══════════════════════════════════════════════════════════════════════\n\n")

# ══════════════════════════════════════════════════════════════════════════════
# LIBRERÍAS
# ══════════════════════════════════════════════════════════════════════════════

cat("📦 Cargando librerías...\n")

if(!require("pacman")) install.packages("pacman")
pacman::p_load(
  shiny, shinydashboard, shinyWidgets, shinycssloaders,
  dplyr, tidyr, data.table, lubridate, stringr, janitor,
  ggplot2, plotly, DT, scales,
  readxl, openxlsx, readr,
  DBI, odbc  # Para conexión SQL Server
)

options(scipen = 999, digits = 2)
cat("✅ Librerías cargadas\n\n")

# ══════════════════════════════════════════════════════════════════════════════
# CONFIGURACIÓN
# ══════════════════════════════════════════════════════════════════════════════

MESES_NOMBRES <- c("Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio",
                   "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre")

# ══════════════════════════════════════════════════════════════════════════════
# CONFIGURACIÓN SQL SERVER
# ══════════════════════════════════════════════════════════════════════════════
SQL_CONFIG <- list(
  server = "10.1.3.46",
  database = "Cash",
  uid = "dmviera",
  pwd = "Cash2008"
)

# Función para conectar a SQL Server
conectar_sql <- function() {
  tryCatch({
    conn <- dbConnect(
      odbc(),
      Driver = "ODBC Driver 17 for SQL Server",
      Server = SQL_CONFIG$server,
      Database = SQL_CONFIG$database,
      UID = SQL_CONFIG$uid,
      PWD = SQL_CONFIG$pwd,
      TrustServerCertificate = "yes"
    )
    return(conn)
  }, error = function(e) {
    cat("Error conectando a SQL Server:", e$message, "\n")
    return(NULL)
  })
}

# Función para cargar Monitor Cobranzas (Cobranza + Juridica, sin filtro de fecha)
cargar_monitor_cobranzas <- function() {
  tryCatch({
    conn <- conectar_sql()
    if(is.null(conn)) return(NULL)

    cat("Cargando datos de Monitor Cobranzas...\n")

    # Query para Funcionarios (Cobranza + Juridica, sin filtro de fecha)
    query_funcionarios <- "
    SELECT
        g.descripcion AS Campania,
        g.realizador AS Realizador,
        CONVERT(VARCHAR(7), gpcd.fechaEmision, 120) AS AnoMes,
        COUNT(*) AS Funcionario,
        SUM(CASE WHEN gpcd.contactabilidad = 1 THEN 1 ELSE 0 END) AS Contactados
    FROM GestionadosPorCampanaDiario gpcd WITH(NOLOCK)
    INNER JOIN Gestion g ON gpcd.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gpcd.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
    GROUP BY g.descripcion, g.realizador, CONVERT(VARCHAR(7), gpcd.fechaEmision, 120)
    "

    # Query para Sistema
    query_sistema <- "
    SELECT
        g.descripcion AS Campania,
        g.realizador AS Realizador,
        CONVERT(VARCHAR(7), gr.fechaEmision, 120) AS AnoMes,
        COUNT(*) AS Sistema
    FROM GestionResultado gr WITH(NOLOCK)
    INNER JOIN Gestion g ON gr.idGestion = g.idGestion
    INNER JOIN GestionesLlamadoFlujoCJV glf ON gr.idGestion = glf.idGestion
    WHERE g.realizador IN ('Cobranza', 'Juridica')
      AND gr.idSucursal != 81 AND gr.idUsuario = 2
    GROUP BY g.descripcion, g.realizador, CONVERT(VARCHAR(7), gr.fechaEmision, 120)
    "

    # Query para Montos
    query_montos <- "
    SELECT
        Campania = Campana,
        CASE WHEN LOWER(Sucursal) = 'cobranza' THEN 'Cobranza'
             WHEN LOWER(Sucursal) = 'juridica' THEN 'Juridica'
             ELSE Sucursal END AS Realizador,
        CONVERT(VARCHAR(7), FechaObservacion, 120) AS AnoMes,
        SUM(ISNULL(carga, 0)) AS Carga,
        SUM(ISNULL(Gestionados, 0)) AS Gestionados,
        SUM(ISNULL(MontoaCobrar, 0)) AS MontoACobrar,
        SUM(ISNULL(MontoCobrado, 0)) AS MontoCobrado,
        SUM(ISNULL(PagoCuota, 0)) AS PagoCuota
    FROM DatosMonitorCobranza WITH(NOLOCK)
    WHERE LOWER(Sucursal) IN ('cobranza', 'juridica')
    GROUP BY Campana, Sucursal, CONVERT(VARCHAR(7), FechaObservacion, 120)
    "

    df_func <- dbGetQuery(conn, query_funcionarios)
    df_sist <- dbGetQuery(conn, query_sistema)
    df_montos <- dbGetQuery(conn, query_montos)

    dbDisconnect(conn)

    # Unir datos
    df_completo <- df_func %>%
      full_join(df_sist, by = c("Campania", "Realizador", "AnoMes")) %>%
      full_join(df_montos, by = c("Campania", "Realizador", "AnoMes")) %>%
      mutate(
        Campania = coalesce(Campania, "Sin Campania"),
        Realizador = coalesce(Realizador, "Sin Realizador"),
        AnoMes = coalesce(AnoMes, "Sin Fecha"),
        Anio = as.numeric(substr(AnoMes, 1, 4)),
        Mes = as.numeric(substr(AnoMes, 6, 7)),
        MesNombre = ifelse(!is.na(Mes) & Mes >= 1 & Mes <= 12, MESES_NOMBRES[Mes], ""),
        Funcionario = coalesce(Funcionario, 0),
        Sistema = coalesce(Sistema, 0),
        Contactados = coalesce(Contactados, 0),
        Carga = coalesce(Carga, 0),
        MontoACobrar = coalesce(MontoACobrar, 0),
        MontoCobrado = coalesce(MontoCobrado, 0),
        PagoCuota = coalesce(PagoCuota, 0),
        Completados = Funcionario + Sistema,
        NoContactados = Funcionario - Contactados,
        PctCompletado = ifelse(Carga > 0, round(Completados * 100 / Carga, 1), NA),
        PctContactabilidad = ifelse(Funcionario > 0, round(Contactados * 100 / Funcionario, 1), NA),
        PctCobrado = ifelse(MontoACobrar > 0, round(MontoCobrado * 100 / MontoACobrar, 1), NA)
      )

    cat(sprintf("Monitor Cobranzas: %d registros cargados\n", nrow(df_completo)))
    return(df_completo)

  }, error = function(e) {
    cat("Error cargando Monitor Cobranzas:", e$message, "\n")
    return(NULL)
  })
}

# CSS Profesional
CUSTOM_CSS <- "
body, .content-wrapper { 
  font-family: 'Segoe UI', Arial, sans-serif; 
  background: #f5f7fa;
}

.main-header .logo, .main-header .navbar { 
  background: linear-gradient(135deg, #1e3a8a 0%, #1e40af 100%) !important;
  border-bottom: 3px solid #8bc34a;
}

.main-sidebar { 
  background: linear-gradient(180deg, #1f2937 0%, #111827 100%) !important;
}

.sidebar-menu > li > a { color: #d1d5db !important; font-weight: 500; }
.sidebar-menu > li.active > a { 
  background: linear-gradient(90deg, #1e3a8a 0%, rgba(30, 58, 138, 0.8) 100%) !important;
  border-left: 4px solid #8bc34a !important;
  font-weight: 700;
}

.kpi-card {
  background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
  border-radius: 12px; 
  padding: 24px; 
  color: white;
  box-shadow: 0 8px 24px rgba(0,0,0,0.15);
  margin-bottom: 20px;
}

.kpi-value { font-size: 36px; font-weight: 900; margin: 10px 0; }
.kpi-label { font-size: 11px; font-weight: 700; text-transform: uppercase; letter-spacing: 1.5px; }

.kpi-card-blue { background: linear-gradient(135deg, #3b82f6 0%, #2563eb 100%); }
.kpi-card-green { background: linear-gradient(135deg, #10b981 0%, #059669 100%); }
.kpi-card-orange { background: linear-gradient(135deg, #f59e0b 0%, #d97706 100%); }
.kpi-card-purple { background: linear-gradient(135deg, #8b5cf6 0%, #7c3aed 100%); }

.filtros-panel { 
  background: white; 
  border-radius: 12px; 
  padding: 20px; 
  margin-bottom: 20px;
  box-shadow: 0 4px 12px rgba(0,0,0,0.08);
  border-left: 4px solid #1e3a8a;
}

.plot-container { 
  background: white; 
  border-radius: 12px; 
  padding: 20px; 
  box-shadow: 0 3px 10px rgba(0,0,0,0.08); 
  margin-bottom: 20px;
}

.btn-cash { 
  background: linear-gradient(135deg, #1e3a8a 0%, #3b82f6 100%) !important; 
  color: white !important; 
  border: none !important; 
  padding: 10px 24px !important; 
  border-radius: 8px !important; 
  font-weight: 700 !important;
  box-shadow: 0 4px 12px rgba(30, 58, 138, 0.3) !important;
}

.btn-cash:hover {
  transform: translateY(-2px);
  box-shadow: 0 6px 16px rgba(30, 58, 138, 0.4) !important;
}

.dataTables_wrapper table.dataTable thead th { 
  background: linear-gradient(135deg, #1e3a8a 0%, #2563eb 100%) !important; 
  color: white !important; 
  font-weight: 700 !important; 
}

.dataTables_wrapper table.dataTable tbody tr:hover { 
  background: #f0f9ff !important;
}
"

# ══════════════════════════════════════════════════════════════════════════════
# FUNCIONES DE CARGA
# ══════════════════════════════════════════════════════════════════════════════

cargar_gestores_csv_local <- function(archivo_path = NULL) {
  tryCatch({
    if(is.null(archivo_path)) {
      posibles <- c("gestores_base.csv", "Gestores_base.csv")
      for(nombre in posibles) {
        if(file.exists(nombre)) {
          archivo_path <- nombre
          break
        }
      }
    }
    
    if(is.null(archivo_path) || !file.exists(archivo_path)) {
      stop("❌ No se encontró gestores_base.csv")
    }
    
    cat(sprintf("📂 Cargando gestores desde: %s\n", archivo_path))
    
    df_raw <- fread(archivo_path, encoding = "UTF-8") %>% as.data.frame()
    df <- df_raw %>% janitor::clean_names()
    
    df_procesado <- df %>%
      mutate(
        # Período
        Periodo = periodo,
        Anio = as.numeric(substr(periodo, 1, 4)),
        Mes = as.numeric(substr(periodo, 6, 7)),
        MesNombre = MESES_NOMBRES[pmin(pmax(Mes, 1), 12)],
        
        # Identificación
        Area = case_when(
          tolower(nom_seccion) %in% c("cobranza", "cobranzas") ~ "Cobranzas",
          tolower(nom_seccion) %in% c("juridica", "jurídica", "jurã­dica") ~ "Jurídica",
          TRUE ~ nom_seccion
        ),
        Gestor = nombre_gestor,
        IdUsuario = id_usuario,
        
        # Contactabilidad (YA en %)
        ContactabilidadPct = as.numeric(porcentaje_contactabilidad),
        
        # Métricas
        Gestionados = as.numeric(gestionados),
        Total = as.numeric(total),
        Contactadas = as.numeric(gestiones_contactadas),
        
        # Canales
        Entrantes = as.numeric(entrantes),
        WhatsApp = as.numeric(mensajes_whats_app),
        Mails = as.numeric(mails),
        
        # Recupero
        Recupero = as.numeric(recupero),
        
        # Rankings
        RankVolumen = as.numeric(rank_por_volumen),
        RankContactabilidad = as.numeric(rank_por_contactabilidad),
        RankRecupero = as.numeric(rank_por_recupero),
        Score = as.numeric(score_ponderado),
        Clasificacion = clasificacion_desempeno
      ) %>%
      select(Periodo, Anio, Mes, MesNombre, Area, Gestor, IdUsuario,
            ContactabilidadPct, Gestionados, Total, Contactadas,
            Entrantes, WhatsApp, Mails, Recupero,
            RankVolumen, RankContactabilidad, RankRecupero, Score, Clasificacion)
    
    cat(sprintf("✅ Gestores: %d registros | Contact: %.1f%%\n", 
               nrow(df_procesado),
               mean(df_procesado$ContactabilidadPct, na.rm = TRUE)))
    
    return(df_procesado)
  }, error = function(e) {
    cat("❌ ERROR cargando gestores:", e$message, "\n")
    return(NULL)
  })
}

cargar_campanias_csv_local <- function(archivo_path = NULL) {
  tryCatch({
    if(is.null(archivo_path)) {
      posibles <- c("campanias.csv", "Campanias.csv", "campañas.csv")
      for(nombre in posibles) {
        if(file.exists(nombre)) {
          archivo_path <- nombre
          break
        }
      }
    }
    
    if(is.null(archivo_path) || !file.exists(archivo_path)) {
      stop("❌ No se encontró campanias.csv")
    }
    
    cat(sprintf("📂 Cargando campañas desde: %s\n", archivo_path))
    
    df_raw <- fread(archivo_path, encoding = "UTF-8") %>% as.data.frame()
    df <- df_raw %>% janitor::clean_names()
    
    # Detectar columna contactabilidad
    col_contact <- NULL
    if("x_contactabilidad" %in% names(df)) col_contact <- "x_contactabilidad"
    else if("percent_contactabilidad" %in% names(df)) col_contact <- "percent_contactabilidad"
    else if("contactabilidad" %in% names(df)) col_contact <- "contactabilidad"
    else if("porcentaje_contactabilidad" %in% names(df)) col_contact <- "porcentaje_contactabilidad"
    
    if(is.null(col_contact)) stop("No se encontró columna contactabilidad")
    
    df_procesado <- df %>%
      mutate(
        Anio = as.numeric(ano),
        Mes = as.numeric(mes),
        MesNombre = MESES_NOMBRES[pmin(pmax(Mes, 1), 12)],
        Periodo = paste0(Anio, "/", sprintf("%02d", Mes)),
        
        IdCampania = as.character(id_gestion),
        Campania = gestion,
        
        Carga = as.numeric(carga),
        Gestionados = as.numeric(gestionados),
        
        # Contactabilidad (multiplicar por 100 si es decimal)
        Contactabilidad = as.numeric(.data[[col_contact]]) * 100,
        
        TasaGestion = ifelse(Carga > 0, (Gestionados / Carga) * 100, 0)
      ) %>%
      select(Periodo, Anio, Mes, MesNombre, IdCampania, Campania,
            Carga, Gestionados, Contactabilidad, TasaGestion)
    
    cat(sprintf("✅ Campañas: %d registros | Contact: %.1f%%\n",
               nrow(df_procesado),
               mean(df_procesado$Contactabilidad, na.rm = TRUE)))
    
    return(df_procesado)
  }, error = function(e) {
    cat("❌ ERROR cargando campañas:", e$message, "\n")
    return(NULL)
  })
}

# ══════════════════════════════════════════════════════════════════════════════
# UI
# ══════════════════════════════════════════════════════════════════════════════

ui <- dashboardPage(
  skin = "blue",
  
  dashboardHeader(
    title = "CASH - BI Analytics",
    titleWidth = 280
  ),
  
  dashboardSidebar(
    width = 280,
    
    # ═══ FILTROS GLOBALES ═══
    div(class = "filtros-panel", style = "margin: 15px 10px;",
       h4(icon("filter"), " Filtros Globales", style = "color: white; margin-bottom: 15px;"),
       
       selectInput("filtro_anio", "📅 Año:", 
                  choices = NULL, multiple = TRUE),
       
       selectInput("filtro_mes", "📆 Mes:", 
                  choices = NULL, multiple = TRUE),
       
       selectInput("filtro_area", "🏢 Área:", 
                  choices = NULL, multiple = TRUE),
       
       selectInput("filtro_gestor", "👤 Gestor:", 
                  choices = NULL, multiple = TRUE),
       
       selectInput("filtro_clasif", "⭐ Clasificación:", 
                  choices = NULL, multiple = TRUE),
       
       hr(style = "border-color: rgba(255,255,255,0.2);"),
       
       actionButton("aplicar_filtros", "✅ Aplicar Filtros", 
                   class = "btn-cash", 
                   style = "width: 100%; margin-bottom: 10px;"),
       actionButton("limpiar_filtros", "🔄 Limpiar", 
                   class = "btn btn-secondary", 
                   style = "width: 100%;")
    ),
    
    # ═══ MENÚ ═══
    sidebarMenu(
      id = "sidebar",
      menuItem("🏠 Dashboard", tabName = "dashboard", icon = icon("chart-line")),
      menuItem("📊 Ranking Completo", tabName = "ranking", icon = icon("list-ol")),
      menuItem("🔍 Por Área", tabName = "por_area", icon = icon("building")),
      menuItem("📈 Evolución", tabName = "evolucion", icon = icon("chart-area")),
      menuItem("📢 Campañas", tabName = "campanias", icon = icon("bullhorn")),
      menuItem("📱 Canales", tabName = "canales", icon = icon("mobile-alt")),
      menuItem("⚖️ Comparativas", tabName = "comparativas", icon = icon("balance-scale")),
      menuItem("📊 Monitor Cobranzas", tabName = "monitor_cobranzas", icon = icon("database")),
      menuItem("⚙️ Configuración", tabName = "config", icon = icon("cog"))
    )
  ),
  
  dashboardBody(
    tags$head(tags$style(HTML(CUSTOM_CSS))),
    
    tabItems(
      # ═══════════════════════════════════════════════════════════════════════
      # TAB 1: DASHBOARD GENERAL
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "dashboard",
        h2(icon("chart-line"), " Dashboard General"),
        p("Vista consolidada con KPIs principales y análisis global"),
        
        fluidRow(
          column(3, uiOutput("kpi_total_gestores")),
          column(3, uiOutput("kpi_contact_global")),
          column(3, uiOutput("kpi_recupero_total")),
          column(3, uiOutput("kpi_score_promedio"))
        ),
        
        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("trophy"), "Top 15 por Contactabilidad"),
                       withSpinner(plotlyOutput("plot_top15", height = "400px"), 
                                  color = "#1e3a8a"))),
          column(6, div(class = "plot-container",
                       h4(icon("chart-pie"), "Distribución por Clasificación"),
                       withSpinner(plotlyOutput("plot_pie_clasif", height = "400px"),
                                  color = "#10b981")))
        ),
        
        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("circle"), "Recupero vs Contactabilidad"),
                       withSpinner(plotlyOutput("plot_scatter", height = "400px"),
                                  color = "#8b5cf6"))),
          column(6, div(class = "plot-container",
                       h4(icon("users"), "Comparativo por Área"),
                       withSpinner(plotlyOutput("plot_areas", height = "400px"),
                                  color = "#06b6d4")))
        )
      ),
      
      # ═══════════════════════════════════════════════════════════════════════
      # TAB 2: RANKING COMPLETO (TODOS LOS GESTORES)
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "ranking",
        h2(icon("list-ol"), " Ranking Completo - Todos los Gestores"),
        p("Tabla completa con todos los gestores y sus métricas (412 gestores con filtros aplicados)"),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("table"), "Ranking Completo con Todas las Métricas"),
                        p(style = "color: #6b7280; margin-bottom: 15px;",
                         "Use los filtros del sidebar para refinar los resultados. La tabla permite ordenar por cualquier columna."),
                        withSpinner(DTOutput("tabla_ranking_completo")),
                        hr(),
                        downloadButton("export_ranking", "📥 Exportar Ranking Excel", 
                                     class = "btn-success")))
        ),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("chart-bar"), "Gráfico de Todos los Gestores"),
                        withSpinner(plotlyOutput("plot_ranking_completo", height = "800px"),
                                   color = "#1e3a8a")))
        )
      ),
      
      # ═══════════════════════════════════════════════════════════════════════
      # TAB 3: ANÁLISIS POR ÁREA
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "por_area",
        h2(icon("building"), " Análisis por Área"),
        p("Comparativa detallada entre Cobranzas y Jurídica"),
        
        fluidRow(
          column(3, uiOutput("kpi_gestores_cobranzas")),
          column(3, uiOutput("kpi_contact_cobranzas")),
          column(3, uiOutput("kpi_gestores_juridica")),
          column(3, uiOutput("kpi_contact_juridica"))
        ),
        
        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("chart-bar"), "Top 20 Cobranzas"),
                       withSpinner(plotlyOutput("plot_top_cobranzas", height = "500px"),
                                  color = "#3b82f6"))),
          column(6, div(class = "plot-container",
                       h4(icon("chart-bar"), "Top 20 Jurídica"),
                       withSpinner(plotlyOutput("plot_top_juridica", height = "500px"),
                                  color = "#f59e0b")))
        ),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("table"), "Tabla Completa por Área"),
                        withSpinner(DTOutput("tabla_por_area")),
                        hr(),
                        downloadButton("export_por_area", "📥 Exportar Excel", 
                                     class = "btn-success")))
        )
      ),
      
      # ═══════════════════════════════════════════════════════════════════════
      # TAB 4: EVOLUCIÓN TEMPORAL
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "evolucion",
        h2(icon("chart-area"), " Evolución Temporal"),
        p("Análisis de tendencias y evolución en el tiempo"),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("chart-line"), "Evolución de Contactabilidad"),
                        withSpinner(plotlyOutput("plot_evol_contact", height = "400px"),
                                   color = "#1e3a8a")))
        ),
        
        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("chart-area"), "Evolución por Área"),
                       withSpinner(plotlyOutput("plot_evol_areas", height = "400px"),
                                  color = "#10b981"))),
          column(6, div(class = "plot-container",
                       h4(icon("table"), "Métricas por Período"),
                       withSpinner(DTOutput("tabla_evolucion"))))
        )
      ),
      
      # ═══════════════════════════════════════════════════════════════════════
      # TAB 5: CAMPAÑAS
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "campanias",
        h2(icon("bullhorn"), " Análisis de Campañas"),
        p("245 campañas analizadas con métricas de efectividad"),
        
        fluidRow(
          column(3, uiOutput("kpi_total_campanias")),
          column(3, uiOutput("kpi_contact_campanias")),
          column(3, uiOutput("kpi_gestionados_campanias")),
          column(3, uiOutput("kpi_tasa_gestion"))
        ),
        
        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("chart-bar"), "Top 20 Campañas"),
                       withSpinner(plotlyOutput("plot_top_campanias", height = "500px"),
                                  color = "#1e3a8a"))),
          column(6, div(class = "plot-container",
                       h4(icon("chart-pie"), "Distribución de Efectividad"),
                       withSpinner(plotlyOutput("plot_pie_campanias", height = "500px"),
                                  color = "#10b981")))
        ),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("table"), "Todas las Campañas"),
                        withSpinner(DTOutput("tabla_campanias")),
                        hr(),
                        downloadButton("export_campanias", "📥 Exportar Campañas", 
                                     class = "btn-success")))
        )
      ),
      
      # ═══════════════════════════════════════════════════════════════════════
      # TAB 6: ANÁLISIS DE CANALES
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "canales",
        h2(icon("mobile-alt"), " Análisis de Canales"),
        p("Distribución y efectividad por canal de contacto"),
        
        fluidRow(
          column(4, uiOutput("kpi_entrantes")),
          column(4, uiOutput("kpi_whatsapp")),
          column(4, uiOutput("kpi_mails"))
        ),
        
        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("chart-pie"), "Distribución por Canal"),
                       withSpinner(plotlyOutput("plot_pie_canales", height = "400px"),
                                  color = "#06b6d4"))),
          column(6, div(class = "plot-container",
                       h4(icon("chart-bar"), "Canales por Área"),
                       withSpinner(plotlyOutput("plot_canales_area", height = "400px"),
                                  color = "#8b5cf6")))
        ),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("table"), "Top Gestores por Canal"),
                        withSpinner(DTOutput("tabla_canales"))))
        )
      ),
      
      # ═══════════════════════════════════════════════════════════════════════
      # TAB 7: COMPARATIVAS
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "comparativas",
        h2(icon("balance-scale"), " Análisis Comparativo"),
        p("Benchmarking y comparaciones detalladas"),
        
        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("box"), "Box Plot por Área"),
                       withSpinner(plotlyOutput("plot_box_areas", height = "400px"),
                                  color = "#1e3a8a"))),
          column(6, div(class = "plot-container",
                       h4(icon("chart-bar"), "Distribución de Scores"),
                       withSpinner(plotlyOutput("plot_histogram_score", height = "400px"),
                                  color = "#10b981")))
        ),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("table"), "Estadísticas Comparativas"),
                        withSpinner(DTOutput("tabla_stats"))))
        )
      ),
      
      # ═══════════════════════════════════════════════════════════════════════
      # TAB 8: MONITOR COBRANZAS (SQL Server)
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "monitor_cobranzas",
        h2(icon("database"), " Monitor Cobranzas y Jurídica"),
        p("Datos desde SQL Server - Cobranza y Jurídica sin filtro de fecha"),

        fluidRow(
          column(3, uiOutput("kpi_mc_funcionario")),
          column(3, uiOutput("kpi_mc_sistema")),
          column(3, uiOutput("kpi_mc_contactados")),
          column(3, uiOutput("kpi_mc_completados"))
        ),

        fluidRow(
          column(3, uiOutput("kpi_mc_monto_cobrar")),
          column(3, uiOutput("kpi_mc_monto_cobrado")),
          column(3, uiOutput("kpi_mc_pct_cobrado")),
          column(3,
            div(class = "plot-container", style = "padding: 15px;",
                actionButton("btn_cargar_monitor", "🔄 Cargar desde SQL",
                            class = "btn-cash", style = "width: 100%;"),
                br(), br(),
                selectInput("filtro_mc_realizador", "Realizador:",
                           choices = c("Todos" = "all", "Cobranza", "Juridica"),
                           selected = "all"),
                selectInput("filtro_mc_anio", "Año:",
                           choices = c("Todos" = "all"), selected = "all")
            )
          )
        ),

        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("chart-bar"), "Funcionario vs Sistema por Mes"),
                       withSpinner(plotlyOutput("plot_mc_func_sist", height = "400px"),
                                  color = "#1e3a8a"))),
          column(6, div(class = "plot-container",
                       h4(icon("chart-line"), "Evolución Montos"),
                       withSpinner(plotlyOutput("plot_mc_montos", height = "400px"),
                                  color = "#10b981")))
        ),

        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("chart-pie"), "Distribución por Realizador"),
                       withSpinner(plotlyOutput("plot_mc_pie_realizador", height = "400px"),
                                  color = "#8b5cf6"))),
          column(6, div(class = "plot-container",
                       h4(icon("percent"), "% Cobrado por Mes"),
                       withSpinner(plotlyOutput("plot_mc_pct_cobrado", height = "400px"),
                                  color = "#f59e0b")))
        ),

        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("table"), "Detalle por Campaña y Mes"),
                        withSpinner(DTOutput("tabla_monitor_cobranzas")),
                        hr(),
                        downloadButton("export_monitor_cobranzas", "📥 Exportar Excel",
                                     class = "btn-success")))
        ),

        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("table"), "Totales por Realizador"),
                        withSpinner(DTOutput("tabla_mc_totales"))))
        )
      ),

      # ═══════════════════════════════════════════════════════════════════════
      # TAB 9: CONFIGURACIÓN
      # ═══════════════════════════════════════════════════════════════════════
      tabItem(tabName = "config",
        h2(icon("cog"), " Configuración y Carga de Datos"),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("info-circle"), "Instrucciones"),
                        p("Coloca los archivos CSV en el directorio actual o usa la carga manual."),
                        p(strong("Directorio actual: "), code(getwd())),
                        tags$ol(
                          tags$li("Archivo: ", strong("gestores_base.csv"), " (412 gestores)"),
                          tags$li("Archivo: ", strong("campanias.csv"), " (245 campañas)"),
                          tags$li("Presiona ", strong("Cargar Datos"), " o usa el upload manual")
                        )))
        ),
        
        fluidRow(
          column(12, div(class = "plot-container",
                        h4(icon("database"), "Estado del Sistema"),
                        uiOutput("status_archivos"),
                        hr(),
                        actionButton("btn_cargar", "🔄 Cargar Datos", 
                                   class = "btn-primary btn-lg")))
        ),
        
        fluidRow(
          column(6, div(class = "plot-container",
                       h4(icon("upload"), "Upload Manual - Gestores"),
                       fileInput("upload_gestores", NULL, accept = ".csv"))),
          column(6, div(class = "plot-container",
                       h4(icon("upload"), "Upload Manual - Campañas"),
                       fileInput("upload_campanias", NULL, accept = ".csv")))
        )
      )
    )
  )
)

# ══════════════════════════════════════════════════════════════════════════════
# SERVER
# ══════════════════════════════════════════════════════════════════════════════

server <- function(input, output, session) {
  
  # ═══ REACTIVE VALUES ═══
  datos_gestores_rv <- reactiveVal(NULL)
  datos_campanias_rv <- reactiveVal(NULL)
  datos_monitor_rv <- reactiveVal(NULL)  # Monitor Cobranzas desde SQL
  
  # ═══ CARGA INICIAL ═══
  observe({
    cat("\n🔍 Carga automática...\n\n")
    
    gestores <- cargar_gestores_csv_local()
    if(!is.null(gestores)) {
      datos_gestores_rv(gestores)
      showNotification("✅ Gestores cargados", type = "message")
    }
    
    campanias <- cargar_campanias_csv_local()
    if(!is.null(campanias)) {
      datos_campanias_rv(campanias)
      showNotification("✅ Campañas cargadas", type = "message")
    }
  })
  
  # ═══ ACTUALIZAR OPCIONES DE FILTROS ═══
  observe({
    req(datos_gestores_rv())
    df <- datos_gestores_rv()
    
    updateSelectInput(session, "filtro_anio", 
                     choices = c("Todos" = "all", sort(unique(df$Anio), decreasing = TRUE)))
    updateSelectInput(session, "filtro_mes", 
                     choices = c("Todos" = "all", setNames(1:12, MESES_NOMBRES)))
    updateSelectInput(session, "filtro_area", 
                     choices = c("Todas" = "all", unique(df$Area)))
    updateSelectInput(session, "filtro_gestor", 
                     choices = c("Todos" = "all", sort(unique(df$Gestor))))
    updateSelectInput(session, "filtro_clasif", 
                     choices = c("Todas" = "all", unique(df$Clasificacion)))
  })
  
  # ═══ DATOS FILTRADOS (SE APLICAN A TODAS LAS PESTAÑAS) ═══
  datos_filtrados <- reactive({
    req(datos_gestores_rv())
    df <- datos_gestores_rv()
    
    # Aplicar filtros solo si no es "all"
    if(!is.null(input$filtro_anio) && !("all" %in% input$filtro_anio) && length(input$filtro_anio) > 0)
      df <- df %>% filter(Anio %in% as.numeric(input$filtro_anio))
    
    if(!is.null(input$filtro_mes) && !("all" %in% input$filtro_mes) && length(input$filtro_mes) > 0)
      df <- df %>% filter(Mes %in% as.numeric(input$filtro_mes))
    
    if(!is.null(input$filtro_area) && !("all" %in% input$filtro_area) && length(input$filtro_area) > 0)
      df <- df %>% filter(Area %in% input$filtro_area)
    
    if(!is.null(input$filtro_gestor) && !("all" %in% input$filtro_gestor) && length(input$filtro_gestor) > 0)
      df <- df %>% filter(Gestor %in% input$filtro_gestor)
    
    if(!is.null(input$filtro_clasif) && !("all" %in% input$filtro_clasif) && length(input$filtro_clasif) > 0)
      df <- df %>% filter(Clasificacion %in% input$filtro_clasif)
    
    return(df)
  })
  
  # ═══ BOTONES ═══
  observeEvent(input$aplicar_filtros, {
    showNotification(
      sprintf("✅ Filtros aplicados: %d gestores", nrow(datos_filtrados())),
      type = "message", duration = 3
    )
  })
  
  observeEvent(input$limpiar_filtros, {
    updateSelectInput(session, "filtro_anio", selected = "all")
    updateSelectInput(session, "filtro_mes", selected = "all")
    updateSelectInput(session, "filtro_area", selected = "all")
    updateSelectInput(session, "filtro_gestor", selected = "all")
    updateSelectInput(session, "filtro_clasif", selected = "all")
    showNotification("🔄 Filtros limpiados", type = "message")
  })
  
  observeEvent(input$btn_cargar, {
    withProgress(message = "Cargando...", {
      incProgress(0.3, detail = "Gestores...")
      g <- cargar_gestores_csv_local()
      if(!is.null(g)) datos_gestores_rv(g)
      
      incProgress(0.7, detail = "Campañas...")
      c <- cargar_campanias_csv_local()
      if(!is.null(c)) datos_campanias_rv(c)
      
      showNotification("✅ Datos cargados", type = "message")
    })
  })
  
  # ═══════════════════════════════════════════════════════════════════════════
  # OUTPUTS - KPIs
  # ═══════════════════════════════════════════════════════════════════════════
  
  output$kpi_total_gestores <- renderUI({
    req(datos_filtrados())
    n <- nrow(datos_filtrados())
    div(class = "kpi-card kpi-card-blue",
        div(class = "kpi-label", "TOTAL GESTORES"),
        div(class = "kpi-value", format(n, big.mark = ",")))
  })
  
  output$kpi_contact_global <- renderUI({
    req(datos_filtrados())
    contact <- mean(datos_filtrados()$ContactabilidadPct, na.rm = TRUE)
    div(class = "kpi-card kpi-card-green",
        div(class = "kpi-label", "CONTACTABILIDAD"),
        div(class = "kpi-value", sprintf("%.1f%%", contact)))
  })
  
  output$kpi_recupero_total <- renderUI({
    req(datos_filtrados())
    recupero <- sum(datos_filtrados()$Recupero, na.rm = TRUE) / 1000000
    div(class = "kpi-card kpi-card-purple",
        div(class = "kpi-label", "RECUPERO TOTAL"),
        div(class = "kpi-value", sprintf("$%.1fM", recupero)))
  })
  
  output$kpi_score_promedio <- renderUI({
    req(datos_filtrados())
    score <- mean(datos_filtrados()$Score, na.rm = TRUE)
    div(class = "kpi-card kpi-card-orange",
        div(class = "kpi-label", "SCORE PROMEDIO"),
        div(class = "kpi-value", sprintf("%.1f", score)))
  })
  
  output$kpi_gestores_cobranzas <- renderUI({
    req(datos_filtrados())
    n <- datos_filtrados() %>% filter(Area == "Cobranzas") %>% nrow()
    div(class = "kpi-card kpi-card-blue",
        div(class = "kpi-label", "GESTORES COBRANZAS"),
        div(class = "kpi-value", n))
  })
  
  output$kpi_contact_cobranzas <- renderUI({
    req(datos_filtrados())
    contact <- datos_filtrados() %>% 
      filter(Area == "Cobranzas") %>%
      summarise(m = mean(ContactabilidadPct, na.rm = TRUE)) %>% 
      pull(m)
    if(is.na(contact)) contact <- 0
    div(class = "kpi-card kpi-card-green",
        div(class = "kpi-label", "CONTACT COBRANZAS"),
        div(class = "kpi-value", sprintf("%.1f%%", contact)))
  })
  
  output$kpi_gestores_juridica <- renderUI({
    req(datos_filtrados())
    n <- datos_filtrados() %>% filter(Area == "Jurídica") %>% nrow()
    div(class = "kpi-card kpi-card-blue",
        div(class = "kpi-label", "GESTORES JURÍDICA"),
        div(class = "kpi-value", n))
  })
  
  output$kpi_contact_juridica <- renderUI({
    req(datos_filtrados())
    contact <- datos_filtrados() %>% 
      filter(Area == "Jurídica") %>%
      summarise(m = mean(ContactabilidadPct, na.rm = TRUE)) %>% 
      pull(m)
    if(is.na(contact)) contact <- 0
    div(class = "kpi-card kpi-card-orange",
        div(class = "kpi-label", "CONTACT JURÍDICA"),
        div(class = "kpi-value", sprintf("%.1f%%", contact)))
  })
  
  output$kpi_total_campanias <- renderUI({
    req(datos_campanias_rv())
    n <- nrow(datos_campanias_rv())
    div(class = "kpi-card kpi-card-blue",
        div(class = "kpi-label", "TOTAL CAMPAÑAS"),
        div(class = "kpi-value", n))
  })
  
  output$kpi_contact_campanias <- renderUI({
    req(datos_campanias_rv())
    contact <- mean(datos_campanias_rv()$Contactabilidad, na.rm = TRUE)
    div(class = "kpi-card kpi-card-green",
        div(class = "kpi-label", "CONTACT CAMPAÑAS"),
        div(class = "kpi-value", sprintf("%.1f%%", contact)))
  })
  
  output$kpi_gestionados_campanias <- renderUI({
    req(datos_campanias_rv())
    total <- sum(datos_campanias_rv()$Gestionados, na.rm = TRUE)
    div(class = "kpi-card kpi-card-purple",
        div(class = "kpi-label", "GESTIONADOS"),
        div(class = "kpi-value", format(total, big.mark = ",")))
  })
  
  output$kpi_tasa_gestion <- renderUI({
    req(datos_campanias_rv())
    tasa <- mean(datos_campanias_rv()$TasaGestion, na.rm = TRUE)
    div(class = "kpi-card kpi-card-orange",
        div(class = "kpi-label", "TASA GESTIÓN"),
        div(class = "kpi-value", sprintf("%.1f%%", tasa)))
  })
  
  output$kpi_entrantes <- renderUI({
    req(datos_filtrados())
    total <- sum(datos_filtrados()$Entrantes, na.rm = TRUE)
    div(class = "kpi-card kpi-card-blue",
        div(class = "kpi-label", "ENTRANTES"),
        div(class = "kpi-value", format(total, big.mark = ",")))
  })
  
  output$kpi_whatsapp <- renderUI({
    req(datos_filtrados())
    total <- sum(datos_filtrados()$WhatsApp, na.rm = TRUE)
    div(class = "kpi-card kpi-card-green",
        div(class = "kpi-label", "WHATSAPP"),
        div(class = "kpi-value", format(total, big.mark = ",")))
  })
  
  output$kpi_mails <- renderUI({
    req(datos_filtrados())
    total <- sum(datos_filtrados()$Mails, na.rm = TRUE)
    div(class = "kpi-card kpi-card-orange",
        div(class = "kpi-label", "MAILS"),
        div(class = "kpi-value", format(total, big.mark = ",")))
  })
  
  # ═══════════════════════════════════════════════════════════════════════════
  # OUTPUTS - GRÁFICOS
  # ═══════════════════════════════════════════════════════════════════════════
  
  output$plot_top15 <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>% 
      arrange(desc(ContactabilidadPct)) %>% 
      head(15) %>%
      mutate(Nombre = substr(Gestor, 1, 35))
    
    plot_ly(df, y = ~reorder(Nombre, ContactabilidadPct), x = ~ContactabilidadPct,
           type = 'bar', orientation = 'h',
           marker = list(color = ~ContactabilidadPct,
                        colorscale = list(c(0, "#ef4444"), c(0.5, "#f59e0b"), c(1, "#10b981")),
                        showscale = TRUE),
           text = ~paste0(round(ContactabilidadPct, 1), "%"),
           textposition = 'outside',
           hovertemplate = paste0('<b>%{y}</b><br>Contact: %{x:.1f}%<extra></extra>')) %>%
      layout(
        yaxis = list(title = ""), 
        xaxis = list(title = "Contactabilidad (%)"),
        margin = list(l = 240, r = 60),
        paper_bgcolor = 'rgba(0,0,0,0)',
        plot_bgcolor = 'rgba(0,0,0,0)'
      )
  })
  
  output$plot_pie_clasif <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      count(Clasificacion) %>%
      mutate(Pct = n / sum(n) * 100)
    
    if(nrow(df) == 0) return(NULL)
    
    colors <- c("#10b981", "#06b6d4", "#f59e0b", "#ef4444", "#6b7280")
    
    plot_ly(df, labels = ~Clasificacion, values = ~n, type = 'pie',
           marker = list(colors = colors),
           textinfo = 'label+percent',
           hovertemplate = '<b>%{label}</b><br>%{value} gestores<extra></extra>') %>%
      layout(showlegend = TRUE)
  })
  
  output$plot_scatter <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados()
    if(nrow(df) == 0) return(NULL)
    
    plot_ly(df, 
           x = ~ContactabilidadPct, 
           y = ~Recupero / 1000000,
           color = ~Area,
           colors = c("#1e3a8a", "#8bc34a"),
           type = 'scatter', 
           mode = 'markers',
           marker = list(size = 10, opacity = 0.7),
           text = ~paste0(substr(Gestor, 1, 30), "<br>",
                         "Contact: ", round(ContactabilidadPct, 1), "%<br>",
                         "Recupero: $", format(round(Recupero/1000000, 2), big.mark = ","), "M"),
           hoverinfo = 'text') %>%
      layout(
        xaxis = list(title = "Contactabilidad (%)"),
        yaxis = list(title = "Recupero (Millones $)")
      )
  })
  
  output$plot_areas <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      group_by(Area) %>%
      summarise(
        Contact = mean(ContactabilidadPct, na.rm = TRUE),
        Recupero = sum(Recupero, na.rm = TRUE) / 1000000,
        .groups = "drop"
      )
    
    if(nrow(df) == 0) return(NULL)
    
    plot_ly(df) %>%
      add_trace(x = ~Area, y = ~Contact, type = 'bar', 
               name = 'Contactabilidad (%)',
               marker = list(color = "#1e3a8a"),
               text = ~paste0(round(Contact, 1), "%"),
               textposition = 'outside') %>%
      add_trace(x = ~Area, y = ~Recupero, type = 'bar', 
               name = 'Recupero ($M)',
               yaxis = 'y2',
               marker = list(color = "#10b981"),
               text = ~paste0("$", round(Recupero, 1), "M"),
               textposition = 'outside') %>%
      layout(
        yaxis = list(title = "Contactabilidad (%)"),
        yaxis2 = list(overlaying = 'y', side = 'right', title = "Recupero ($M)"),
        barmode = 'group'
      )
  })
  
  output$plot_ranking_completo <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      arrange(desc(ContactabilidadPct)) %>%
      mutate(Ranking = row_number(),
            Nombre = paste0("#", Ranking, " - ", substr(Gestor, 1, 40)))
    
    # Si hay muchos gestores, mostrar solo primeros 50 en gráfico
    df_plot <- df %>% head(50)
    
    plot_ly(df_plot, y = ~reorder(Nombre, ContactabilidadPct), x = ~ContactabilidadPct,
           type = 'bar', orientation = 'h',
           marker = list(color = ~ContactabilidadPct,
                        colorscale = 'Blues',
                        showscale = TRUE),
           text = ~paste0(round(ContactabilidadPct, 1), "%"),
           textposition = 'outside',
           hovertemplate = paste0('<b>%{y}</b><br>Contact: %{x:.1f}%<extra></extra>')) %>%
      layout(
        yaxis = list(title = ""), 
        xaxis = list(title = "Contactabilidad (%)"),
        margin = list(l = 340, r = 60),
        height = 800
      )
  })
  
  output$plot_top_cobranzas <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      filter(Area == "Cobranzas") %>%
      arrange(desc(ContactabilidadPct)) %>%
      head(20) %>%
      mutate(Nombre = substr(Gestor, 1, 35))
    
    if(nrow(df) == 0) return(NULL)
    
    plot_ly(df, y = ~reorder(Nombre, ContactabilidadPct), x = ~ContactabilidadPct,
           type = 'bar', orientation = 'h',
           marker = list(color = "#3b82f6"),
           text = ~paste0(round(ContactabilidadPct, 1), "%"),
           textposition = 'outside') %>%
      layout(
        yaxis = list(title = ""),
        xaxis = list(title = "Contactabilidad (%)"),
        margin = list(l = 240)
      )
  })
  
  output$plot_top_juridica <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      filter(Area == "Jurídica") %>%
      arrange(desc(ContactabilidadPct)) %>%
      head(20) %>%
      mutate(Nombre = substr(Gestor, 1, 35))
    
    if(nrow(df) == 0) return(NULL)
    
    plot_ly(df, y = ~reorder(Nombre, ContactabilidadPct), x = ~ContactabilidadPct,
           type = 'bar', orientation = 'h',
           marker = list(color = "#f59e0b"),
           text = ~paste0(round(ContactabilidadPct, 1), "%"),
           textposition = 'outside') %>%
      layout(
        yaxis = list(title = ""),
        xaxis = list(title = "Contactabilidad (%)"),
        margin = list(l = 240)
      )
  })
  
  output$plot_evol_contact <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      group_by(Periodo) %>%
      summarise(Contact = mean(ContactabilidadPct, na.rm = TRUE), .groups = "drop") %>%
      arrange(Periodo)
    
    if(nrow(df) < 2) {
      return(plot_ly() %>% 
            layout(annotations = list(text = "Necesita múltiples períodos para mostrar evolución",
                                     xref = "paper", yref = "paper",
                                     x = 0.5, y = 0.5, showarrow = FALSE)))
    }
    
    plot_ly(df, x = ~Periodo, y = ~Contact, type = 'scatter', mode = 'lines+markers',
           line = list(color = "#1e3a8a", width = 3),
           marker = list(size = 10, color = "#3b82f6"),
           hovertemplate = '<b>%{x}</b><br>Contact: %{y:.1f}%<extra></extra>') %>%
      layout(
        xaxis = list(title = "Período"),
        yaxis = list(title = "Contactabilidad (%)")
      )
  })
  
  output$plot_evol_areas <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      group_by(Periodo, Area) %>%
      summarise(Contact = mean(ContactabilidadPct, na.rm = TRUE), .groups = "drop") %>%
      arrange(Periodo)
    
    if(nrow(df) < 2) {
      return(plot_ly() %>% 
            layout(annotations = list(text = "Necesita múltiples períodos",
                                     xref = "paper", yref = "paper",
                                     x = 0.5, y = 0.5, showarrow = FALSE)))
    }
    
    plot_ly(df, x = ~Periodo, y = ~Contact, color = ~Area,
           colors = c("#1e3a8a", "#8bc34a"),
           type = 'scatter', mode = 'lines+markers') %>%
      layout(
        xaxis = list(title = "Período"),
        yaxis = list(title = "Contactabilidad (%)")
      )
  })
  
  output$plot_top_campanias <- renderPlotly({
    req(datos_campanias_rv())
    df <- datos_campanias_rv() %>%
      arrange(desc(Contactabilidad)) %>%
      head(20) %>%
      mutate(Nombre = substr(Campania, 1, 40))
    
    plot_ly(df, y = ~reorder(Nombre, Contactabilidad), x = ~Contactabilidad,
           type = 'bar', orientation = 'h',
           marker = list(color = "#1e3a8a"),
           text = ~paste0(round(Contactabilidad, 1), "%"),
           textposition = 'outside') %>%
      layout(
        yaxis = list(title = ""),
        xaxis = list(title = "Contactabilidad (%)"),
        margin = list(l = 280)
      )
  })
  
  output$plot_pie_campanias <- renderPlotly({
    req(datos_campanias_rv())
    df <- datos_campanias_rv() %>%
      mutate(Estado = case_when(
        Contactabilidad >= 60 ~ "Excelente (60%+)",
        Contactabilidad >= 40 ~ "Bueno (40-60%)",
        Contactabilidad >= 20 ~ "Regular (20-40%)",
        TRUE ~ "Bajo (<20%)"
      )) %>%
      count(Estado)
    
    colors <- c("#10b981", "#f59e0b", "#ef4444", "#6b7280")
    
    plot_ly(df, labels = ~Estado, values = ~n, type = 'pie',
           marker = list(colors = colors),
           textinfo = 'label+percent') %>%
      layout(showlegend = TRUE)
  })
  
  output$plot_pie_canales <- renderPlotly({
    req(datos_filtrados())
    df <- data.frame(
      Canal = c("Entrantes", "WhatsApp", "Mails"),
      Total = c(
        sum(datos_filtrados()$Entrantes, na.rm = TRUE),
        sum(datos_filtrados()$WhatsApp, na.rm = TRUE),
        sum(datos_filtrados()$Mails, na.rm = TRUE)
      )
    ) %>% filter(Total > 0)
    
    colors <- c("#1e3a8a", "#10b981", "#f59e0b")
    
    plot_ly(df, labels = ~Canal, values = ~Total, type = 'pie',
           marker = list(colors = colors),
           textinfo = 'label+percent') %>%
      layout(showlegend = TRUE)
  })
  
  output$plot_canales_area <- renderPlotly({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      group_by(Area) %>%
      summarise(
        Entrantes = sum(Entrantes, na.rm = TRUE),
        WhatsApp = sum(WhatsApp, na.rm = TRUE),
        Mails = sum(Mails, na.rm = TRUE),
        .groups = "drop"
      )
    
    plot_ly(df, x = ~Area, y = ~Entrantes, type = 'bar', name = 'Entrantes',
           marker = list(color = "#1e3a8a")) %>%
      add_trace(y = ~WhatsApp, name = 'WhatsApp', marker = list(color = "#10b981")) %>%
      add_trace(y = ~Mails, name = 'Mails', marker = list(color = "#f59e0b")) %>%
      layout(
        barmode = 'stack',
        yaxis = list(title = "Total Contactos")
      )
  })
  
  output$plot_box_areas <- renderPlotly({
    req(datos_filtrados())
    
    plot_ly(datos_filtrados(), y = ~ContactabilidadPct, color = ~Area,
           colors = c("#1e3a8a", "#8bc34a"),
           type = 'box') %>%
      layout(
        yaxis = list(title = "Contactabilidad (%)")
      )
  })
  
  output$plot_histogram_score <- renderPlotly({
    req(datos_filtrados())
    
    plot_ly(datos_filtrados(), x = ~Score, type = 'histogram',
           marker = list(color = "#1e3a8a"),
           nbinsx = 30) %>%
      layout(
        xaxis = list(title = "Score Ponderado"),
        yaxis = list(title = "Frecuencia")
      )
  })
  
  # ═══════════════════════════════════════════════════════════════════════════
  # OUTPUTS - TABLAS
  # ═══════════════════════════════════════════════════════════════════════════
  
  output$tabla_ranking_completo <- renderDT({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      arrange(desc(ContactabilidadPct)) %>%
      mutate(Ranking = row_number()) %>%
      select(Ranking, Periodo, Area, Gestor, ContactabilidadPct, Gestionados,
            Recupero, Score, Clasificacion)
    
    datatable(df,
             options = list(
               pageLength = 25,
               scrollX = TRUE,
               dom = 'Bfrtip',
               buttons = c('copy', 'csv', 'excel'),
               language = list(
                 search = "Buscar:",
                 lengthMenu = "Mostrar _MENU_ registros",
                 info = "Mostrando _START_ a _END_ de _TOTAL_ registros"
               )
             ),
             rownames = FALSE,
             class = 'cell-border stripe hover',
             filter = 'top') %>%
      formatRound('ContactabilidadPct', 1) %>%
      formatCurrency('Recupero', '$', digits = 0, mark = ",") %>%
      formatRound('Score', 1) %>%
      formatStyle('Clasificacion',
                 backgroundColor = styleEqual(
                   c("Excelente", "Muy Bueno", "Bueno", "Regular", "Bajo"),
                   c('#d1fae5', '#bbf7d0', '#fef3c7', '#fed7aa', '#fee2e2')
                 ))
  })
  
  output$tabla_por_area <- renderDT({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      select(Periodo, Area, Gestor, ContactabilidadPct, Gestionados, Recupero, Score, Clasificacion)
    
    datatable(df,
             options = list(
               pageLength = 20,
               scrollX = TRUE
             ),
             rownames = FALSE,
             filter = 'top') %>%
      formatRound('ContactabilidadPct', 1) %>%
      formatCurrency('Recupero', '$', digits = 0, mark = ",")
  })
  
  output$tabla_evolucion <- renderDT({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      group_by(Periodo, Area) %>%
      summarise(
        Gestores = n(),
        Contact = mean(ContactabilidadPct, na.rm = TRUE),
        Recupero = sum(Recupero, na.rm = TRUE),
        .groups = "drop"
      ) %>%
      arrange(Periodo, Area)
    
    datatable(df,
             options = list(pageLength = 10),
             rownames = FALSE) %>%
      formatRound('Contact', 1) %>%
      formatCurrency('Recupero', '$', digits = 0, mark = ",")
  })
  
  output$tabla_campanias <- renderDT({
    req(datos_campanias_rv())
    df <- datos_campanias_rv() %>%
      select(Periodo, Campania, Carga, Gestionados, Contactabilidad, TasaGestion)
    
    datatable(df,
             options = list(
               pageLength = 25,
               scrollX = TRUE
             ),
             rownames = FALSE,
             filter = 'top') %>%
      formatRound(c('Contactabilidad', 'TasaGestion'), 1)
  })
  
  output$tabla_canales <- renderDT({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      mutate(
        TotalCanales = Entrantes + WhatsApp + Mails,
        PctEntrantes = ifelse(TotalCanales > 0, (Entrantes / TotalCanales) * 100, 0),
        PctWhatsApp = ifelse(TotalCanales > 0, (WhatsApp / TotalCanales) * 100, 0),
        PctMails = ifelse(TotalCanales > 0, (Mails / TotalCanales) * 100, 0)
      ) %>%
      arrange(desc(TotalCanales)) %>%
      head(30) %>%
      select(Gestor, Area, Entrantes, WhatsApp, Mails, TotalCanales, 
            PctEntrantes, PctWhatsApp, PctMails)
    
    datatable(df,
             options = list(pageLength = 15),
             rownames = FALSE) %>%
      formatRound(c('PctEntrantes', 'PctWhatsApp', 'PctMails'), 1)
  })
  
  output$tabla_stats <- renderDT({
    req(datos_filtrados())
    df <- datos_filtrados() %>%
      group_by(Area) %>%
      summarise(
        N = n(),
        Contact_Media = mean(ContactabilidadPct, na.rm = TRUE),
        Contact_Min = min(ContactabilidadPct, na.rm = TRUE),
        Contact_Max = max(ContactabilidadPct, na.rm = TRUE),
        Contact_SD = sd(ContactabilidadPct, na.rm = TRUE),
        Score_Media = mean(Score, na.rm = TRUE),
        Recupero_Total = sum(Recupero, na.rm = TRUE),
        .groups = "drop"
      )
    
    datatable(df,
             options = list(dom = 't'),
             rownames = FALSE,
             colnames = c('Área', 'N', 'Contact Media', 'Contact Min', 'Contact Max', 
                         'Contact SD', 'Score Media', 'Recupero Total')) %>%
      formatRound(c('Contact_Media', 'Contact_Min', 'Contact_Max', 'Contact_SD', 'Score_Media'), 1) %>%
      formatCurrency('Recupero_Total', '$', digits = 0, mark = ",")
  })
  
  # ═══════════════════════════════════════════════════════════════════════════
  # STATUS Y EXPORTACIONES
  # ═══════════════════════════════════════════════════════════════════════════
  
  output$status_archivos <- renderUI({
    div(
      if(!is.null(datos_gestores_rv())) {
        p(style = "color: #10b981; font-weight: 700;",
          icon("check-circle"), 
          sprintf("Gestores: %d registros", nrow(datos_gestores_rv())))
      } else {
        p(style = "color: #ef4444; font-weight: 700;",
          icon("times-circle"), 
          "Gestores: No cargados")
      },
      if(!is.null(datos_campanias_rv())) {
        p(style = "color: #10b981; font-weight: 700;",
          icon("check-circle"), 
          sprintf("Campañas: %d registros", nrow(datos_campanias_rv())))
      } else {
        p(style = "color: #ef4444; font-weight: 700;",
          icon("times-circle"), 
          "Campañas: No cargadas")
      }
    )
  })
  
  output$export_ranking <- downloadHandler(
    filename = function() { paste0("Ranking_Completo_", Sys.Date(), ".xlsx") },
    content = function(file) {
      req(datos_filtrados())
      df <- datos_filtrados() %>% arrange(desc(ContactabilidadPct))
      write.xlsx(df, file)
    }
  )
  
  output$export_por_area <- downloadHandler(
    filename = function() { paste0("Por_Area_", Sys.Date(), ".xlsx") },
    content = function(file) {
      req(datos_filtrados())
      write.xlsx(datos_filtrados(), file)
    }
  )
  
  output$export_campanias <- downloadHandler(
    filename = function() { paste0("Campanias_", Sys.Date(), ".xlsx") },
    content = function(file) {
      req(datos_campanias_rv())
      write.xlsx(datos_campanias_rv(), file)
    }
  )
  
  # Upload manual
  observeEvent(input$upload_gestores, {
    req(input$upload_gestores)
    g <- cargar_gestores_csv_local(input$upload_gestores$datapath)
    if(!is.null(g)) datos_gestores_rv(g)
  })
  
  observeEvent(input$upload_campanias, {
    req(input$upload_campanias)
    c <- cargar_campanias_csv_local(input$upload_campanias$datapath)
    if(!is.null(c)) datos_campanias_rv(c)
  })

  # ═══════════════════════════════════════════════════════════════════════════
  # MONITOR COBRANZAS - SERVER LOGIC
  # ═══════════════════════════════════════════════════════════════════════════

  # Cargar datos desde SQL
  observeEvent(input$btn_cargar_monitor, {
    withProgress(message = "Conectando a SQL Server...", {
      incProgress(0.3, detail = "Ejecutando consultas...")
      datos <- cargar_monitor_cobranzas()
      if(!is.null(datos)) {
        datos_monitor_rv(datos)
        # Actualizar filtro de años
        anios <- sort(unique(datos$Anio[!is.na(datos$Anio)]), decreasing = TRUE)
        updateSelectInput(session, "filtro_mc_anio",
                         choices = c("Todos" = "all", anios))
        showNotification(sprintf("✅ Monitor Cobranzas: %d registros", nrow(datos)),
                        type = "message")
      } else {
        showNotification("❌ Error al cargar datos", type = "error")
      }
    })
  })

  # Datos filtrados de Monitor
  datos_monitor_filtrados <- reactive({
    req(datos_monitor_rv())
    df <- datos_monitor_rv()

    if(!is.null(input$filtro_mc_realizador) && input$filtro_mc_realizador != "all")
      df <- df %>% filter(Realizador == input$filtro_mc_realizador)

    if(!is.null(input$filtro_mc_anio) && input$filtro_mc_anio != "all")
      df <- df %>% filter(Anio == as.numeric(input$filtro_mc_anio))

    return(df)
  })

  # KPIs Monitor Cobranzas
  output$kpi_mc_funcionario <- renderUI({
    req(datos_monitor_filtrados())
    val <- sum(datos_monitor_filtrados()$Funcionario, na.rm = TRUE)
    div(class = "kpi-card kpi-card-blue",
        div(class = "kpi-label", "FUNCIONARIO"),
        div(class = "kpi-value", format(val, big.mark = ",")))
  })

  output$kpi_mc_sistema <- renderUI({
    req(datos_monitor_filtrados())
    val <- sum(datos_monitor_filtrados()$Sistema, na.rm = TRUE)
    div(class = "kpi-card kpi-card-green",
        div(class = "kpi-label", "SISTEMA"),
        div(class = "kpi-value", format(val, big.mark = ",")))
  })

  output$kpi_mc_contactados <- renderUI({
    req(datos_monitor_filtrados())
    val <- sum(datos_monitor_filtrados()$Contactados, na.rm = TRUE)
    div(class = "kpi-card kpi-card-purple",
        div(class = "kpi-label", "CONTACTADOS"),
        div(class = "kpi-value", format(val, big.mark = ",")))
  })

  output$kpi_mc_completados <- renderUI({
    req(datos_monitor_filtrados())
    val <- sum(datos_monitor_filtrados()$Completados, na.rm = TRUE)
    div(class = "kpi-card kpi-card-orange",
        div(class = "kpi-label", "COMPLETADOS"),
        div(class = "kpi-value", format(val, big.mark = ",")))
  })

  output$kpi_mc_monto_cobrar <- renderUI({
    req(datos_monitor_filtrados())
    val <- sum(datos_monitor_filtrados()$MontoACobrar, na.rm = TRUE) / 1000000
    div(class = "kpi-card kpi-card-blue",
        div(class = "kpi-label", "MONTO A COBRAR"),
        div(class = "kpi-value", sprintf("$%.1fM", val)))
  })

  output$kpi_mc_monto_cobrado <- renderUI({
    req(datos_monitor_filtrados())
    val <- sum(datos_monitor_filtrados()$MontoCobrado, na.rm = TRUE) / 1000000
    div(class = "kpi-card kpi-card-green",
        div(class = "kpi-label", "MONTO COBRADO"),
        div(class = "kpi-value", sprintf("$%.1fM", val)))
  })

  output$kpi_mc_pct_cobrado <- renderUI({
    req(datos_monitor_filtrados())
    cobrar <- sum(datos_monitor_filtrados()$MontoACobrar, na.rm = TRUE)
    cobrado <- sum(datos_monitor_filtrados()$MontoCobrado, na.rm = TRUE)
    pct <- ifelse(cobrar > 0, cobrado * 100 / cobrar, 0)
    div(class = "kpi-card kpi-card-orange",
        div(class = "kpi-label", "% COBRADO"),
        div(class = "kpi-value", sprintf("%.1f%%", pct)))
  })

  # Gráficos Monitor Cobranzas
  output$plot_mc_func_sist <- renderPlotly({
    req(datos_monitor_filtrados())
    df <- datos_monitor_filtrados() %>%
      filter(!is.na(AnoMes) & AnoMes != "Sin Fecha") %>%
      group_by(AnoMes) %>%
      summarise(Funcionario = sum(Funcionario, na.rm = TRUE),
                Sistema = sum(Sistema, na.rm = TRUE), .groups = "drop") %>%
      arrange(AnoMes)

    if(nrow(df) == 0) return(NULL)

    plot_ly(df, x = ~AnoMes) %>%
      add_bars(y = ~Funcionario, name = "Funcionario", marker = list(color = "#3b82f6")) %>%
      add_bars(y = ~Sistema, name = "Sistema", marker = list(color = "#10b981")) %>%
      layout(barmode = "group",
             xaxis = list(title = "Período"),
             yaxis = list(title = "Cantidad"))
  })

  output$plot_mc_montos <- renderPlotly({
    req(datos_monitor_filtrados())
    df <- datos_monitor_filtrados() %>%
      filter(!is.na(AnoMes) & AnoMes != "Sin Fecha") %>%
      group_by(AnoMes) %>%
      summarise(ACobrar = sum(MontoACobrar, na.rm = TRUE) / 1000000,
                Cobrado = sum(MontoCobrado, na.rm = TRUE) / 1000000, .groups = "drop") %>%
      arrange(AnoMes)

    if(nrow(df) == 0) return(NULL)

    plot_ly(df, x = ~AnoMes) %>%
      add_lines(y = ~ACobrar, name = "A Cobrar ($M)", line = list(color = "#3b82f6", width = 3)) %>%
      add_lines(y = ~Cobrado, name = "Cobrado ($M)", line = list(color = "#10b981", width = 3)) %>%
      layout(xaxis = list(title = "Período"),
             yaxis = list(title = "Millones $"))
  })

  output$plot_mc_pie_realizador <- renderPlotly({
    req(datos_monitor_filtrados())
    df <- datos_monitor_filtrados() %>%
      group_by(Realizador) %>%
      summarise(Total = sum(Completados, na.rm = TRUE), .groups = "drop") %>%
      filter(Total > 0)

    if(nrow(df) == 0) return(NULL)

    plot_ly(df, labels = ~Realizador, values = ~Total, type = "pie",
            marker = list(colors = c("#3b82f6", "#f59e0b")),
            textinfo = "label+percent") %>%
      layout(showlegend = TRUE)
  })

  output$plot_mc_pct_cobrado <- renderPlotly({
    req(datos_monitor_filtrados())
    df <- datos_monitor_filtrados() %>%
      filter(!is.na(AnoMes) & AnoMes != "Sin Fecha") %>%
      group_by(AnoMes) %>%
      summarise(ACobrar = sum(MontoACobrar, na.rm = TRUE),
                Cobrado = sum(MontoCobrado, na.rm = TRUE), .groups = "drop") %>%
      mutate(PctCobrado = ifelse(ACobrar > 0, Cobrado * 100 / ACobrar, 0)) %>%
      arrange(AnoMes)

    if(nrow(df) == 0) return(NULL)

    plot_ly(df, x = ~AnoMes, y = ~PctCobrado, type = "scatter", mode = "lines+markers",
            line = list(color = "#f59e0b", width = 3),
            marker = list(size = 10, color = "#f59e0b")) %>%
      layout(xaxis = list(title = "Período"),
             yaxis = list(title = "% Cobrado"))
  })

  # Tablas Monitor Cobranzas
  output$tabla_monitor_cobranzas <- renderDT({
    req(datos_monitor_filtrados())
    df <- datos_monitor_filtrados() %>%
      select(AnoMes, Realizador, Campania, Funcionario, Sistema, Completados,
             Contactados, MontoACobrar, MontoCobrado, PctCobrado) %>%
      arrange(desc(AnoMes), Realizador, Campania)

    datatable(df,
             options = list(pageLength = 15, scrollX = TRUE),
             rownames = FALSE, filter = "top") %>%
      formatCurrency(c("MontoACobrar", "MontoCobrado"), "$", digits = 0, mark = ",") %>%
      formatRound("PctCobrado", 1)
  })

  output$tabla_mc_totales <- renderDT({
    req(datos_monitor_filtrados())
    df <- datos_monitor_filtrados() %>%
      group_by(Realizador) %>%
      summarise(
        Funcionario = sum(Funcionario, na.rm = TRUE),
        Sistema = sum(Sistema, na.rm = TRUE),
        Completados = sum(Completados, na.rm = TRUE),
        Contactados = sum(Contactados, na.rm = TRUE),
        MontoACobrar = sum(MontoACobrar, na.rm = TRUE),
        MontoCobrado = sum(MontoCobrado, na.rm = TRUE),
        .groups = "drop"
      ) %>%
      mutate(PctCobrado = ifelse(MontoACobrar > 0, MontoCobrado * 100 / MontoACobrar, 0))

    datatable(df, options = list(dom = "t"), rownames = FALSE) %>%
      formatCurrency(c("MontoACobrar", "MontoCobrado"), "$", digits = 0, mark = ",") %>%
      formatRound("PctCobrado", 1)
  })

  output$export_monitor_cobranzas <- downloadHandler(
    filename = function() { paste0("Monitor_Cobranzas_", Sys.Date(), ".xlsx") },
    content = function(file) {
      req(datos_monitor_filtrados())
      write.xlsx(datos_monitor_filtrados(), file)
    }
  )
}

# ══════════════════════════════════════════════════════════════════════════════
# RUN APP
# ══════════════════════════════════════════════════════════════════════════════

cat("\n✅ Dashboard FUNCIONAL COMPLETO cargado\n")
cat("🚀 Iniciando aplicación...\n\n")

shinyApp(ui = ui, server = server)
