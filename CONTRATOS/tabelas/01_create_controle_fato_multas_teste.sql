IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'controle')
BEGIN
    EXEC('CREATE SCHEMA controle');
END
GO

IF OBJECT_ID('controle.fato_multas_teste', 'U') IS NULL
BEGIN
    CREATE TABLE controle.fato_multas_teste (
        multa_id         BIGINT IDENTITY(1,1) NOT NULL,
        ait              VARCHAR(50)          NOT NULL,
        orgao_autuador   VARCHAR(100)         NULL,
        data_infracao    DATE                 NOT NULL,
        hora_infracao    TIME(0)              NULL,
        data_limite      DATETIME2(0)         NOT NULL,
        placa            VARCHAR(10)          NOT NULL,
        motorista        VARCHAR(200)         NOT NULL,
        cpf              VARCHAR(14)          NOT NULL,
        telefone         VARCHAR(20)          NOT NULL,
        valor            DECIMAL(10,2)        NOT NULL,
        centro_de_custo  VARCHAR(20)          NOT NULL,
        CONSTRAINT PK_fato_multas_teste PRIMARY KEY CLUSTERED (multa_id)
    );

    CREATE INDEX IX_fato_multas_teste_centro_de_custo
        ON controle.fato_multas_teste (centro_de_custo);

    CREATE INDEX IX_fato_multas_teste_ait_orgao
        ON controle.fato_multas_teste (ait, orgao_autuador);
END
GO;

DROP TABLE IF EXISTS controle.fato_multas_teste;