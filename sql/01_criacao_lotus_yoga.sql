-- =====================================================================
-- Rede Lótus Yoga · criação do banco lotus_yoga (DDL completo, 12 tabelas)
-- MySQL 8.0.16 ou mais novo (testado para a versão 26.7)
-- Este script recria o banco do zero: APAGA as tabelas existentes.
-- =====================================================================

SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS lotus_yoga
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE lotus_yoga;

-- Remove na ordem inversa das dependências
DROP TABLE IF EXISTS checkin, pagamento, assinatura, turma, telefone,
                     aluno, instrutora, pessoa, plano, estilo, unidade, cidade;

-- ---------------------------------------------------------------------
-- 1. CIDADE
CREATE TABLE cidade (
    id_cidade  INT          NOT NULL AUTO_INCREMENT,
    nome       VARCHAR(100) NOT NULL,
    uf         CHAR(2)      NOT NULL,
    CONSTRAINT pk_cidade PRIMARY KEY (id_cidade)
);

-- 2. UNIDADE (criada com "perfil", removido depois pelo ALTER TABLE)
CREATE TABLE unidade (
    id_unidade     INT          NOT NULL AUTO_INCREMENT,
    id_cidade      INT          NOT NULL,
    nome           VARCHAR(100) NOT NULL,
    logradouro     VARCHAR(150) NOT NULL,
    numero         VARCHAR(10)  NOT NULL,
    bairro         VARCHAR(80)  NOT NULL,
    cep            CHAR(8)      NOT NULL,
    data_abertura  DATE         NOT NULL,
    perfil         VARCHAR(255),
    CONSTRAINT pk_unidade PRIMARY KEY (id_unidade),
    CONSTRAINT fk_unidade_cidade FOREIGN KEY (id_cidade)
        REFERENCES cidade (id_cidade)
);

-- 3. PESSOA (superclasse)
CREATE TABLE pessoa (
    id_pessoa        INT          NOT NULL AUTO_INCREMENT,
    nome             VARCHAR(60)  NOT NULL,
    sobrenome        VARCHAR(100) NOT NULL,
    cpf              CHAR(11)     NOT NULL,
    email            VARCHAR(120) NOT NULL,
    data_nascimento  DATE         NOT NULL,
    logradouro       VARCHAR(150),
    numero           VARCHAR(10),
    bairro           VARCHAR(80),
    cep              CHAR(8),
    CONSTRAINT pk_pessoa PRIMARY KEY (id_pessoa),
    CONSTRAINT uq_pessoa_cpf UNIQUE (cpf),
    CONSTRAINT uq_pessoa_email UNIQUE (email)
);

-- 4. ALUNO (subclasse de pessoa)
CREATE TABLE aluno (
    id_pessoa      INT         NOT NULL,
    data_cadastro  DATE        NOT NULL,
    como_conheceu  VARCHAR(50),
    CONSTRAINT pk_aluno PRIMARY KEY (id_pessoa),
    CONSTRAINT fk_aluno_pessoa FOREIGN KEY (id_pessoa)
        REFERENCES pessoa (id_pessoa)
        ON DELETE CASCADE
);

-- 5. INSTRUTORA (subclasse de pessoa)
CREATE TABLE instrutora (
    id_pessoa              INT         NOT NULL,
    registro_profissional  VARCHAR(30) NOT NULL,
    data_contratacao       DATE        NOT NULL,
    biografia              TEXT,
    CONSTRAINT pk_instrutora PRIMARY KEY (id_pessoa),
    CONSTRAINT uq_instrutora_registro UNIQUE (registro_profissional),
    CONSTRAINT fk_instrutora_pessoa FOREIGN KEY (id_pessoa)
        REFERENCES pessoa (id_pessoa)
        ON DELETE CASCADE
);

-- 6. TELEFONE (atributo multivalorado de pessoa)
CREATE TABLE telefone (
    id_pessoa  INT          NOT NULL,
    numero     VARCHAR(15)  NOT NULL,
    tipo       ENUM('celular', 'fixo', 'whatsapp') NOT NULL DEFAULT 'celular',
    CONSTRAINT pk_telefone PRIMARY KEY (id_pessoa, numero),
    CONSTRAINT fk_telefone_pessoa FOREIGN KEY (id_pessoa)
        REFERENCES pessoa (id_pessoa) ON DELETE CASCADE
);

-- 7. ESTILO
CREATE TABLE estilo (
    id_estilo  INT          NOT NULL AUTO_INCREMENT,
    nome       VARCHAR(50)  NOT NULL,
    nivel      ENUM('iniciante', 'intermediario', 'avancado') NOT NULL,
    CONSTRAINT pk_estilo PRIMARY KEY (id_estilo),
    CONSTRAINT uq_estilo_nome UNIQUE (nome)
);

-- 8. TURMA
CREATE TABLE turma (
    id_turma        INT       NOT NULL AUTO_INCREMENT,
    id_unidade      INT       NOT NULL,
    id_estilo       INT       NOT NULL,
    id_instrutora   INT       NOT NULL,
    dia_semana      TINYINT   NOT NULL,            -- 1 = domingo ... 7 = sábado
    hora_inicio     TIME      NOT NULL,
    duracao_min     SMALLINT  NOT NULL DEFAULT 60,
    capacidade_max  SMALLINT  NOT NULL,
    CONSTRAINT pk_turma PRIMARY KEY (id_turma),
    CONSTRAINT fk_turma_unidade    FOREIGN KEY (id_unidade)    REFERENCES unidade (id_unidade),
    CONSTRAINT fk_turma_estilo     FOREIGN KEY (id_estilo)     REFERENCES estilo (id_estilo),
    CONSTRAINT fk_turma_instrutora FOREIGN KEY (id_instrutora) REFERENCES instrutora (id_pessoa),
    CONSTRAINT chk_turma_dia        CHECK (dia_semana BETWEEN 1 AND 7),
    CONSTRAINT chk_turma_duracao    CHECK (duracao_min BETWEEN 30 AND 180),
    CONSTRAINT chk_turma_capacidade CHECK (capacidade_max > 0)
);

-- 9. CHECKIN (relacionamento N:M entre aluno e turma)
CREATE TABLE checkin (
    id_aluno           INT       NOT NULL,
    id_turma           INT       NOT NULL,
    data_aula          DATE      NOT NULL,
    data_hora_entrada  DATETIME  NOT NULL,
    nota               TINYINT   NULL,              -- avaliação opcional da aula
    CONSTRAINT pk_checkin PRIMARY KEY (id_aluno, id_turma, data_aula),
    CONSTRAINT fk_checkin_aluno FOREIGN KEY (id_aluno) REFERENCES aluno (id_pessoa),
    CONSTRAINT fk_checkin_turma FOREIGN KEY (id_turma) REFERENCES turma (id_turma),
    CONSTRAINT chk_checkin_nota CHECK (nota BETWEEN 1 AND 5)
);

-- 10. PLANO
CREATE TABLE plano (
    id_plano       INT           NOT NULL AUTO_INCREMENT,
    nome           VARCHAR(60)   NOT NULL,
    preco          DECIMAL(8,2)  NOT NULL,          -- valor mensal
    aulas_por_mes  TINYINT       NULL,              -- NULL = ilimitado
    duracao_meses  TINYINT       NOT NULL,
    CONSTRAINT pk_plano PRIMARY KEY (id_plano),
    CONSTRAINT uq_plano_nome UNIQUE (nome),
    CONSTRAINT chk_plano_preco   CHECK (preco > 0),
    CONSTRAINT chk_plano_duracao CHECK (duracao_meses > 0),
    CONSTRAINT chk_plano_aulas   CHECK (aulas_por_mes IS NULL OR aulas_por_mes > 0)
);

-- 11. ASSINATURA
CREATE TABLE assinatura (
    id_assinatura       INT       NOT NULL AUTO_INCREMENT,
    id_aluno            INT       NOT NULL,
    id_plano            INT       NOT NULL,
    id_unidade          INT       NOT NULL,         -- unidade da matrícula
    data_inicio         DATE      NOT NULL,
    data_fim            DATE      NOT NULL,
    status              ENUM('ativa', 'cancelada', 'encerrada') NOT NULL DEFAULT 'ativa',
    creditos_restantes  SMALLINT  NULL,             -- NULL = plano ilimitado
    CONSTRAINT pk_assinatura PRIMARY KEY (id_assinatura),
    CONSTRAINT fk_assinatura_aluno   FOREIGN KEY (id_aluno)   REFERENCES aluno (id_pessoa),
    CONSTRAINT fk_assinatura_plano   FOREIGN KEY (id_plano)   REFERENCES plano (id_plano),
    CONSTRAINT fk_assinatura_unidade FOREIGN KEY (id_unidade) REFERENCES unidade (id_unidade),
    CONSTRAINT chk_assinatura_datas    CHECK (data_fim >= data_inicio),
    CONSTRAINT chk_assinatura_creditos CHECK (creditos_restantes IS NULL OR creditos_restantes >= 0)
);

-- 12. PAGAMENTO (entidade fraca de assinatura)
CREATE TABLE pagamento (
    id_assinatura    INT           NOT NULL,
    num_parcela      TINYINT       NOT NULL,
    valor            DECIMAL(8,2)  NOT NULL,
    data_vencimento  DATE          NOT NULL,
    data_pagamento   DATE          NULL,            -- NULL = em aberto
    forma            ENUM('pix', 'cartao', 'boleto', 'dinheiro') NULL,
    CONSTRAINT pk_pagamento PRIMARY KEY (id_assinatura, num_parcela),
    CONSTRAINT fk_pagamento_assinatura FOREIGN KEY (id_assinatura)
        REFERENCES assinatura (id_assinatura) ON DELETE CASCADE,
    CONSTRAINT chk_pagamento_valor   CHECK (valor > 0),
    CONSTRAINT chk_pagamento_parcela CHECK (num_parcela > 0),
    CONSTRAINT chk_pagamento_quitado CHECK (
        (data_pagamento IS NULL AND forma IS NULL) OR
        (data_pagamento IS NOT NULL AND forma IS NOT NULL)
    )
);

-- ---------------------------------------------------------------------
-- Evolução do esquema (ALTER TABLE)

-- O perfil da unidade é um atributo derivado: sai dos dados, não é digitado
ALTER TABLE unidade DROP COLUMN perfil;

ALTER TABLE cidade
    ADD CONSTRAINT uq_cidade_nome_uf UNIQUE (nome, uf),
    ADD CONSTRAINT chk_cidade_uf CHECK (CHAR_LENGTH(uf) = 2);

ALTER TABLE unidade
    ADD CONSTRAINT chk_unidade_cep CHECK (CHAR_LENGTH(cep) = 8);

ALTER TABLE pessoa
    ADD CONSTRAINT chk_pessoa_cpf   CHECK (CHAR_LENGTH(cpf) = 11),
    ADD CONSTRAINT chk_pessoa_email CHECK (email LIKE '%_@_%._%');

SHOW TABLES;
