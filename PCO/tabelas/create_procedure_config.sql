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

-- ============================================================================
-- 1. controle.sp_log_inicio_teste
-- ============================================================================
CREATE OR ALTER PROCEDURE controle.sp_log_inicio_teste
    @pipeline          varchar(100),
    @tabela_destino    varchar(150),
    @cd_execucao_adf   varchar(64) = NULL,
    @qtd_dias          int = 40,
    @qtd_dias_primeira int = 400
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @id_config int, @marca datetime2(0), @id_execucao int, @msg nvarchar(400);

        SELECT @id_config = c.id_config, @marca = c.dthr_marca_dagua
        FROM controle.tb_pipeline_config_teste c
        WHERE c.schema_destino + '.' + c.tabela_destino = @tabela_destino AND c.fl_ativo = 1;

        IF @id_config IS NULL
        BEGIN
            SET @msg = CONCAT(N'Tabela ', @tabela_destino, N' não está ativa em controle.tb_pipeline_config_teste.');
            THROW 51701, @msg, 1;
        END;

        BEGIN TRAN;
        UPDATE controle.tb_log_execucao
           SET status = 'interrompida', dthr_fim = SYSUTCDATETIME(),
               msg_erro = N'Uma nova execução começou antes desta terminar.'
         WHERE id_config = @id_config AND status = 'em_andamento';

        INSERT INTO controle.tb_log_execucao (id_config, pipeline, tabela_destino, cd_execucao_adf)
        VALUES (@id_config, @pipeline, @tabela_destino, @cd_execucao_adf);
        SET @id_execucao = SCOPE_IDENTITY();
        COMMIT;

        SELECT @id_execucao AS id_execucao,
               CONVERT(varchar(19), COALESCE(DATEADD(MINUTE, -5, @marca), '2000-01-01T00:00:00'), 126) + 'Z' AS desde_utc,
               CASE WHEN @marca IS NULL THEN @qtd_dias_primeira ELSE @qtd_dias END AS dias;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- ============================================================================
-- 2. controle.sp_stg_limpar_teste
-- ============================================================================
CREATE OR ALTER PROCEDURE controle.sp_stg_limpar_teste
    @id_execucao int
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        DECLARE @schema sysname, @tabela sysname, @limpar bit, @status varchar(20), @sql nvarchar(400);

        SELECT @schema = c.schema_destino, @tabela = c.tabela_destino,
               @limpar = c.fl_truncate_antes, @status = l.status
        FROM controle.tb_log_execucao l
        JOIN controle.tb_pipeline_config_teste c ON c.id_config = l.id_config
        WHERE l.id_execucao = @id_execucao;

        IF @schema IS NULL           THROW 51711, N'id_execucao não existe no controle.tb_log_execucao.', 1;
        IF @status <> 'em_andamento' THROW 51712, N'Essa execução já foi fechada; abra outra com controle.sp_log_inicio_teste.', 1;
        IF @schema <> 'stg'          THROW 51713, N'sp_stg_limpar_teste só esvazia tabelas do schema stg.', 1;
        IF OBJECT_ID(QUOTENAME(@schema) + N'.' + QUOTENAME(@tabela), 'U') IS NULL
                                     THROW 51714, N'A tabela da configuração não existe.', 1;

        IF @limpar = 1
        BEGIN
            SET @sql = N'TRUNCATE TABLE ' + QUOTENAME(@schema) + N'.' + QUOTENAME(@tabela) + N';';
            EXEC sys.sp_executesql @sql;
        END;
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END;
GO

-- ============================================================================
-- 3. controle.sp_log_fim_teste
-- ============================================================================
CREATE OR ALTER PROCEDURE controle.sp_log_fim_teste
    @id_execucao     int = NULL,
    @cd_execucao_adf varchar(64) = NULL,
    @status          varchar(20) = 'sucesso',
    @qtd_linhas      int = NULL,
    @msg_erro        nvarchar(4000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        IF @status NOT IN ('sucesso', 'erro')
            THROW 51721, N'@status tem de ser sucesso ou erro.', 1;
        IF (@id_execucao IS NULL AND @cd_execucao_adf IS NULL) OR (@id_execucao IS NOT NULL AND @cd_execucao_adf IS NOT NULL)
            THROW 51722, N'Informe @id_execucao OU @cd_execucao_adf.', 1;

        DECLARE @alvo TABLE (id_execucao int PRIMARY KEY, id_config int, dthr_inicio datetime2(0),
                             schema_destino varchar(50), tabela_destino varchar(100), qtd_linhas int);
        INSERT INTO @alvo (id_execucao, id_config, dthr_inicio, schema_destino, tabela_destino, qtd_linhas)
        SELECT l.id_execucao, l.id_config, l.dthr_inicio, c.schema_destino, c.tabela_destino,
               CASE WHEN @id_execucao IS NOT NULL THEN @qtd_linhas END
        FROM controle.tb_log_execucao l
        JOIN controle.tb_pipeline_config_teste c ON c.id_config = l.id_config
        WHERE (l.id_execucao = @id_execucao)
           OR (@id_execucao IS NULL AND l.cd_execucao_adf = @cd_execucao_adf AND l.status = 'em_andamento');

        IF @id_execucao IS NOT NULL AND NOT EXISTS (SELECT 1 FROM @alvo)
            THROW 51723, N'id_execucao não existe no controle.tb_log_execucao.', 1;

        DECLARE @id int, @schema sysname, @tabela sysname, @n int, @sql nvarchar(500);
        DECLARE c CURSOR LOCAL FAST_FORWARD FOR
            SELECT id_execucao, schema_destino, tabela_destino FROM @alvo WHERE qtd_linhas IS NULL;
        OPEN c;
        FETCH NEXT FROM c INTO @id, @schema, @tabela;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            IF COL_LENGTH(QUOTENAME(@schema) + N'.' + QUOTENAME(@tabela), '_id_execucao') IS NOT NULL
            BEGIN
                SET @sql = N'SELECT @n = COUNT(*) FROM ' + QUOTENAME(@schema) + N'.' + QUOTENAME(@tabela)
                         + N' WHERE [_id_execucao] = @id;';
                EXEC sys.sp_executesql @sql, N'@n int OUTPUT, @id int', @n = @n OUTPUT, @id = @id;
                UPDATE @alvo SET qtd_linhas = @n WHERE id_execucao = @id;
            END;
            FETCH NEXT FROM c INTO @id, @schema, @tabela;
        END;
        CLOSE c;
        DEALLOCATE c;

        BEGIN TRAN;
        UPDATE l
           SET l.dthr_fim = SYSUTCDATETIME(), l.status = @status, l.qtd_linhas = a.qtd_linhas,
               l.msg_erro = LEFT(@msg_erro, 4000)
        FROM controle.tb_log_execucao l
        JOIN @alvo a ON a.id_execucao = l.id_execucao;

        IF @status = 'sucesso'
            UPDATE cfg
               SET cfg.dthr_marca_dagua = CASE WHEN cfg.dthr_marca_dagua IS NULL OR cfg.dthr_marca_dagua < m.inicio
                                               THEN m.inicio ELSE cfg.dthr_marca_dagua END,
                   cfg.dthr_ultima_carga = SYSUTCDATETIME()
            FROM controle.tb_pipeline_config_teste cfg
            JOIN (SELECT id_config, MAX(dthr_inicio) AS inicio FROM @alvo GROUP BY id_config) m
              ON m.id_config = cfg.id_config;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO