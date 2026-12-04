-- =====================================================================
-- Rede Lótus Yoga · consultas mostradas na apresentação
-- Na ordem em que aparecem na página "Conselho Lótus Yoga".
--
-- Como usar no Workbench:
--   1. Rode as duas linhas de PREPARAÇÃO.
--   2. Na hora de cada pauta, clique dentro da consulta e aperte Ctrl + Enter.
-- Os números da página estão comentados acima de cada consulta.
-- =====================================================================

-- PREPARAÇÃO ----------------------------------------------------------
USE lotus_yoga;
SET @hoje = DATE('2026-11-26');



-- #####################################################################
-- PAUTA 1 · Joinville: a maior unidade está saudável?
-- #####################################################################

-- 11. Que parte dos alunos de cada unidade cancelou?
--     Esperado: Joinville 76,1% (258 de 339), bem acima das outras
--     (entre 56% e 58%). Blumenau 33,3%, mas é recente.
SELECT u.nome AS unidade,
       COUNT(DISTINCT a.id_aluno) AS alunos_que_passaram,
       COUNT(DISTINCT CASE WHEN a.status = 'cancelada' THEN a.id_aluno END) AS cancelaram,
       ROUND(100 * COUNT(DISTINCT CASE WHEN a.status = 'cancelada' THEN a.id_aluno END)
                 / COUNT(DISTINCT a.id_aluno), 1) AS taxa_cancelamento_pct
FROM assinatura a
JOIN unidade u ON u.id_unidade = a.id_unidade
GROUP BY u.nome
ORDER BY taxa_cancelamento_pct DESC;


-- #####################################################################
-- PAUTA 2 · Joinville: por que os alunos vão embora?
-- #####################################################################

-- 18. Qual é a nota média de cada instrutora?
--     (só quem tem 100 avaliações ou mais, para a média ser confiável)
--     Esperado: Helena 4,57 no topo ... Fernanda 3,37 em último,
--     bem abaixo de todas as outras (4,19 a 4,57). Fernanda dá aula
--     só em Joinville.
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


-- Provas que derrubam os outros palpites ---------------------------

-- Palpite "preço alto": Joinville tem o MENOR valor pago por aluno
-- 26. Qual é o valor médio que cada aluno paga por mês em cada unidade?
--     (outubro de 2026)
--     Esperado: São Bento do Sul R$ 258,31 (o maior, por causa dos planos
--     ilimitados) ... Joinville R$ 225,58 (o menor).
SELECT u.nome AS unidade,
       SUM(p.valor) AS receita_outubro,
       COUNT(DISTINCT a.id_aluno) AS alunos_pagantes,
       ROUND(SUM(p.valor) / COUNT(DISTINCT a.id_aluno), 2) AS valor_medio_por_aluno
FROM pagamento p
JOIN assinatura a ON a.id_assinatura = p.id_assinatura
JOIN unidade u    ON u.id_unidade    = a.id_unidade
WHERE p.data_pagamento BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY u.nome
ORDER BY valor_medio_por_aluno DESC;


-- Palpite "turmas lotadas": as aulas lotadas têm a MAIOR nota
-- 20. Turmas mais cheias recebem notas piores?
--     Agrupa cada aula pela lotação e compara a nota média.
--     Esperado: não. As aulas lotadas (90%+) têm a MAIOR nota (4,47).
--     A lotação não piora a avaliação; quem pesa é a instrutora.
SELECT CASE
         WHEN 100 * x.presentes / x.capacidade_max >= 90 THEN 'lotada (90% ou mais)'
         WHEN 100 * x.presentes / x.capacidade_max >= 60 THEN 'cheia (60% a 89%)'
         WHEN 100 * x.presentes / x.capacidade_max >= 30 THEN 'média (30% a 59%)'
         ELSE 'vazia (menos de 30%)'
       END AS lotacao,
       COUNT(*) AS aulas,
       SUM(x.avaliacoes) AS avaliacoes,
       ROUND(SUM(x.soma_notas) / SUM(x.avaliacoes), 2) AS nota_media
FROM (
    SELECT c.id_turma, c.data_aula, t.capacidade_max,
           COUNT(*)      AS presentes,
           COUNT(c.nota) AS avaliacoes,
           SUM(c.nota)   AS soma_notas
    FROM checkin c
    JOIN turma t ON t.id_turma = c.id_turma
    GROUP BY c.id_turma, c.data_aula, t.capacidade_max
) AS x
GROUP BY lotacao
ORDER BY MIN(x.presentes / x.capacidade_max) DESC;


-- Confirmação: 76% dos alunos da Fernanda cancelaram
-- 14. Os alunos que cancelaram faziam aula com quais instrutoras?
--     Esperado: Fernanda no topo, com 76% dos seus alunos tendo cancelado
--     (231 de 304). Camila, que também dá aula em Joinville, vem em segundo
--     (69%). As demais ficam entre 35% e 56%.
--     Junto com a pergunta 18, aponta a qualidade das aulas de Joinville.
SELECT pe.nome, pe.sobrenome,
       COUNT(DISTINCT c.id_aluno) AS alunos_atendidos,
       COUNT(DISTINCT CASE WHEN canc.id_aluno IS NOT NULL THEN c.id_aluno END) AS depois_cancelaram,
       ROUND(100 * COUNT(DISTINCT CASE WHEN canc.id_aluno IS NOT NULL THEN c.id_aluno END)
                 / COUNT(DISTINCT c.id_aluno), 1) AS pct_cancelaram
FROM checkin c
JOIN turma t   ON t.id_turma   = c.id_turma
JOIN pessoa pe ON pe.id_pessoa = t.id_instrutora
LEFT JOIN (
    SELECT DISTINCT id_aluno FROM assinatura WHERE status = 'cancelada'
) AS canc ON canc.id_aluno = c.id_aluno
GROUP BY t.id_instrutora, pe.nome, pe.sobrenome
ORDER BY pct_cancelaram DESC;


-- #####################################################################
-- PAUTA 3 · Blumenau: quanto falta para ela dar certo?
-- #####################################################################

-- 17. Quantos alunos ativos Blumenau precisaria para chegar à receita
--     média da rede?
--     Esperado: média da rede em outubro R$ 11.177,40; Blumenau R$ 3.196
--     com 14 alunos pagantes (ticket médio R$ 228,29). Precisaria de
--     49 alunos pagantes, ou seja, 35 a mais que hoje.
SELECT ROUND(AVG(r.receita), 2) AS receita_media_rede,
       SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.receita  END) AS receita_blumenau,
       SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.pagantes END) AS pagantes_blumenau,
       ROUND(SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.receita END)
           / SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.pagantes END), 2) AS ticket_medio_blumenau,
       CEIL(AVG(r.receita)
           / (SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.receita END)
            / SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.pagantes END))) AS alunos_necessarios,
       CEIL(AVG(r.receita)
           / (SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.receita END)
            / SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.pagantes END)))
       - SUM(CASE WHEN r.unidade = 'Lótus Blumenau' THEN r.pagantes END) AS faltam
FROM (
    SELECT u.nome AS unidade,
           SUM(p.valor) AS receita,
           COUNT(DISTINCT a.id_aluno) AS pagantes
    FROM pagamento p
    JOIN assinatura a ON a.id_assinatura = p.id_assinatura
    JOIN unidade u    ON u.id_unidade    = a.id_unidade
    WHERE p.data_pagamento BETWEEN '2026-10-01' AND '2026-10-31'
    GROUP BY u.nome
) AS r;


-- #####################################################################
-- CONCLUSÕES · outras perguntas que o banco respondeu
-- #####################################################################

-- 3. Qual unidade mais cresceu em alunos nos últimos meses?
--    Compara os alunos ativos de 6 meses atrás com os de hoje.
--    Esperado: Blumenau +8 (dobrou, de 8 para 16) ... Joinville -5
--    (é a maior, mas foi a única que encolheu: de 81 para 76).
SELECT u.nome AS unidade,
       COUNT(DISTINCT CASE WHEN DATE_SUB(@hoje, INTERVAL 6 MONTH)
                                BETWEEN a.data_inicio AND a.data_fim
                           THEN a.id_aluno END) AS ativos_6_meses_atras,
       COUNT(DISTINCT CASE WHEN @hoje BETWEEN a.data_inicio AND a.data_fim
                           THEN a.id_aluno END) AS ativos_hoje,
       COUNT(DISTINCT CASE WHEN @hoje BETWEEN a.data_inicio AND a.data_fim
                           THEN a.id_aluno END)
     - COUNT(DISTINCT CASE WHEN DATE_SUB(@hoje, INTERVAL 6 MONTH)
                                BETWEEN a.data_inicio AND a.data_fim
                           THEN a.id_aluno END) AS crescimento
FROM assinatura a
JOIN unidade u ON u.id_unidade = a.id_unidade
GROUP BY u.nome
ORDER BY crescimento DESC;


-- 7. Que parte das aulas desses alunos acontece fora da unidade deles?
--    Esperado: cerca de 1 em cada 3 aulas.
--    Rio Negrinho: 33,1% · São Bento do Sul: 32,3%
--    É a receita que hoje fica na unidade errada (problema 01).
SELECT um.nome AS unidade_da_matricula,
       COUNT(DISTINCT c.id_aluno) AS alunos,
       COUNT(*) AS checkins_total,
       SUM(t.id_unidade <> a.id_unidade) AS checkins_fora,
       ROUND(100 * SUM(t.id_unidade <> a.id_unidade) / COUNT(*), 1) AS pct_fora
FROM checkin c
JOIN turma t      ON t.id_turma = c.id_turma
JOIN assinatura a ON a.id_aluno = c.id_aluno
                 AND c.data_aula BETWEEN a.data_inicio AND a.data_fim
JOIN unidade um   ON um.id_unidade = a.id_unidade
WHERE c.id_aluno IN (
    SELECT c2.id_aluno
    FROM checkin c2
    JOIN turma t2      ON t2.id_turma = c2.id_turma
    JOIN assinatura a2 ON a2.id_aluno = c2.id_aluno
                      AND c2.data_aula BETWEEN a2.data_inicio AND a2.data_fim
    WHERE t2.id_unidade <> a2.id_unidade
)
GROUP BY um.nome
ORDER BY pct_fora DESC;


-- 9. Alguma instrutora está escalada em dois lugares no mesmo horário?
--    Auto-junção: a tabela turma é comparada com ela mesma.
--    Esperado: nenhum CONFLITO. Aparecem 5 casos de duas turmas no mesmo
--    dia, todos com folga. O mais delicado: Helena, na sexta, dá aula às 7h
--    em São Bento do Sul e às 18h em Rio Negrinho (600 min de intervalo).
SELECT pe.nome AS instrutora,
       ELT(t1.dia_semana, 'dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb') AS dia,
       u1.nome AS unidade_1, TIME_FORMAT(t1.hora_inicio, '%H:%i') AS inicio_1,
       u2.nome AS unidade_2, TIME_FORMAT(t2.hora_inicio, '%H:%i') AS inicio_2,
       (TIME_TO_SEC(t2.hora_inicio) - TIME_TO_SEC(t1.hora_inicio)) / 60
           - t1.duracao_min AS intervalo_min,
       CASE WHEN (TIME_TO_SEC(t2.hora_inicio) - TIME_TO_SEC(t1.hora_inicio)) / 60
                 < t1.duracao_min
            THEN 'CONFLITO' ELSE 'ok' END AS situacao
FROM turma t1
JOIN turma t2   ON t2.id_instrutora = t1.id_instrutora
               AND t2.dia_semana    = t1.dia_semana
               AND (t2.hora_inicio > t1.hora_inicio
                    OR (t2.hora_inicio = t1.hora_inicio AND t2.id_turma > t1.id_turma))
JOIN pessoa pe  ON pe.id_pessoa  = t1.id_instrutora
JOIN unidade u1 ON u1.id_unidade = t1.id_unidade
JOIN unidade u2 ON u2.id_unidade = t2.id_unidade
ORDER BY situacao, pe.nome, t1.dia_semana;


-- 13. Em qual mês de vida da matrícula o aluno costuma cancelar?
--     Esperado: o 1º mês é o mais crítico (83 cancelamentos, 54 deles em
--     Joinville). Os 3 primeiros meses concentram 43% de todos os
--     cancelamentos (204 de 474). Em Joinville, 145 dos 258 cancelamentos
--     acontecem nos 3 primeiros meses: o aluno desiste logo no começo.
SELECT CASE WHEN x.mes_de_vida >= 13 THEN '13º ou mais'
            ELSE CONCAT(x.mes_de_vida, 'º mês') END AS mes_do_cancelamento,
       COUNT(*) AS cancelamentos,
       SUM(x.unidade = 'Lótus Joinville') AS em_joinville
FROM (
    SELECT a.id_aluno, u.nome AS unidade,
           LEAST(TIMESTAMPDIFF(MONTH, MIN(a.data_inicio), MAX(a.data_fim)) + 1, 13) AS mes_de_vida
    FROM assinatura a
    JOIN unidade u ON u.id_unidade = a.id_unidade
    WHERE a.id_aluno IN (SELECT id_aluno FROM assinatura WHERE status = 'cancelada')
    GROUP BY a.id_aluno, u.nome
) AS x
GROUP BY x.mes_de_vida
ORDER BY x.mes_de_vida;


-- 21. Qual é a idade média dos alunos de cada unidade?
--     Esperado: São Bento do Sul ~50 anos (o público mais velho) ...
--     Jaraguá do Sul ~28 anos (o mais jovem). Confirma o perfil.
SELECT u.nome AS unidade,
       COUNT(DISTINCT a.id_aluno) AS alunos_ativos,
       ROUND(AVG(TIMESTAMPDIFF(YEAR, pe.data_nascimento, @hoje)), 1) AS idade_media,
       MIN(TIMESTAMPDIFF(YEAR, pe.data_nascimento, @hoje)) AS mais_novo,
       MAX(TIMESTAMPDIFF(YEAR, pe.data_nascimento, @hoje)) AS mais_velho
FROM assinatura a
JOIN pessoa pe ON pe.id_pessoa  = a.id_aluno
JOIN unidade u ON u.id_unidade  = a.id_unidade
WHERE a.status = 'ativa'
GROUP BY u.nome
ORDER BY idade_media DESC;


-- 27. Qual forma de pagamento é a mais usada?
--     Esperado: pix 56,6% · cartão 29,4% · boleto 9,4% · dinheiro 4,6%
SELECT p.forma,
       COUNT(*) AS pagamentos,
       ROUND(100 * COUNT(*) / (SELECT COUNT(*) FROM pagamento
                               WHERE data_pagamento IS NOT NULL), 1) AS pct,
       SUM(p.valor) AS valor_total
FROM pagamento p
WHERE p.data_pagamento IS NOT NULL
GROUP BY p.forma
ORDER BY pagamentos DESC;


-- (a pergunta 20, sobre lotação e nota, está na pauta 2)



-- #####################################################################
-- CONCLUSÕES · de onde vêm os números dos cartões das unidades
-- #####################################################################

-- São Bento do Sul: ocupação das turmas (95% a 100% às 7h)
-- 22. Qual é a ocupação de cada turma? Quais lotam e quais ficam vazias?
--     (últimos 90 dias)
--     Esperado: no topo, as manhãs de São Bento do Sul (95% a 100%) e as
--     18h de Jaraguá do Sul e Rio Negrinho. No fim, as turmas da manhã e
--     do almoço de Jaraguá do Sul (10% a 21%).
SELECT u.nome AS unidade, e.nome AS estilo,
       ELT(t.dia_semana, 'dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb') AS dia,
       TIME_FORMAT(t.hora_inicio, '%H:%i') AS horario,
       t.capacidade_max,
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


-- São Bento do Sul: metade dos alunos ativos no plano semestral
-- 4. Qual plano é o mais vendido em cada unidade?
--    vendas = assinaturas contratadas desde a abertura
--    alunos_hoje = quantos alunos estão nesse plano agora
--    Esperado: "Regular 12 aulas" lidera as vendas em quase todas;
--    em Blumenau lidera o "Essencial 8 aulas". Em São Bento do Sul,
--    metade dos alunos de hoje está no plano semestral (34 de 69).
SELECT u.nome  AS unidade,
       pl.nome AS plano,
       COUNT(*) AS vendas,
       SUM(a.status = 'ativa') AS alunos_hoje
FROM assinatura a
JOIN unidade u ON u.id_unidade = a.id_unidade
JOIN plano pl  ON pl.id_plano  = a.id_plano
GROUP BY u.nome, pl.nome
ORDER BY u.nome, vendas DESC;


-- Rio Negrinho: 52 alunos em mais de uma unidade
-- 6. Quantos alunos frequentam mais de uma unidade?
--    Esperado: 52 alunos (todos entre São Bento do Sul e Rio Negrinho).
--    A lista é encabeçada por José Oliveira, com 423 check-ins.
--    (A aluna "Camila Rocha" da lista tem o mesmo nome da instrutora,
--     mas é outra pessoa: veja que o id é diferente.)
SELECT pe.id_pessoa, pe.nome, pe.sobrenome,
       COUNT(DISTINCT t.id_unidade) AS unidades_frequentadas,
       GROUP_CONCAT(DISTINCT u.nome ORDER BY u.nome SEPARATOR ' + ') AS unidades,
       COUNT(*) AS checkins
FROM checkin c
JOIN turma t   ON t.id_turma   = c.id_turma
JOIN unidade u ON u.id_unidade = t.id_unidade
JOIN pessoa pe ON pe.id_pessoa = c.id_aluno
GROUP BY pe.id_pessoa, pe.nome, pe.sobrenome
HAVING COUNT(DISTINCT t.id_unidade) > 1
ORDER BY checkins DESC;

--    Só o total:
SELECT COUNT(*) AS alunos_em_mais_de_uma_unidade
FROM (
    SELECT c.id_aluno
    FROM checkin c
    JOIN turma t ON t.id_turma = c.id_turma
    GROUP BY c.id_aluno
    HAVING COUNT(DISTINCT t.id_unidade) > 1
) AS x;


-- Jaraguá do Sul: 813 check-ins às 18h contra 63 às 7h
-- 23. Quais horários são os mais procurados em cada unidade?
--     (check-ins dos últimos 90 dias)
--     Esperado: São Bento do Sul às 7h · Jaraguá do Sul às 18h (813, contra
--     63 às 7h) · Rio Negrinho às 18h · Joinville às 7h e 19h · Blumenau 18h30.
SELECT u.nome AS unidade,
       TIME_FORMAT(t.hora_inicio, '%H:%i') AS horario,
       COUNT(*) AS checkins
FROM checkin c
JOIN turma t   ON t.id_turma   = c.id_turma
JOIN unidade u ON u.id_unidade = t.id_unidade
WHERE c.data_aula >= DATE_SUB(@hoje, INTERVAL 90 DAY)
GROUP BY u.nome, t.hora_inicio
ORDER BY u.nome, checkins DESC;


-- Joinville: quem não aparece há 3 semanas (para a recepção ligar)
-- 12. Quais alunos ativos não aparecem há 3 semanas?
--     Esperado: 3 alunos (Blumenau, Jaraguá do Sul e Joinville),
--     candidatos a cancelar: a recepção deve entrar em contato.
SELECT pe.nome, pe.sobrenome, u.nome AS unidade, a.data_inicio,
       (SELECT MAX(c2.data_aula) FROM checkin c2
        WHERE c2.id_aluno = a.id_aluno) AS ultima_aula
FROM assinatura a
JOIN pessoa pe ON pe.id_pessoa = a.id_aluno
JOIN unidade u ON u.id_unidade = a.id_unidade
WHERE a.status = 'ativa'
  AND NOT EXISTS (
        SELECT 1
        FROM checkin c
        WHERE c.id_aluno  = a.id_aluno
          AND c.data_aula >= DATE_SUB(@hoje, INTERVAL 21 DAY)
  )
ORDER BY u.nome, pe.nome;
