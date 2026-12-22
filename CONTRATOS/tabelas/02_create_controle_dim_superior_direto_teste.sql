IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'controle')
BEGIN
    EXEC('CREATE SCHEMA controle');
END
GO

IF OBJECT_ID('controle.dim_superior_direto_teste', 'U') IS NULL
BEGIN
    CREATE TABLE controle.dim_superior_direto_teste (
        centro_de_custo  VARCHAR(20)   NOT NULL,
        superior_nome    VARCHAR(200)  NOT NULL,
        superior_email   VARCHAR(200)  NOT NULL,
        ativo            BIT           NOT NULL CONSTRAINT DF_dim_superior_direto_teste_ativo DEFAULT (1),
        CONSTRAINT PK_dim_superior_direto_teste PRIMARY KEY CLUSTERED (centro_de_custo)
    );
END
GO

DROP TABLE IF EXISTS controle.dim_superior_direto_teste;