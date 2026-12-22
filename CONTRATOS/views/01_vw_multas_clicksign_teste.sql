IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'app')
BEGIN
    EXEC('CREATE SCHEMA app');
END
GO

CREATE OR ALTER VIEW app.vw_multas_clicksign_teste
AS
SELECT
    t.multa_id,
    f.ait,
    f.motorista,
    t.matricula,
    f.telefone,
    f.cpf,
    f.valor,
    t.status_vale,
    f.data_limite,
    f.data_infracao,
    f.hora_infracao,
    f.placa,
    t.descontoapartir,
    t.parcelas,
    f.centro_de_custo,
    t.cnpj,
    t.unidade,
    t.empresa,
    s.superior_nome,
    s.superior_email,
    t.tentativas
FROM controle.multa_triagem_vale_teste AS t
INNER JOIN controle.fato_multas_teste AS f
    ON f.multa_id = t.multa_id
INNER JOIN controle.dim_superior_direto_teste AS s
    ON s.centro_de_custo = f.centro_de_custo
WHERE t.status_vale IN ('Não enviado', 'Erro')
  AND t.tentativas < 3
  AND s.ativo = 1;
GO
