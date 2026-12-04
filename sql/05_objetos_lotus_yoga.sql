-- =====================================================================
-- Rede Lótus Yoga · objetos do banco (itens 7 a 11)
--   7. VIEW          vw_painel_unidade
--   8. FUNÇÃO        fn_ocupacao_turma
--   8. PROCEDURE     sp_matricular_aluno  (usa transação: item 11)
--   9. TRIGGERS      trg_checkin_valida, trg_turma_sem_conflito
--  10. ÍNDICE        idx_checkin_data, com EXPLAIN antes e depois
--  11. TRANSAÇÃO     START TRANSACTION, COMMIT e ROLLBACK
--
-- Rodar DEPOIS do 01 e do 02.
--
-- Como usar no Workbench:
--   PARTE 1 cria os objetos: selecione a PARTE 1 inteira e clique no raio.
--   PARTE 2 são as demonstrações: rode um comando por vez (Ctrl + Enter).
--   Alguns comandos da PARTE 2 DEVEM dar erro: é a trigger funcionando.
--
-- Atenção: com a trigger de check-in criada, o arquivo 02 não pode ser
-- rodado de novo sozinho (os check-ins antigos seriam recusados).
-- Para recriar tudo, rode 01 → 02 → 05, nessa ordem.
-- =====================================================================

USE lotus_yoga;
SET NAMES utf8mb4;


-- #####################################################################
-- PARTE 1 · CRIAÇÃO DOS OBJETOS (selecione até o fim da PARTE 1 e rode)
-- #####################################################################

-- ---------------------------------------------------------------------
-- 7. VIEW · painel de cada unidade
-- Contexto: a dona da rede quer ver a situação das 5 unidades sem
-- escrever uma consulta complexa toda vez. A view guarda essa consulta
-- com um nome, e passa a ser usada como se fosse uma tabela.
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS vw_painel_unidade;

CREATE VIEW vw_painel_unidade AS
SELECT u.id_unidade,
       u.nome AS unidade,
       c.nome AS cidade,
       u.data_abertura,
       (SELECT COUNT(DISTINCT a.id_aluno) FROM assinatura a
         WHERE a.id_unidade = u.id_unidade AND a.status = 'ativa')        AS alunos_ativos,
       (SELECT COUNT(DISTINCT a.id_aluno) FROM assinatura a
         WHERE a.id_unidade = u.id_unidade)                               AS alunos_que_passaram,
       (SELECT ROUND(100 * COUNT(DISTINCT CASE WHEN a.status = 'cancelada' THEN a.id_aluno END)
                         / COUNT(DISTINCT a.id_aluno), 1)
          FROM assinatura a WHERE a.id_unidade = u.id_unidade)            AS taxa_cancelamento_pct,
       (SELECT ROUND(AVG(ch.nota), 2) FROM checkin ch
          JOIN turma t ON t.id_turma = ch.id_turma
         WHERE t.id_unidade = u.id_unidade)                               AS nota_media_aulas,
       (SELECT COALESCE(SUM(p.valor), 0) FROM pagamento p
          JOIN assinatura a ON a.id_assinatura = p.id_assinatura
         WHERE a.id_unidade = u.id_unidade AND p.data_pagamento IS NOT NULL) AS receita_total
FROM unidade u
JOIN cidade c ON c.id_cidade = u.id_cidade;


DELIMITER $$

-- ---------------------------------------------------------------------
-- 8a. FUNÇÃO · ocupação média de uma turma (%)
-- Contexto: saber se uma turma lota ou fica vazia é uma pergunta que se
-- repete (abrir turma nova, fechar horário vazio). A função devolve um
-- único número e pode ser usada dentro de qualquer SELECT.
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_ocupacao_turma $$

CREATE FUNCTION fn_ocupacao_turma(p_id_turma INT, p_dias INT, p_referencia DATE)
RETURNS DECIMAL(5,1)
READS SQL DATA
BEGIN
    DECLARE v_capacidade SMALLINT;
    DECLARE v_media      DECIMAL(8,2);

    SELECT capacidade_max INTO v_capacidade
    FROM turma
    WHERE id_turma = p_id_turma;

    SELECT AVG(x.presentes) INTO v_media
    FROM (
        SELECT data_aula, COUNT(*) AS presentes
        FROM checkin
        WHERE id_turma = p_id_turma
          AND data_aula BETWEEN DATE_SUB(p_referencia, INTERVAL p_dias DAY) AND p_referencia
        GROUP BY data_aula
    ) AS x;

    IF v_capacidade IS NULL OR v_media IS NULL THEN
        RETURN 0;
    END IF;

    RETURN ROUND(100 * v_media / v_capacidade, 1);
END $$


-- ---------------------------------------------------------------------
-- 8b. PROCEDURE · matrícula completa de um aluno novo (com transação)
-- Contexto: matricular alguém mexe em 4 tabelas (pessoa, aluno,
-- assinatura e pagamento). Ou tudo é gravado, ou nada é: se qualquer
-- passo falhar (CPF repetido, plano inexistente), a transação é desfeita
-- e o banco não fica com uma matrícula pela metade.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_matricular_aluno $$

CREATE PROCEDURE sp_matricular_aluno(
    IN  p_nome           VARCHAR(60),
    IN  p_sobrenome      VARCHAR(100),
    IN  p_cpf            CHAR(11),
    IN  p_email          VARCHAR(120),
    IN  p_nascimento     DATE,
    IN  p_id_unidade     INT,
    IN  p_id_plano       INT,
    IN  p_inicio         DATE,
    OUT p_id_assinatura  INT
)
BEGIN
    DECLARE v_id_pessoa INT;
    DECLARE v_preco     DECIMAL(8,2);
    DECLARE v_aulas     TINYINT;
    DECLARE v_meses     TINYINT;
    DECLARE i           INT DEFAULT 1;

    -- Se qualquer comando abaixo der erro: desfaz tudo e repassa o erro
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SELECT preco, aulas_por_mes, duracao_meses
      INTO v_preco, v_aulas, v_meses
    FROM plano
    WHERE id_plano = p_id_plano;

    IF v_preco IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Matrícula recusada: plano inexistente.';
    END IF;

    START TRANSACTION;

        INSERT INTO pessoa (nome, sobrenome, cpf, email, data_nascimento)
        VALUES (p_nome, p_sobrenome, p_cpf, p_email, p_nascimento);

        SET v_id_pessoa = LAST_INSERT_ID();

        INSERT INTO aluno (id_pessoa, data_cadastro, como_conheceu)
        VALUES (v_id_pessoa, p_inicio, NULL);

        INSERT INTO assinatura (id_aluno, id_plano, id_unidade, data_inicio, data_fim,
                                status, creditos_restantes)
        VALUES (v_id_pessoa, p_id_plano, p_id_unidade, p_inicio,
                DATE_SUB(DATE_ADD(p_inicio, INTERVAL v_meses MONTH), INTERVAL 1 DAY),
                'ativa', v_aulas * v_meses);      -- NULL quando o plano é ilimitado

        SET p_id_assinatura = LAST_INSERT_ID();

        WHILE i <= v_meses DO
            INSERT INTO pagamento (id_assinatura, num_parcela, valor, data_vencimento)
            VALUES (p_id_assinatura, i, v_preco, DATE_ADD(p_inicio, INTERVAL i - 1 MONTH));
            SET i = i + 1;
        END WHILE;

    COMMIT;
END $$


-- ---------------------------------------------------------------------
-- 9a. TRIGGER · regra de integridade no check-in
-- Contexto: a recepção não pode registrar presença de quem está com o
-- plano vencido ou sem créditos (antes, isso era controlado no caderno).
-- A trigger roda sozinha ANTES de cada INSERT em checkin:
--   - recusa se a turma não acontece nesse dia da semana;
--   - recusa se o aluno não tem assinatura ativa na data;
--   - recusa se os créditos acabaram;
--   - se estiver tudo certo, desconta 1 crédito da assinatura.
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_checkin_valida $$

CREATE TRIGGER trg_checkin_valida
BEFORE INSERT ON checkin
FOR EACH ROW
BEGIN
    DECLARE v_dia        TINYINT;
    DECLARE v_assinatura INT;
    DECLARE v_creditos   SMALLINT;

    SELECT dia_semana INTO v_dia
    FROM turma
    WHERE id_turma = NEW.id_turma;

    IF v_dia <> DAYOFWEEK(NEW.data_aula) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Check-in recusado: a turma não acontece nesse dia da semana.';
    END IF;

    SELECT id_assinatura, creditos_restantes
      INTO v_assinatura, v_creditos
    FROM assinatura
    WHERE id_aluno = NEW.id_aluno
      AND status = 'ativa'
      AND NEW.data_aula BETWEEN data_inicio AND data_fim
    ORDER BY data_inicio DESC
    LIMIT 1;

    IF v_assinatura IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Check-in recusado: o aluno não tem assinatura ativa nessa data.';
    ELSEIF v_creditos IS NOT NULL AND v_creditos <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Check-in recusado: os créditos do plano acabaram.';
    ELSEIF v_creditos IS NOT NULL THEN
        UPDATE assinatura
        SET creditos_restantes = creditos_restantes - 1
        WHERE id_assinatura = v_assinatura;
    END IF;
END $$


-- ---------------------------------------------------------------------
-- 9b. TRIGGER · problema 02: instrutora em dois lugares ao mesmo tempo
-- Contexto: uma instrutora já foi escalada em Jaraguá e Joinville no
-- mesmo horário. A trigger impede cadastrar uma turma que se sobrepõe a
-- outra da mesma instrutora no mesmo dia.
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_turma_sem_conflito $$

CREATE TRIGGER trg_turma_sem_conflito
BEFORE INSERT ON turma
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1
        FROM turma t
        WHERE t.id_instrutora = NEW.id_instrutora
          AND t.dia_semana    = NEW.dia_semana
          AND NEW.hora_inicio < ADDTIME(t.hora_inicio, SEC_TO_TIME(t.duracao_min * 60))
          AND t.hora_inicio   < ADDTIME(NEW.hora_inicio, SEC_TO_TIME(NEW.duracao_min * 60))
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Turma recusada: a instrutora já tem aula nesse horário.';
    END IF;
END $$

DELIMITER ;

-- ######################### FIM DA PARTE 1 ############################



-- #####################################################################
-- PARTE 2 · DEMONSTRAÇÕES (um comando por vez, com Ctrl + Enter)
-- #####################################################################

SET @hoje = DATE('2026-11-26');   -- uma quinta-feira


-- ---------------------------------------------------------------------
-- 7. Usando a VIEW: o painel vira um SELECT simples
--    Esperado: Joinville com a maior taxa de cancelamento (76,1%)
--    e a menor nota média das aulas (3,65).
-- ---------------------------------------------------------------------
SELECT * FROM vw_painel_unidade
ORDER BY taxa_cancelamento_pct DESC;


-- ---------------------------------------------------------------------
-- 8a. Usando a FUNÇÃO dentro de um SELECT
--     Esperado: as manhãs de São Bento do Sul perto de 100%.
-- ---------------------------------------------------------------------
SELECT u.nome AS unidade,
       ELT(t.dia_semana, 'dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb') AS dia,
       TIME_FORMAT(t.hora_inicio, '%H:%i') AS horario,
       fn_ocupacao_turma(t.id_turma, 90, @hoje) AS ocupacao_pct
FROM turma t
JOIN unidade u ON u.id_unidade = t.id_unidade
ORDER BY ocupacao_pct DESC;


-- ---------------------------------------------------------------------
-- 8b + 11. PROCEDURE com transação: COMMIT
--     Matricula a Clara em Blumenau, no plano Regular 12 aulas.
--     Grava pessoa, aluno, assinatura e a parcela de uma vez só.
-- ---------------------------------------------------------------------
CALL sp_matricular_aluno('Clara', 'Teste', '52998224725', 'clara.teste@email.com',
                         '1995-04-10', 5, 2, @hoje, @nova_assinatura);

SELECT @nova_assinatura;

SELECT a.*, pe.nome, pe.sobrenome
FROM assinatura a
JOIN pessoa pe ON pe.id_pessoa = a.id_aluno
WHERE a.id_assinatura = @nova_assinatura;

SELECT * FROM pagamento WHERE id_assinatura = @nova_assinatura;


-- ---------------------------------------------------------------------
-- 8b + 11. PROCEDURE com transação: ROLLBACK automático
--     Mesma matrícula de novo: o CPF já existe, o INSERT em pessoa falha,
--     o handler faz ROLLBACK e o erro aparece. Nada fica pela metade.
--     Esperado: erro "Duplicate entry '52998224725' for key ..."
-- ---------------------------------------------------------------------
CALL sp_matricular_aluno('Clara', 'Repetida', '52998224725', 'outra@email.com',
                         '1995-04-10', 5, 2, @hoje, @tentativa);

-- Confere: continua existindo só UMA Clara
SELECT COUNT(*) AS pessoas_com_esse_cpf FROM pessoa WHERE cpf = '52998224725';


-- ---------------------------------------------------------------------
-- 11. TRANSAÇÃO manual: START TRANSACTION ... ROLLBACK
--     Situação: a recepção começou a cancelar a matrícula da Clara por
--     engano. Dentro da transação as mudanças existem; o ROLLBACK desfaz.
-- ---------------------------------------------------------------------
START TRANSACTION;

UPDATE assinatura
SET status = 'cancelada', data_fim = @hoje
WHERE id_assinatura = @nova_assinatura;

DELETE FROM pagamento
WHERE id_assinatura = @nova_assinatura
  AND data_pagamento IS NULL;

-- Dentro da transação: aparece cancelada e sem parcelas
SELECT status, data_fim FROM assinatura WHERE id_assinatura = @nova_assinatura;
SELECT COUNT(*) AS parcelas FROM pagamento WHERE id_assinatura = @nova_assinatura;

ROLLBACK;

-- Depois do ROLLBACK: voltou a ficar ativa e com a parcela
SELECT status, data_fim FROM assinatura WHERE id_assinatura = @nova_assinatura;
SELECT COUNT(*) AS parcelas FROM pagamento WHERE id_assinatura = @nova_assinatura;


-- ---------------------------------------------------------------------
-- 11. TRANSAÇÃO manual: START TRANSACTION ... COMMIT
--     A Clara pagou a primeira parcela: grava de verdade.
-- ---------------------------------------------------------------------
START TRANSACTION;

UPDATE pagamento
SET data_pagamento = @hoje, forma = 'pix'
WHERE id_assinatura = @nova_assinatura AND num_parcela = 1;

COMMIT;

SELECT * FROM pagamento WHERE id_assinatura = @nova_assinatura;


-- ---------------------------------------------------------------------
-- 9a. TRIGGER de check-in: caso que passa
--     Clara faz a aula de quinta às 18h30 em Blumenau.
--     Esperado: o check-in entra e os créditos caem de 12 para 11.
-- ---------------------------------------------------------------------
SELECT id_turma INTO @turma_bnu
FROM turma
WHERE id_unidade = 5 AND dia_semana = DAYOFWEEK(@hoje)
LIMIT 1;

SELECT creditos_restantes AS antes FROM assinatura WHERE id_assinatura = @nova_assinatura;

SELECT id_aluno INTO @clara
FROM assinatura
WHERE id_assinatura = @nova_assinatura;

INSERT INTO checkin (id_aluno, id_turma, data_aula, data_hora_entrada)
VALUES (@clara, @turma_bnu, @hoje, TIMESTAMP(@hoje, '18:20:00'));

SELECT creditos_restantes AS depois FROM assinatura WHERE id_assinatura = @nova_assinatura;


-- ---------------------------------------------------------------------
-- 9a. TRIGGER de check-in: caso recusado
--     Um aluno que já cancelou tenta fazer check-in.
--     Esperado: ERRO "Check-in recusado: o aluno não tem assinatura
--     ativa nessa data."
-- ---------------------------------------------------------------------
SELECT id_aluno INTO @aluno_sem_plano
FROM assinatura
GROUP BY id_aluno
HAVING SUM(status = 'ativa') = 0
ORDER BY id_aluno
LIMIT 1;

INSERT INTO checkin (id_aluno, id_turma, data_aula, data_hora_entrada)
VALUES (@aluno_sem_plano, @turma_bnu, @hoje, TIMESTAMP(@hoje, '18:25:00'));


-- ---------------------------------------------------------------------
-- 9b. TRIGGER de turma: conflito de horário
--     Fernanda (id 6) já dá aula às 7h de segunda em Joinville.
--     Tentar outra turma dela às 7h30 de segunda em Jaraguá do Sul.
--     Esperado: ERRO "Turma recusada: a instrutora já tem aula nesse horário."
-- ---------------------------------------------------------------------
INSERT INTO turma (id_unidade, id_estilo, id_instrutora, dia_semana, hora_inicio, duracao_min, capacidade_max)
VALUES (3, 1, 6, 2, '07:30:00', 60, 16);


-- ---------------------------------------------------------------------
-- 10. ÍNDICE · antes e depois
-- Contexto: a consulta "quais alunos não aparecem há 3 semanas" filtra o
-- checkin, a maior tabela (39 mil linhas), pela data da aula. A chave
-- primária começa por id_aluno, então não ajuda a buscar por data.
-- ---------------------------------------------------------------------

-- Antes: type = ALL (lê a tabela inteira, cerca de 39 mil linhas)
EXPLAIN
SELECT * FROM checkin
WHERE data_aula >= DATE_SUB(@hoje, INTERVAL 21 DAY);

CREATE INDEX idx_checkin_data ON checkin (data_aula);

-- Depois: type = range, key = idx_checkin_data (só ~1.150 linhas)
EXPLAIN
SELECT * FROM checkin
WHERE data_aula >= DATE_SUB(@hoje, INTERVAL 21 DAY);

-- Opcional: mostra o tempo real de execução
EXPLAIN ANALYZE
SELECT * FROM checkin
WHERE data_aula >= DATE_SUB(@hoje, INTERVAL 21 DAY);

-- Para repetir a demonstração, apague o índice antes:
-- DROP INDEX idx_checkin_data ON checkin;
