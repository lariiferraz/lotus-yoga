-- =====================================================================
-- Rede Lótus Yoga · consultas que respondem às perguntas de análise
-- 27 perguntas, organizadas por problema.
--
-- Como usar no Workbench:
--   1. Rode primeiro as duas linhas do bloco "PREPARAÇÃO".
--   2. Depois, clique dentro de uma consulta e aperte Ctrl + Enter
--      para ver só o resultado dela.
--
-- Embaixo de cada pergunta está o que o resultado deve mostrar.
-- Se você rodou o arquivo 03 (UPDATE), uma parcela em aberto foi paga,
-- então os números de parcelas vencidas podem mudar em 1.
-- =====================================================================


-- PREPARAÇÃO ----------------------------------------------------------
USE lotus_yoga;
SET NAMES utf8mb4;
SET @hoje = DATE('2026-11-26');   -- data de referência dos dados


-- =====================================================================
-- VISÃO GERAL DA REDE
-- =====================================================================

-- 1. Quantos alunos ativos cada unidade tem hoje?
--    Esperado: Joinville 76 · São Bento do Sul 69 · Jaraguá do Sul 53
--              Rio Negrinho 31 · Blumenau 16
SELECT u.nome AS unidade,
       COUNT(DISTINCT a.id_aluno) AS alunos_ativos
FROM assinatura a
JOIN unidade u ON u.id_unidade = a.id_unidade
WHERE a.status = 'ativa'
  AND @hoje BETWEEN a.data_inicio AND a.data_fim
GROUP BY u.nome
ORDER BY alunos_ativos DESC;


-- 2. Qual é a receita mensal de cada unidade nos últimos 6 meses?
--    Esperado: de junho a novembro, Joinville em primeiro todos os meses
--    (R$ 17 a 19 mil) e Blumenau em último (R$ 2 a 3,2 mil).
--    Novembro é menor porque o mês ainda não terminou.
SELECT DATE_FORMAT(p.data_pagamento, '%Y-%m') AS mes,
       u.nome AS unidade,
       SUM(p.valor) AS receita
FROM pagamento p
JOIN assinatura a ON a.id_assinatura = p.id_assinatura
JOIN unidade u    ON u.id_unidade    = a.id_unidade
WHERE p.data_pagamento >= DATE_FORMAT(DATE_SUB(@hoje, INTERVAL 5 MONTH), '%Y-%m-01')
GROUP BY mes, u.nome
ORDER BY mes, receita DESC;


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


-- =====================================================================
-- P01 · O ALUNO QUE "VIAJA"
-- =====================================================================

-- 5. Quantos check-ins são feitos numa unidade diferente da matrícula?
--    Esperado: só entre as vizinhas.
--    São Bento do Sul -> Rio Negrinho: 20 alunos, 933 check-ins
--    Rio Negrinho -> São Bento do Sul: 32 alunos, 846 check-ins
SELECT um.nome AS unidade_da_matricula,
       ua.nome AS unidade_da_aula,
       COUNT(DISTINCT c.id_aluno) AS alunos,
       COUNT(*) AS checkins
FROM checkin c
JOIN turma t      ON t.id_turma  = c.id_turma
JOIN assinatura a ON a.id_aluno  = c.id_aluno
                 AND c.data_aula BETWEEN a.data_inicio AND a.data_fim
JOIN unidade um   ON um.id_unidade = a.id_unidade
JOIN unidade ua   ON ua.id_unidade = t.id_unidade
WHERE t.id_unidade <> a.id_unidade
GROUP BY um.nome, ua.nome
ORDER BY checkins DESC;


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


-- =====================================================================
-- P02 · AGENDA DAS INSTRUTORAS
-- =====================================================================

-- 8. Quantas turmas e horas por semana cada instrutora dá, e onde?
--    Esperado: Fernanda dá 8 h/semana, todas em Joinville (a maior carga).
--    Camila divide 3 h em Jaraguá do Sul e 2 h em Joinville.
--    Helena divide 6 h em São Bento do Sul e 1 h em Rio Negrinho.
SELECT pe.nome, pe.sobrenome,
       u.nome AS unidade,
       COUNT(*) AS turmas_por_semana,
       ROUND(SUM(t.duracao_min) / 60, 1) AS horas_por_semana
FROM turma t
JOIN pessoa pe ON pe.id_pessoa  = t.id_instrutora
JOIN unidade u ON u.id_unidade  = t.id_unidade
GROUP BY t.id_instrutora, pe.nome, pe.sobrenome, u.nome
ORDER BY pe.nome, horas_por_semana DESC;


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


-- =====================================================================
-- P03 · RETENÇÃO
-- =====================================================================

-- 10. Quanto tempo, em média, um aluno fica em cada unidade?
--     Esperado: São Bento do Sul 13,8 meses · Rio Negrinho 8,9
--               Jaraguá do Sul 7,5 · Joinville 3,6 · Blumenau 2,8
--     (Blumenau é nova, então ainda não teve tempo de ter alunos antigos.)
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


-- =====================================================================
-- P04 · VIABILIDADE DE BLUMENAU
-- =====================================================================

-- 15. Quais unidades ficaram abaixo da média de receita em outubro?
--     Esperado: Blumenau (R$ 3.196) e Rio Negrinho (R$ 7.437).
--     A média da rede em outubro foi R$ 11.177,40.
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


-- 16. Como foram os 6 primeiros meses de Blumenau comparados às outras?
--     Cada unidade é comparada pelo seu próprio "mês de vida" (mês 1 =
--     mês da abertura), e não pelo calendário.
--     Esperado (total dos 6 primeiros meses):
--     Joinville R$ 91.570 · Jaraguá do Sul R$ 33.068 · São Bento do Sul R$ 21.540
--     Blumenau R$ 10.711 · Rio Negrinho R$ 9.625
--     Blumenau começou melhor que Rio Negrinho, mas quase não cresceu do
--     mês 1 (R$ 1.453) ao mês 6 (R$ 2.041).
SELECT x.unidade,
       SUM(CASE WHEN x.mes_de_vida = 1 THEN x.valor ELSE 0 END) AS mes_1,
       SUM(CASE WHEN x.mes_de_vida = 2 THEN x.valor ELSE 0 END) AS mes_2,
       SUM(CASE WHEN x.mes_de_vida = 3 THEN x.valor ELSE 0 END) AS mes_3,
       SUM(CASE WHEN x.mes_de_vida = 4 THEN x.valor ELSE 0 END) AS mes_4,
       SUM(CASE WHEN x.mes_de_vida = 5 THEN x.valor ELSE 0 END) AS mes_5,
       SUM(CASE WHEN x.mes_de_vida = 6 THEN x.valor ELSE 0 END) AS mes_6,
       SUM(x.valor) AS total_6_meses
FROM (
    SELECT u.nome AS unidade, u.data_abertura, p.valor,
           TIMESTAMPDIFF(MONTH, u.data_abertura, p.data_pagamento) + 1 AS mes_de_vida
    FROM pagamento p
    JOIN assinatura a ON a.id_assinatura = p.id_assinatura
    JOIN unidade u    ON u.id_unidade    = a.id_unidade
    WHERE p.data_pagamento IS NOT NULL
) AS x
WHERE x.mes_de_vida <= 6
GROUP BY x.unidade, x.data_abertura
ORDER BY x.data_abertura;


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


-- =====================================================================
-- P06 · QUALIDADE DAS AULAS
-- =====================================================================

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


-- 19. Qual estilo de yoga é o mais bem avaliado?
--     Esperado: Ashtanga 4,42 (mas só 33 avaliações) e Hatha 4,34
--     (7.524 avaliações). Yin é o pior, com 3,95.
SELECT e.nome AS estilo,
       COUNT(c.nota) AS avaliacoes,
       ROUND(AVG(c.nota), 2) AS nota_media
FROM checkin c
JOIN turma t  ON t.id_turma  = c.id_turma
JOIN estilo e ON e.id_estilo = t.id_estilo
WHERE c.nota IS NOT NULL
GROUP BY e.nome
ORDER BY nota_media DESC;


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


-- =====================================================================
-- PERFIL DAS UNIDADES
-- =====================================================================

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


-- 24. Como os alunos conheceram cada unidade?
--     Esperado: Instagram em primeiro em todas, seguido de indicação de
--     amigo. "Empresa parceira" só aparece em Jaraguá do Sul (12 alunos).
SELECT u.nome AS unidade,
       al.como_conheceu,
       COUNT(DISTINCT al.id_pessoa) AS alunos
FROM aluno al
JOIN assinatura a ON a.id_aluno   = al.id_pessoa
JOIN unidade u    ON u.id_unidade = a.id_unidade
GROUP BY u.nome, al.como_conheceu
ORDER BY u.nome, alunos DESC;


-- =====================================================================
-- FINANCEIRO
-- =====================================================================

-- 25. Quais parcelas estão vencidas e em aberto?
--     Esperado: 44 parcelas (43 se você rodou o UPDATE do arquivo 03),
--     a mais antiga vencida há 11 dias.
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
