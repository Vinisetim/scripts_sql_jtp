IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'controle')
BEGIN
    EXEC('CREATE SCHEMA controle');
END
GO

IF OBJECT_ID('controle.multa_triagem_vale_teste', 'U') IS NULL
BEGIN
    CREATE TABLE controle.multa_triagem_vale_teste (
        multa_id         BIGINT        NOT NULL,
        matricula        VARCHAR(30)   NOT NULL,
        cnpj             VARCHAR(18)   NOT NULL,
        unidade          VARCHAR(100)  NOT NULL,
        empresa          VARCHAR(20)   NOT NULL,
        descontoapartir  DATE          NOT NULL,
        parcelas         INT           NOT NULL CONSTRAINT DF_multa_triagem_vale_teste_parcelas DEFAULT (1),
        status_vale      VARCHAR(30)   NOT NULL CONSTRAINT DF_multa_triagem_vale_teste_status DEFAULT ('Não enviado'),
        document_id      VARCHAR(100)  NULL,
        envelope_id      VARCHAR(100)  NULL,
        data_envio       DATETIME2(0)  NULL,
        tentativas       INT           NOT NULL CONSTRAINT DF_multa_triagem_vale_teste_tentativas DEFAULT (0),
        motivo_erro      VARCHAR(MAX)  NULL,
        CONSTRAINT PK_multa_triagem_vale_teste PRIMARY KEY CLUSTERED (multa_id),
        CONSTRAINT FK_multa_triagem_vale_teste_fato_multas
            FOREIGN KEY (multa_id) REFERENCES controle.fato_multas_teste (multa_id),
        CONSTRAINT CK_multa_triagem_vale_teste_parcelas CHECK (parcelas >= 1),
        CONSTRAINT CK_multa_triagem_vale_teste_tentativas CHECK (tentativas >= 0 AND tentativas <= 3)
    );

    CREATE INDEX IX_multa_triagem_vale_teste_status_tentativas
        ON controle.multa_triagem_vale_teste (status_vale, tentativas);
END
GO

DROP TABLE IF EXISTS controle.multa_triagem_vale_teste;