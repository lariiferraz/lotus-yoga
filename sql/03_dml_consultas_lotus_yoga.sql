-- =====================================================================
-- Rede Lótus Yoga · item 6 (DML): UPDATE, DELETE e consultas SELECT
-- Rodar depois do 01 e do 02. Execute bloco a bloco (cursor no comando
-- + Ctrl+Enter) para ver cada resultado separado no Workbench.
-- =====================================================================

USE lotus_yoga;
SET NAMES utf8mb4;

-- Data de referência dos dados de exemplo. Usei uma data fixa em vez de
-- CURDATE() para os resultados serem sempre os mesmos na apresentação.
SET @hoje = DATE('2026-11-26');


-- =====================================================================
-- PARTE 1 · UPDATE com WHERE
-- Situação: a recepção recebeu o pagamento de uma parcela em aberto.
-- =====================================================================

-- 1.1 Qual é a parcela em aberto mais antiga?
SELECT p.id_assinatura, p.num_parcela, p.valor, p.data_vencimento,
       pe.nome, pe.sobrenome
FROM pagamento p
JOIN assinatura a ON a.id_assinatura = p.id_assinatura
JOIN pessoa pe    ON pe.id_pessoa    = a.id_aluno
WHERE p.data_pagamento IS NULL
ORDER BY p.data_vencimento, p.id_assinatura, p.num_parcela
LIMIT 1;

-- 1.2 Guarda a chave dessa parcela em variáveis
SELECT id_assinatura, num_parcela
FROM pagamento
WHERE data_pagamento IS NULL
ORDER BY data_vencimento, id_assinatura, num_parcela
LIMIT 1
INTO @ass, @parcela;

-- 1.3 Registra o pagamento. O WHERE usa a chave primária completa,
--     então só essa linha muda.
UPDATE pagamento
SET data_pagamento = @hoje,
    forma          = 'pix'
WHERE id_assinatura = @ass
  AND num_parcela   = @parcela
  AND data_pagamento IS NULL;

-- 1.4 Confere
SELECT * FROM pagamento WHERE id_assinatura = @ass AND num_parcela = @parcela;


-- =====================================================================
-- PARTE 2 · DELETE com WHERE (e o efeito do ON DELETE CASCADE)
-- Situação: um cadastro foi feito por engano e precisa ser apagado.
-- =====================================================================

-- 2.1 Cria o cadastro de teste: pessoa + aluno + telefone
INSERT INTO pessoa (nome, sobrenome, cpf, email, data_nascimento)
VALUES ('Cadastro', 'Por Engano', '11144477735', 'cadastro.engano@email.com', '2000-01-01');

SET @id_teste = LAST_INSERT_ID();

INSERT INTO aluno (id_pessoa, data_cadastro, como_conheceu)
VALUES (@id_teste, @hoje, 'Instagram');

INSERT INTO telefone (id_pessoa, numero, tipo)
VALUES (@id_teste, '47999990000', 'celular');

-- 2.2 Antes: a pessoa aparece nas três tabelas
SELECT 'pessoa' AS tabela, COUNT(*) AS linhas FROM pessoa WHERE id_pessoa = @id_teste
UNION ALL SELECT 'aluno',    COUNT(*) FROM aluno    WHERE id_pessoa = @id_teste
UNION ALL SELECT 'telefone', COUNT(*) FROM telefone WHERE id_pessoa = @id_teste;

-- 2.3 Apaga só a pessoa
DELETE FROM pessoa
WHERE id_pessoa = @id_teste;

-- 2.4 Depois: aluno e telefone sumiram junto, por causa do ON DELETE CASCADE
SELECT 'pessoa' AS tabela, COUNT(*) AS linhas FROM pessoa WHERE id_pessoa = @id_teste
UNION ALL SELECT 'aluno',    COUNT(*) FROM aluno    WHERE id_pessoa = @id_teste
UNION ALL SELECT 'telefone', COUNT(*) FROM telefone WHERE id_pessoa = @id_teste;

-- 2.5 O contrário: tentar apagar uma cidade que tem unidade é BLOQUEADO
--     pela chave estrangeira (erro 1451). Tire o comentário para testar.
-- DELETE FROM cidade WHERE id_cidade = 1;


-- =====================================================================
-- PARTE 3 · Consultas que respondem aos problemas da rede
-- =====================================================================

-- ---------------------------------------------------------------------
-- 3.1 WHERE + ORDER BY + JOIN
-- Financeiro: quais parcelas estão em aberto e já venceram?
-- ---------------------------------------------------------------------
SELECT pe.nome, pe.sobrenome, u.nome AS unidade,
       p.num_parcela, p.valor, p.data_vencimento,
       DATEDIFF(@hoje, p.data_vencimento) AS dias_em_atraso
FROM pagamento p
JOIN assinatura a ON a.id_assinatura = p.id_assinatura
JOIN pessoa pe    ON pe.id_pessoa    = a.id_aluno
JOIN unidade u    ON u.id_unidade    = a.id_unidade
WHERE p.data_pagamento IS NULL
  AND p.data_vencimento < @hoje
ORDER BY dias_em_atraso DESC, pe.nome;


-- ---------------------------------------------------------------------
-- 3.2 GROUP BY + agregação · Problema 03 (retenção em Joinville)
-- Quanto tempo, em média, um aluno fica em cada unidade?
-- Esperado: São Bento do Sul no topo e Joinville entre as últimas
-- (Blumenau é nova, então ainda não teve tempo de ter alunos antigos).
-- ---------------------------------------------------------------------
SELECT u.nome AS unidade,
       COUNT(*) AS alunos_que_passaram,
       ROUND(AVG(x.meses), 1) AS permanencia_media_meses
FROM (
    SELECT id_unidade, id_aluno,
           TIMESTAMPDIFF(MONTH, MIN(data_inicio), MAX(data_fim)) AS meses
    FROM assinatura
    GROUP BY id_unidade, id_aluno
) AS x
JOIN unidade u ON u.id_unidade = x.id_unidade
GROUP BY u.nome
ORDER BY permanencia_media_meses DESC;


-- ---------------------------------------------------------------------
-- 3.3 GROUP BY + agregação condicional · Problema 03
-- Que parte dos alunos de cada unidade cancelou?
-- Esperado: Joinville com cerca de 76%, bem acima das outras.
-- ---------------------------------------------------------------------
SELECT u.nome AS unidade,
       COUNT(DISTINCT a.id_aluno) AS alunos_que_passaram,
       COUNT(DISTINCT CASE WHEN a.status = 'cancelada' THEN a.id_aluno END) AS cancelaram,
       ROUND(100 * COUNT(DISTINCT CASE WHEN a.status = 'cancelada' THEN a.id_aluno END)
                 / COUNT(DISTINCT a.id_aluno), 1) AS taxa_cancelamento_pct
FROM assinatura a
JOIN unidade u ON u.id_unidade = a.id_unidade
GROUP BY u.nome
ORDER BY taxa_cancelamento_pct DESC;


-- ---------------------------------------------------------------------
-- 3.4 GROUP BY + HAVING · Problema 06 (qualidade das aulas)
-- Nota média de cada instrutora, só para quem tem 100 avaliações ou mais.
-- Esperado: Fernanda Lima (Joinville) em último, com média perto de 3,4.
-- ---------------------------------------------------------------------
SELECT pe.nome, pe.sobrenome,
       COUNT(c.nota) AS avaliacoes,
       ROUND(AVG(c.nota), 2) AS nota_media
FROM checkin c
JOIN turma t   ON t.id_turma   = c.id_turma
JOIN pessoa pe ON pe.id_pessoa = t.id_instrutora
WHERE c.nota IS NOT NULL
GROUP BY pe.id_pessoa, pe.nome, pe.sobrenome
HAVING COUNT(c.nota) >= 100
ORDER BY nota_media DESC;


-- ---------------------------------------------------------------------
-- 3.5 Subconsulta na FROM (tabela derivada) · perfil de São Bento e Jaraguá
-- Ocupação média de cada turma nos últimos 90 dias.
-- Esperado: as manhãs de São Bento do Sul perto de 100% e as turmas
-- das 18h de Jaraguá do Sul acima de 70%.
-- ---------------------------------------------------------------------
SELECT u.nome AS unidade, e.nome AS estilo,
       ELT(t.dia_semana, 'dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb') AS dia,
       t.hora_inicio, t.capacidade_max,
       ROUND(AVG(x.presentes), 1) AS media_presentes,
       ROUND(100 * AVG(x.presentes) / t.capacidade_max) AS ocupacao_pct
FROM (
    SELECT id_turma, data_aula, COUNT(*) AS presentes
    FROM checkin
    WHERE data_aula >= DATE_SUB(@hoje, INTERVAL 90 DAY)
    GROUP BY id_turma, data_aula
) AS x
JOIN turma t   ON t.id_turma   = x.id_turma
JOIN unidade u ON u.id_unidade = t.id_unidade
JOIN estilo e  ON e.id_estilo  = t.id_estilo
GROUP BY u.nome, e.nome, t.id_turma, t.dia_semana, t.hora_inicio, t.capacidade_max
ORDER BY ocupacao_pct DESC;


-- ---------------------------------------------------------------------
-- 3.6 JOIN de 4 tabelas · Problema 01 (o aluno que "viaja")
-- Check-ins feitos numa unidade diferente da unidade de matrícula.
-- Esperado: só São Bento do Sul e Rio Negrinho, as cidades vizinhas.
-- ---------------------------------------------------------------------
SELECT um.nome AS unidade_da_matricula,
       ua.nome AS unidade_da_aula,
       COUNT(DISTINCT c.id_aluno) AS alunos,
       COUNT(*) AS checkins
FROM checkin c
JOIN turma t       ON t.id_turma  = c.id_turma
JOIN assinatura a  ON a.id_aluno  = c.id_aluno
                  AND c.data_aula BETWEEN a.data_inicio AND a.data_fim
JOIN unidade um    ON um.id_unidade = a.id_unidade
JOIN unidade ua    ON ua.id_unidade = t.id_unidade
WHERE t.id_unidade <> a.id_unidade
GROUP BY um.nome, ua.nome
ORDER BY checkins DESC;


-- ---------------------------------------------------------------------
-- 3.7 Subconsulta correlacionada (NOT EXISTS) · Problema 03
-- Alunos com assinatura ativa que não aparecem há 3 semanas:
-- candidatos a cancelar, para a recepção entrar em contato.
-- ---------------------------------------------------------------------
SELECT pe.nome, pe.sobrenome, u.nome AS unidade, a.data_inicio,
       (SELECT MAX(c2.data_aula) FROM checkin c2
        WHERE c2.id_aluno = a.id_aluno) AS ultima_aula
FROM assinatura a
JOIN pessoa pe ON pe.id_pessoa  = a.id_aluno
JOIN unidade u ON u.id_unidade  = a.id_unidade
WHERE a.status = 'ativa'
  AND NOT EXISTS (
        SELECT 1
        FROM checkin c
        WHERE c.id_aluno  = a.id_aluno
          AND c.data_aula >= DATE_SUB(@hoje, INTERVAL 21 DAY)
  )
ORDER BY u.nome, pe.nome;


-- ---------------------------------------------------------------------
-- 3.8 GROUP BY + HAVING com subconsulta · Problema 04 (Blumenau)
-- Receita paga em outubro/2026 por unidade, mostrando só as unidades
-- abaixo da média da rede.
-- Esperado: Rio Negrinho e Blumenau (Blumenau com cerca de R$ 3,2 mil).
-- ---------------------------------------------------------------------
SELECT u.nome AS unidade, SUM(p.valor) AS receita_outubro
FROM pagamento p
JOIN assinatura a ON a.id_assinatura = p.id_assinatura
JOIN unidade u    ON u.id_unidade    = a.id_unidade
WHERE p.data_pagamento BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY u.nome
HAVING SUM(p.valor) < (
    SELECT SUM(p2.valor) / COUNT(DISTINCT a2.id_unidade)
    FROM pagamento p2
    JOIN assinatura a2 ON a2.id_assinatura = p2.id_assinatura
    WHERE p2.data_pagamento BETWEEN '2026-10-01' AND '2026-10-31'
)
ORDER BY receita_outubro;


-- ---------------------------------------------------------------------
-- 3.9 Receita mensal por unidade nos últimos 6 meses (visão geral)
-- ---------------------------------------------------------------------
SELECT DATE_FORMAT(p.data_pagamento, '%Y-%m') AS mes,
       u.nome AS unidade,
       SUM(p.valor) AS receita
FROM pagamento p
JOIN assinatura a ON a.id_assinatura = p.id_assinatura
JOIN unidade u    ON u.id_unidade    = a.id_unidade
WHERE p.data_pagamento >= '2026-06-01'
GROUP BY mes, u.nome
ORDER BY mes, receita DESC;
