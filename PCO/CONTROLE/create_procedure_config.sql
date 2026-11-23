SET NOCOUNT ON;

-- ============================================================================
-- 1. CRIAÇÃO DA TABELA DE CONTROLE DE PROCEDURES DE TESTE
-- ============================================================================
IF OBJECT_ID('controle.tb_procedure_config_teste', 'U') IS NULL
BEGIN
    CREATE TABLE controle.tb_procedure_config_teste (
        id_proc_config INT IDENTITY(1,1) PRIMARY KEY,
        dominio_negocio VARCHAR(50) NOT NULL,       -- Vertical / subdomínio (ex: 'COMBUSTIVEL', 'OPERACAO')
        nm_gatilho VARCHAR(100) NOT NULL,           -- Mesmo identificador usado na tb_pipeline_config_teste
        nr_ordem_execucao INT NOT NULL,             -- Define a sequência obrigatória no loop Sequential
        schema_procedure VARCHAR(50) NOT NULL,      -- Padrão 'dw'
        nome_procedure VARCHAR(100) NOT NULL,       -- Nome exato da procedure no banco
        fl_ativo BIT NOT NULL DEFAULT 1,            -- 1 = Executa no loop genérico, 0 = Requer parâmetros/fluxo próprio
        dthr_ultima_execucao DATETIME2 NULL
    );
END;

-- Limpa a tabela caso precise reexecutar o script
TRUNCATE TABLE controle.tb_procedure_config_teste;

-- ============================================================================
-- 2. INSERÇÃO DAS PROCEDURES MAPEADAS POR GATILHO E ORDEM DE EXECUÇÃO
-- ============================================================================
INSERT INTO controle.tb_procedure_config_teste (
    dominio_negocio,
    nm_gatilho,
    nr_ordem_execucao,
    schema_procedure,
    nome_procedure,
    fl_ativo
)
VALUES
    -- ------------------------------------------------------------------------
    -- GATILHO 1: trg_diario_5h45 (Relatório Principal - 05:45)
    -- ------------------------------------------------------------------------
    ('SUPRIMENTOS', 'trg_diario_5h45', 1, 'dw', 'sp_carga_wms_localizacao',        1),
    ('COMBUSTIVEL', 'trg_diario_5h45', 2, 'dw', 'sp_carga_nkl',                    1),
    ('COMBUSTIVEL', 'trg_diario_5h45', 3, 'dw', 'sp_carga_veloe',                  0), -- Exige @DIAS (Int32)
    ('COMBUSTIVEL', 'trg_diario_5h45', 4, 'dw', 'sp_carga_fato_abastecimento',     1), -- Consolida Veloe na fato
    ('SITE',        'trg_diario_5h45', 5, 'dw', 'sp_carga_site_resposta',          0), -- Exige @json, @nm_arquivo e @cd_execucao_adf

    -- ------------------------------------------------------------------------
    -- GATILHO 2: trg_diario_cta (Roda após trg_diario_5h45 via Completion)
    -- ------------------------------------------------------------------------
    ('COMBUSTIVEL', 'trg_diario_cta',  1, 'dw', 'sp_carga_fato_cta_abastecimento', 0), -- Exige @DIAS (Int32)
    ('COMBUSTIVEL', 'trg_diario_cta',  2, 'dw', 'sp_carga_fato_abastecimento',     1), -- Consolida CTA na fato
    ('COMBUSTIVEL', 'trg_diario_cta',  3, 'dw', 'sp_carga_km_litro_meta',          1), -- Recalcula metas km/l

    -- ------------------------------------------------------------------------
    -- GATILHO 3: trg_praxioSap_5h30 (Praxio + SAP - 05:30)
    -- ------------------------------------------------------------------------
    ('FROTA',       'trg_praxioSap_5h30', 1, 'dw', 'sp_carregar_frota_e_eventos',  1),
    ('MANUTENCAO',  'trg_praxioSap_5h30', 2, 'dw', 'sp_carga_praxio',              1),
    ('SUPRIMENTOS', 'trg_praxioSap_5h30', 3, 'dw', 'sp_carga_sap',                 0), -- Exige @id_execucao e @tabela_destino

    -- ------------------------------------------------------------------------
    -- GATILHO 4: trg_cittati_5h45 (Operação Cittati - 05:45)
    -- ------------------------------------------------------------------------
    ('OPERACAO',    'trg_cittati_5h45', 1, 'dw', 'sp_carga_cittati_viagens',       0), -- Versão atual exige @id_execucao
    ('OPERACAO',    'trg_cittati_5h45', 2, 'dw', 'sp_carga_fato_viagens',          1); -- Versão nova (@dt_inicio/@dt_fim opcionais)

-- ============================================================================
-- 3. CONFERÊNCIA DO RESULTADO ORDENADO POR GATILHO E SEQUÊNCIA
-- ============================================================================
SELECT
    id_proc_config,
    nm_gatilho,
    nr_ordem_execucao,
    dominio_negocio,
    schema_procedure + '.' + nome_procedure AS procedure_completa,
    fl_ativo
FROM controle.tb_procedure_config_teste
ORDER BY nm_gatilho, nr_ordem_execucao;

SET NOCOUNT ON;

DECLARE @tabela SYSNAME;
DECLARE @sql    NVARCHAR(MAX);

-- Percorre todas as tabelas terminadas em _teste dentro do schema stg
DECLARE cur_stg_teste CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name
    FROM sys.tables AS t
    INNER JOIN sys.schemas AS s ON t.schema_id = s.schema_id
    WHERE s.name = 'stg'
      AND t.name LIKE '%_teste';

OPEN cur_stg_teste;
FETCH NEXT FROM cur_stg_teste INTO @tabela;

WHILE @@FETCH_STATUS = 0
BEGIN
    -- Adiciona _id_execucao caso a tabela ainda não possua (ex.: Veloe, CTA, WMS)
    IF COL_LENGTH('stg.' + @tabela, '_id_execucao') IS NULL
    BEGIN
        SET @sql = N'ALTER TABLE [stg].[' + @tabela + N'] ADD [_id_execucao] INT NULL;';
        EXEC sp_executesql @sql;
        PRINT 'Coluna _id_execucao adicionada em: stg.' + @tabela;
    END;

    -- Adiciona nm_arquivo caso a tabela ainda não possua (padroniza com SAP e Cittati)
    IF COL_LENGTH('stg.' + @tabela, 'nm_arquivo') IS NULL
    BEGIN
        SET @sql = N'ALTER TABLE [stg].[' + @tabela + N'] ADD [nm_arquivo] VARCHAR(500) NULL;';
        EXEC sp_executesql @sql;
        PRINT 'Coluna nm_arquivo adicionada em: stg.' + @tabela;
    END;

    FETCH NEXT FROM cur_stg_teste INTO @tabela;
END;

CLOSE cur_stg_teste;
DEALLOCATE cur_stg_teste;

SELECT 
    p.name AS nome_procedure,
    OBJECT_DEFINITION(p.object_id) AS definicao_sql
FROM sys.procedures AS p
INNER JOIN sys.schemas AS s 
    ON p.schema_id = s.schema_id
WHERE s.name = 'controle'
  AND p.name IN ('sp_log_inicio', 'sp_stg_limpar', 'sp_log_fim')
ORDER BY p.name;