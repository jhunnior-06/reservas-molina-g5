/* =====================================================================
   Pruebas – Ventana de DIAGNÓSTICO (tercera conexión)
   Ejecutar la sección que corresponda mientras las sesiones A y B
   están en curso.
   ===================================================================== */
USE SistemaReservasMolina;
GO

-- 1. ¿Quién espera a quién? (P-06 y P-07 con orden fijo)
SELECT  r.session_id            AS SPID,
        r.blocking_session_id   AS BloqueadoPor,
        r.wait_type             AS TipoEspera,      -- se espera LCK_M_S o LCK_M_U
        r.wait_time             AS EsperaMs,
        r.wait_resource         AS Recurso,
        r.status                AS Estado,
        s.transaction_isolation_level AS NivelAislamiento,  -- 1 = RU, 2 = RC
        t.text                  AS Sentencia
FROM sys.dm_exec_requests AS r
JOIN sys.dm_exec_sessions AS s ON s.session_id = r.session_id
CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) AS t
WHERE r.database_id = DB_ID()
  AND r.session_id <> @@SPID;
GO

-- 2. Bloqueos que se mantienen en la base de prueba
SELECT  l.request_session_id    AS SPID,
        l.resource_type         AS TipoRecurso,
        l.resource_description  AS Descripcion,
        l.request_mode          AS Modo,            -- S, U, X, IX...
        l.request_status        AS EstadoSolicitud, -- GRANT o WAIT
        OBJECT_SCHEMA_NAME(p.object_id) + '.' + OBJECT_NAME(p.object_id) AS Objeto
FROM sys.dm_tran_locks AS l
LEFT JOIN sys.partitions AS p ON p.hobt_id = l.resource_associated_entity_id
WHERE l.resource_database_id = DB_ID()
  AND l.resource_type IN ('KEY', 'PAGE', 'RID', 'OBJECT')
  AND l.request_session_id <> @@SPID
ORDER BY l.request_session_id, l.resource_type;
GO

-- 3. Gráficos de deadlock registrados por la sesión system_health (P-07)
--    Haga clic en la columna Grafo para abrir el XML; guárdelo como .xdl
--    para verlo en forma de diagrama en SSMS.
SELECT  x.value('(@timestamp)[1]', 'datetime2(3)')  AS FechaUtc,
        x.query('(data/value/deadlock)[1]')          AS Grafo
FROM (SELECT CAST(event_data AS xml) AS Evento
      FROM sys.fn_xe_file_target_read_file(N'system_health*.xel', NULL, NULL, NULL)
      WHERE object_name = N'xml_deadlock_report') AS d
CROSS APPLY d.Evento.nodes('/event') AS n (x)
ORDER BY FechaUtc DESC;
GO
