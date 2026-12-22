SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('controle.tb_status_fonte', 'U') IS NULL
BEGIN
    CREATE TABLE controle.tb_status_fonte (
        nr_ordem        int           NOT NULL,
        desc_sistema    varchar(50)   NOT NULL,
        desc_tabela     varchar(100)  NOT NULL,
        nm_tabela       varchar(150)  NOT NULL,
        dt_ultima       date          NULL,
        dthr_atualizado datetime2(0)  NOT NULL CONSTRAINT df_tb_status_fonte_dthr DEFAULT (DATEADD(HOUR, -3, SYSUTCDATETIME())),
        CONSTRAINT pk_tb_status_fonte PRIMARY KEY CLUSTERED (nm_tabela)
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM controle.tb_status_fonte)
   AND OBJECT_ID('app.ctl_site_fonte', 'U') IS NOT NULL
BEGIN
    INSERT INTO controle.tb_status_fonte (nr_ordem, desc_sistema, desc_tabela, nm_tabela, dt_ultima, dthr_atualizado)
    SELECT nr_ordem,
           desc_sistema,
           desc_tabela,
           nm_tabela,
           dt_ultima,
           ISNULL(dt_atualizado, DATEADD(HOUR, -3, SYSUTCDATETIME()))
    FROM app.ctl_site_fonte;
END;
GO
 
-- 1. Verifica quais tabelas e views relacionadas a "fonte" existem no schema app
SELECT s.name AS schema_nome,
       o.name AS objeto_nome,
       o.type_desc AS tipo_objeto
FROM sys.objects o
JOIN sys.schemas s ON s.schema_id = o.schema_id
WHERE s.name = 'app'
  AND o.name LIKE '%fonte%';

-- 2. Exibe o código-fonte da view app.vw_site_fonte para extrair o catálogo de tabelas
SELECT OBJECT_DEFINITION(OBJECT_ID('app.vw_site_fonte')) AS definicao_view;

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Adiciona colunas de apoio usadas pela app.vw_site_fonte para cruzar status de erro/sucesso do ADF
IF COL_LENGTH('controle.tb_status_fonte', 'nm_stg') IS NULL
BEGIN
    ALTER TABLE controle.tb_status_fonte
        ADD nm_stg         varchar(150) NULL,
            qtd_dias_regra int          NULL;
END;
GO

-- 2. Carga inicial única das 26 fontes oficiais (extraídas da app.vw_site_fonte)
IF NOT EXISTS (SELECT 1 FROM controle.tb_status_fonte)
BEGIN
    WITH h AS (
        SELECT CAST(DATEADD(HOUR, -3, SYSUTCDATETIME()) AS date) AS hoje
    )
    INSERT INTO controle.tb_status_fonte (nr_ordem, desc_sistema, desc_tabela, nm_tabela, dt_ultima, nm_stg, qtd_dias_regra)
    SELECT x.nr_ordem, x.desc_sistema, x.desc_tabela, x.nm_tabela, x.dt_ultima, x.nm_stg, x.qtd_dias_regra
    FROM (
        SELECT 10 AS nr_ordem, N'NKLSIV' AS desc_sistema, N'Leituras dos tanques' AS desc_tabela, N'dw.fato_nkl_leitura' AS nm_tabela,
               (SELECT MAX(dt_coleta) FROM dw.fato_nkl_leitura, h WHERE dt_coleta <= h.hoje) AS dt_ultima,
               N'stg.stg_nkl_leituras' AS nm_stg, 0 AS qtd_dias_regra
        UNION ALL SELECT 20, N'SAP', N'Razão contábil', N'dw.fato_sap_razao',
               (SELECT MAX(dt_lancamento) FROM dw.fato_sap_razao, h WHERE dt_lancamento <= h.hoje),
               N'stg.stg_sap_razao', 0
        UNION ALL SELECT 21, N'SAP', N'Saída de estoque', N'dw.fato_sap_movimento_estoque (SO)',
               (SELECT MAX(dt_documento) FROM dw.fato_sap_movimento_estoque, h WHERE cd_origem = 'SO' AND dt_documento <= h.hoje),
               N'stg.stg_sap_saida', 0
        UNION ALL SELECT 22, N'SAP', N'Entrada de estoque', N'dw.fato_sap_movimento_estoque (EM)',
               (SELECT MAX(dt_documento) FROM dw.fato_sap_movimento_estoque, h WHERE cd_origem = 'EM' AND dt_documento <= h.hoje),
               N'stg.stg_sap_entrada', 0
        UNION ALL SELECT 23, N'SAP', N'Inventário (lançamento)', N'dw.fato_sap_movimento_estoque (AS)',
               (SELECT MAX(dt_documento) FROM dw.fato_sap_movimento_estoque, h WHERE cd_origem = 'AS' AND dt_documento <= h.hoje),
               N'stg.stg_sap_inventario', 0
        UNION ALL SELECT 24, N'SAP', N'Recebimento', N'dw.fato_sap_recebimento',
               (SELECT MAX(dt_documento) FROM dw.fato_sap_recebimento, h WHERE dt_documento <= h.hoje),
               N'stg.stg_sap_recebimento', 0
        UNION ALL SELECT 25, N'SAP', N'Nota fiscal de entrada', N'dw.fato_sap_nota_entrada',
               (SELECT MAX(dt_documento) FROM dw.fato_sap_nota_entrada, h WHERE dt_documento <= h.hoje),
               N'stg.stg_sap_nota_entrada', 0
        UNION ALL SELECT 26, N'SAP', N'Pedido de compra', N'dw.fato_sap_pedido',
               (SELECT MAX(dt_documento) FROM dw.fato_sap_pedido, h WHERE dt_documento <= h.hoje),
               N'stg.stg_sap_pedido', 0
        UNION ALL SELECT 27, N'SAP', N'Solicitação de compra', N'dw.fato_sap_solicitacao',
               (SELECT MAX(dt_documento) FROM dw.fato_sap_solicitacao, h WHERE dt_documento <= h.hoje),
               N'stg.stg_sap_solicitacao', 0
        UNION ALL SELECT 28, N'SAP', N'Estoque por depósito (foto)', N'dw.fato_sap_estoque_saldo',
               (SELECT MAX(dt_foto) FROM dw.fato_sap_estoque_saldo, h WHERE dt_foto <= h.hoje),
               N'stg.stg_sap_estoque_deposito', 0
        UNION ALL SELECT 29, N'SAP', N'Contagem de inventário', N'dw.fato_sap_contagem_inventario',
               (SELECT MAX(dt_contagem) FROM dw.fato_sap_contagem_inventario, h WHERE dt_contagem <= h.hoje),
               N'stg.stg_sap_contagem_inventario', NULL
        UNION ALL SELECT 30, N'Praxio', N'Abastecimento', N'dw.fato_praxio_abastecimento',
               (SELECT MAX(dt_abast) FROM dw.fato_praxio_abastecimento, h WHERE dt_abast <= h.hoje),
               N'stg.stg_praxio_aba_abastecimento', 0
        UNION ALL SELECT 31, N'Praxio', N'Ordens de serviço', N'dw.fato_manutencao_os',
               (SELECT MAX(dt_abertura) FROM dw.fato_manutencao_os, h WHERE dt_abertura <= h.hoje),
               N'stg.stg_praxio_man_ordens_servico', 0
        UNION ALL SELECT 32, N'Praxio', N'Plano de manutenção (foto)', N'dw.fato_manutencao_plano',
               (SELECT MAX(CAST(data_snapshot AS date)) FROM dw.fato_manutencao_plano, h WHERE CAST(data_snapshot AS date) <= h.hoje),
               N'stg.stg_praxio_man_plano', 0
        UNION ALL SELECT 33, N'Praxio', N'Pneus (eventos)', N'dw.fato_pneu_evento',
               (SELECT MAX(dt_evento) FROM dw.fato_pneu_evento, h WHERE dt_evento <= h.hoje),
               N'stg.stg_praxio_pne_eventos', 0
        UNION ALL SELECT 34, N'Praxio', N'Pneus (cadastro, foto)', N'dw.fato_pneu_cadastro',
               (SELECT MAX(CAST(dt_snapshot AS date)) FROM dw.fato_pneu_cadastro, h WHERE CAST(dt_snapshot AS date) <= h.hoje),
               N'stg.stg_praxio_pne_cadastro', 0
        UNION ALL SELECT 35, N'Praxio', N'Estoque (movimentação)', N'dw.fato_estoque_movimentacao',
               (SELECT MAX(CAST(dt_movto AS date)) FROM dw.fato_estoque_movimentacao, h WHERE CAST(dt_movto AS date) <= h.hoje),
               N'stg.stg_praxio_est_movimentacoes', 0
        UNION ALL SELECT 36, N'Praxio', N'Estoque (saldo, foto)', N'dw.fato_estoque_saldo',
               (SELECT MAX(CAST(data_snapshot AS date)) FROM dw.fato_estoque_saldo, h WHERE CAST(data_snapshot AS date) <= h.hoje),
               N'stg.stg_praxio_est_saldo', 0
        UNION ALL SELECT 37, N'Praxio', N'Componentes embarcados (foto)', N'dw.fato_componente_embarcado',
               (SELECT MAX(CAST(dt_foto AS date)) FROM dw.fato_componente_embarcado, h WHERE CAST(dt_foto AS date) <= h.hoje),
               N'stg.stg_praxio_cpn_componentes_atual', 0
        UNION ALL SELECT 38, N'Praxio', N'Frota (foto)', N'dw.dim_frota',
               (SELECT MAX(CAST(dt_snapshot AS date)) FROM dw.dim_frota, h WHERE CAST(dt_snapshot AS date) <= h.hoje),
               N'stg.stg_praxio_frt', 0
        UNION ALL SELECT 40, N'CTA', N'Abastecimento', N'dw.fato_cta_abastecimento',
               (SELECT MAX(CAST(inicio AS date)) FROM dw.fato_cta_abastecimento, h WHERE CAST(inicio AS date) <= h.hoje),
               NULL, 0
        UNION ALL SELECT 50, N'Cittati', N'Viagens', N'dw.fato_cittati_viagens',
               (SELECT MAX(dt_viagem) FROM dw.fato_cittati_viagens, h WHERE dt_viagem <= h.hoje),
               N'stg.stg_cittati_viagens_lake', 0
        UNION ALL SELECT 55, N'Planilha do PCM', N'Revisões programadas', N'dw.fato_preventiva_programada',
               (SELECT MAX(dt_programada) FROM dw.fato_preventiva_programada, h WHERE dt_programada <= h.hoje),
               N'stg.stg_excel_pcm_revisao', NULL
        UNION ALL SELECT 60, N'Veloe', N'Transações (API)', N'dw.fato_veloe_transacoes',
               (SELECT MAX(dt_transacao) FROM dw.fato_veloe_transacoes, h WHERE dt_transacao <= h.hoje),
               NULL, 0
        UNION ALL SELECT 61, N'Veloe', N'Planilha mensal', N'dw.fato_veloe_planilha',
               (SELECT MAX(dt_transacao) FROM dw.fato_veloe_planilha, h WHERE dt_transacao <= h.hoje),
               N'stg.stg_excel_veloe', NULL
        UNION ALL SELECT 70, N'WMS', N'Localização', N'dw.fato_wms_localizacao',
               (SELECT MAX(dt_referencia) FROM dw.fato_wms_localizacao, h WHERE dt_referencia <= h.hoje),
               NULL, 0
    ) x;
END;
GO

-- 3. Confere as 26 linhas oficiais gravadas
SELECT * FROM controle.tb_status_fonte ORDER BY nr_ordem;

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Adiciona coluna dthr_carga_utc para rastrear o horário de carga das fontes sem log no ADF (CTA, Veloe e WMS)
IF COL_LENGTH('controle.tb_status_fonte', 'dthr_carga_utc') IS NULL
BEGIN
    ALTER TABLE controle.tb_status_fonte
        ADD dthr_carga_utc datetime2(3) NULL;
END;
GO

-- 2. Cria apenas a procedure de atualização (a view app.vw_site_fonte segue intacta por enquanto)
CREATE OR ALTER PROCEDURE controle.sp_atualizar_status_fonte
    @nm_tabela varchar(150),
    @dt_ultima date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @hoje  date         = CAST(DATEADD(HOUR, -3, SYSUTCDATETIME()) AS date),
                @agora datetime2(3) = SYSUTCDATETIME(),
                @msg   nvarchar(400);

        IF NULLIF(LTRIM(RTRIM(@nm_tabela)), '') IS NULL
            THROW 51731, N'Informe @nm_tabela para atualizar controle.tb_status_fonte.', 1;

        -- Se a carga não trouxe linhas novas ou vier data futura (erro na origem), não avança dt_ultima
        IF @dt_ultima IS NULL OR @dt_ultima > @hoje
            RETURN;

        BEGIN TRAN;

        -- Busca direta pela PK (Clustered Index Seek): avança dt_ultima apenas para frente
        UPDATE controle.tb_status_fonte
           SET dt_ultima       = CASE
                                     WHEN dt_ultima IS NULL OR @dt_ultima > dt_ultima
                                         THEN @dt_ultima
                                     ELSE dt_ultima
                                 END,
               dthr_carga_utc  = @agora,
               dthr_atualizado = DATEADD(HOUR, -3, @agora)
         WHERE nm_tabela = @nm_tabela;

        IF @@ROWCOUNT = 0
        BEGIN
            SET @msg = CONCAT(N'Tabela "', @nm_tabela, N'" não cadastrada em controle.tb_status_fonte.');
            THROW 51732, @msg, 1;
        END;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO