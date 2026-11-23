SET NOCOUNT ON;

-- 1. Apaga a estrutura antiga e clona o esquema EXATO da tabela oficial
DROP TABLE IF EXISTS controle.tb_pipeline_config_teste;

SELECT TOP 0 *
INTO controle.tb_pipeline_config_teste
FROM controle.tb_pipeline_config;

ALTER TABLE controle.tb_pipeline_config_teste
ADD CONSTRAINT pk_tb_pipeline_config_teste PRIMARY KEY (id_config);
GO

-- 2. Copia os 48 registros oficiais ajustando apenas tabela_destino (_teste) e nm_gatilho
DECLARE @tem_identity INT = COLUMNPROPERTY(
    OBJECT_ID('controle.tb_pipeline_config_teste'), 
    'id_config', 
    'IsIdentity'
);

IF @tem_identity = 1
    SET IDENTITY_INSERT controle.tb_pipeline_config_teste ON;

INSERT INTO controle.tb_pipeline_config_teste (
    id_config,
    dominio_negocio,
    sistema_origem,
    container_lake,
    caminho_lake,
    nome_arquivo,
    schema_destino,
    tabela_destino,
    fl_truncate_antes,
    fl_ativo,
    dthr_ultima_carga,
    dthr_marca_dagua,
    nm_gatilho
)
SELECT
    id_config,
    dominio_negocio,
    sistema_origem,
    container_lake,
    caminho_lake,
    nome_arquivo,
    schema_destino,
    tabela_destino + '_teste' AS tabela_destino,
    fl_truncate_antes,
    fl_ativo,
    NULL AS dthr_ultima_carga,
    dthr_marca_dagua,
    CASE nm_gatilho
        WHEN 'tr_wms_diario_0500'        THEN 'trg_diario_5h45'
        WHEN 'tr_nkl_diario_1830'        THEN 'trg_diario_5h45'
        WHEN 'tr_excel_diario_0715'      THEN 'trg_diario_5h45'
        WHEN 'tr_veloe_diario_0730'      THEN 'trg_diario_5h45'
        WHEN 'tr_telemetria_diario_0600' THEN 'trg_diario_5h45'
        WHEN 'tr_site_respostas_0840'    THEN 'trg_diario_5h45'
        WHEN 'tr_cta_diario_0735'        THEN 'trg_diario_cta'
        WHEN 'tr_praxio'                 THEN 'trg_praxioSap_5h30'
        WHEN 'tr_sap_diario_1900'        THEN 'trg_praxioSap_5h30'
        WHEN 'tr_cittati_diario_0700'    THEN 'trg_cittati_5h45'
        ELSE nm_gatilho
    END AS nm_gatilho
FROM controle.tb_pipeline_config;

IF @tem_identity = 1
    SET IDENTITY_INSERT controle.tb_pipeline_config_teste OFF;

-- 3. Conferência do resultado agrupado por novo gatilho
SELECT 
    nm_gatilho,
    sistema_origem,
    container_lake,
    fl_ativo,
    COUNT(*) AS qtd_tabelas
FROM controle.tb_pipeline_config_teste
GROUP BY nm_gatilho, sistema_origem, container_lake, fl_ativo
ORDER BY nm_gatilho, sistema_origem;

SET NOCOUNT ON;

DECLARE @sql NVARCHAR(MAX) = N'';

-- Monta dinamicamente o comando GRANT para todas as tabelas terminadas em _teste no schema stg
SELECT @sql = @sql +
    N'GRANT SELECT, INSERT, UPDATE, DELETE ON OBJECT::[stg].' + QUOTENAME(t.name) + N' TO [dtfactory-generic];' + CHAR(13)
FROM sys.tables AS t
INNER JOIN sys.schemas AS s 
    ON t.schema_id = s.schema_id
WHERE s.name = 'stg'
  AND t.name LIKE '%_teste';

-- Exibe os comandos gerados na aba Messages (útil caso precise enviar ao DBA)
PRINT @sql;

-- Aplica as permissões no banco
EXEC sp_executesql @sql;