# Rede Lótus Yoga · Projeto final de Banco de Dados

Banco de dados de uma rede fictícia de estúdios de yoga com 5 unidades em Santa Catarina:
São Bento do Sul (matriz, 2023), Rio Negrinho (2024), Jaraguá do Sul (2024), Joinville (2025)
e Blumenau (2026).

O projeto foi apresentado como uma **reunião do conselho da rede**. Cada unidade tinha um problema
que ninguém conseguia comprovar, e o banco `lotus_yoga` foi a solução: as perguntas da reunião
foram respondidas com consultas SQL sobre os dados.

- **SGBD:** MySQL 8 (scripts rodados no MySQL Workbench)
- **Aplicação:** Python 3 com `mysql-connector-python`
- **Frontend (apresentação):** página interativa em HTML, CSS e JavaScript ([abrir online](https://claude.ai/artifact/WqDJGfUzpxhyfXZ6jYNRwQ) ou o arquivo `frontend/index.html`)
- **Tamanho:** 12 tabelas, 13 chaves estrangeiras, 16 regras CHECK, 52.124 registros

---

## Estrutura

```
lotus-yoga/
├── README.md
├── sql/
│   ├── 01_criacao_lotus_yoga.sql        DDL: cria o banco e as 12 tabelas + ALTER TABLE
│   ├── 02_povoamento_lotus_yoga.sql     INSERTs dos dados (52.124 linhas)
│   ├── 03_dml_consultas_lotus_yoga.sql  UPDATE, DELETE e SELECTs pedidos no item 6
│   ├── 04_perguntas_lotus_yoga.sql      27 perguntas de negócio, com o resultado esperado
│   ├── 05_objetos_lotus_yoga.sql        VIEW, FUNCTION, PROCEDURE, TRIGGERS, ÍNDICE e TRANSAÇÕES
│   └── 07_apresentacao_lotus_yoga.sql   As 18 consultas mostradas na apresentação, na ordem
├── app/
│   └── 06_app_lotus_yoga.py             Aplicação Python (Repository + consulta parametrizada)
└── frontend/
    └── index.html                       A página da apresentação (HTML + CSS + JS, abre no navegador)
```

## Como rodar

1. No MySQL Workbench, abrir e executar **nesta ordem**:
   `01_criacao` → `02_povoamento` → `05_objetos`.
   O 02 não deve ser rodado de novo depois do 05, porque a trigger de check-in recusaria os
   check-ins antigos.
2. Os arquivos `03`, `04` e `07` podem ser executados depois, em qualquer ordem.
3. Aplicação:
   ```
   pip3 install mysql-connector-python
   python3 app/06_app_lotus_yoga.py
   ```
   O programa pede a senha do MySQL (usuário padrão `root`, servidor `localhost`).

---

## Frontend (`frontend/index.html`)

A apresentação foi feita como uma página web própria, e não em slides. É um único arquivo com
HTML, CSS e JavaScript puros, sem framework e sem instalação: basta dar dois cliques para abrir no
navegador. Para ver o código, basta abrir o mesmo arquivo num editor. As fontes vêm do Google Fonts;
sem internet a página funciona igual, só que com a fonte padrão do navegador.

Todos os números da página vêm das consultas ao banco `lotus_yoga`. O código SQL mostrado em cada
parte é o mesmo dos arquivos da pasta `sql/`.

**Aba “Reunião do conselho”**
- **Abertura e problema:** a história da rede e a desordem antes do banco (cadernos, planilhas,
  WhatsApp).
- **A solução: o banco:**
  - os estilos e os planos;
  - a grade semanal de cada unidade, com as instrutoras;
  - as 7 instrutoras com nota média e carga horária;
  - as 12 tabelas com todas as colunas, tipos e chaves. Clicar numa tabela destaca as tabelas
    ligadas a ela.
- **As unidades no mapa:** rolando a página, um mapa fixo em SVG acompanha cada unidade e o problema
  que ela enfrenta.
- **As 3 pautas:** cada pauta mostra a pergunta, a consulta SQL que responde e o resultado em gráfico.
  O conselho vota levantando a mão.
- **Mesa do conselho:** uma simulação interativa com orçamento de R$ 20 mil. Dá para:
  - investir em uma unidade;
  - fechar uma unidade (parte dos alunos migra para a unidade mais próxima);
  - arrastar instrutoras candidatas para uma unidade, demitindo a que sai.

  Tudo funciona com arrastar ou clicar, e há botão de desfazer. Os efeitos usam premissas tiradas
  dos dados (taxa de cancelamento, custo de cada unidade, nota das candidatas).
- **Ata da reunião:** gerada automaticamente com as decisões tomadas e o antes/depois de alunos e
  receita.
- **Conclusões:** o que o banco revelou em cada unidade e uma galeria com outras perguntas
  respondidas.

**Aba “Desenvolvimento”**
- Os 12 requisitos do trabalho como itens marcados. Cada um traz a explicação, o código e o arquivo
  onde está.
- As ferramentas usadas no projeto.

**Técnicas usadas:** layout responsivo com CSS Grid e Flexbox, mapa em SVG, *scrollytelling* (o
mapa muda conforme a rolagem), arrastar e soltar com Pointer Events, pilha de desfazer e botões para
copiar o SQL.

---

## Os 12 requisitos e onde estão

| # | Requisito | Onde está |
|---|-----------|-----------|
| 1 | MER com relacionamentos 1:N e N:M | Apresentação, aba Desenvolvimento, item 1 |
| 2 | Modelo relacional com PK e FK | `01_criacao` + apresentação (seção “As 12 tabelas do banco”) |
| 3 | 3FN com justificativa | Apresentação, aba Desenvolvimento, item 3 (resumo abaixo) |
| 4 | 3 consultas em álgebra relacional, 1 explicada | Apresentação, aba Desenvolvimento, item 4 (resumo abaixo) |
| 5 | DDL: tipos, PK, FK, NOT NULL, UNIQUE, CHECK, ALTER TABLE | `01_criacao` |
| 6 | DML: INSERT, UPDATE e DELETE com WHERE; SELECT com WHERE, ORDER BY, JOIN, subconsulta, GROUP BY/HAVING | `02_povoamento` (INSERT), `03_dml_consultas` (o resto) |
| 7 | VIEW | `05_objetos`: `vw_painel_unidade` |
| 8 | FUNCTION e PROCEDURE | `05_objetos`: `fn_ocupacao_turma` e `sp_matricular_aluno` |
| 9 | TRIGGER | `05_objetos`: `trg_checkin_valida` e `trg_turma_sem_conflito` |
| 10 | Índice com EXPLAIN | `05_objetos`: `idx_checkin_data`, EXPLAIN antes e depois |
| 11 | Transação com START TRANSACTION, COMMIT e ROLLBACK + ACID | `05_objetos` (dentro da procedure e em duas demonstrações manuais) |
| 12 | Conexão com aplicação, consulta parametrizada e DAO/Repository | `app/06_app_lotus_yoga.py` |

### 1 e 2 · Modelo

Tabelas: `cidade`, `unidade`, `pessoa`, `aluno`, `instrutora`, `telefone`, `estilo`, `turma`,
`checkin`, `plano`, `assinatura`, `pagamento`.

- `pessoa` é a superclasse de `aluno` e `instrutora` (uma pessoa pode ser as duas coisas).
- `telefone` é um atributo multivalorado que virou tabela.
- `checkin` é o relacionamento **N:M** entre aluno e turma, com a data, a hora de entrada e a nota (1 a 5).
- `pagamento` é entidade fraca: a chave é `(id_assinatura, num_parcela)`.

Ligações (12 relacionamentos, feitos por 13 chaves estrangeiras; o `checkin` usa duas):

| Relação | Card. | Chave estrangeira |
|---------|:-----:|-------------------|
| cidade → unidade | 1:N | `unidade.id_cidade` |
| unidade → turma | 1:N | `turma.id_unidade` |
| unidade → assinatura | 1:N | `assinatura.id_unidade` |
| pessoa → aluno | 1:1 | `aluno.id_pessoa` |
| pessoa → instrutora | 1:1 | `instrutora.id_pessoa` |
| pessoa → telefone | 1:N | `telefone.id_pessoa` |
| estilo → turma | 1:N | `turma.id_estilo` |
| instrutora → turma | 1:N | `turma.id_instrutora` |
| aluno ↔ turma | N:M | `checkin.id_aluno` + `checkin.id_turma` |
| aluno → assinatura | 1:N | `assinatura.id_aluno` |
| plano → assinatura | 1:N | `assinatura.id_plano` |
| assinatura → pagamento | 1:N | `pagamento.id_assinatura` |

### 3 · Normalização

- **1FN:** telefone virou tabela própria (uma linha por número) e o endereço foi separado em
  logradouro, número, bairro e CEP.
- **2FN:** em `checkin` (chave aluno + turma + data), a nota depende da chave inteira. O nome do
  aluno, que dependeria só de `id_aluno`, fica em `pessoa`.
- **3FN, a decisão justificada:** a UF fica em `cidade`, e não em `unidade`. Se a unidade guardasse a UF,
  haveria a dependência transitiva `id_unidade → id_cidade → uf`. Pelo mesmo motivo, o preço fica em
  `plano`, e não em `assinatura`.
- `pagamento.valor` não é redundância: guarda o valor cobrado naquela parcela, mesmo que o plano
  seja reajustado depois.
- `assinatura.creditos_restantes` é uma desnormalização controlada, mantida pela trigger do check-in.

### 4 · Álgebra relacional

Consulta explicada: nota média de cada instrutora (pergunta 18).

```
τ nota_media↓ ( σ avaliacoes ≥ 100 ( γ id_pessoa, nome ; COUNT(nota)→avaliacoes, AVG(nota)→nota_media (
    σ nota ≠ nulo (checkin) ⋈ checkin.id_turma = turma.id_turma turma
    ⋈ turma.id_instrutora = pessoa.id_pessoa pessoa ) ) )
```

- σ (seleção) mantém só os check-ins com nota (o `WHERE`).
- ⋈ (junção) liga check-in → turma → instrutora (os `JOIN`).
- γ (agrupamento) agrupa por instrutora e calcula a quantidade e a média (o `GROUP BY`).
- O segundo σ filtra os grupos (o `HAVING`).
- τ (ordenação) ordena da maior para a menor nota (o `ORDER BY`).

Outras duas:

```
Alunos ativos que sumiram há 3 semanas (pergunta 12, diferença de conjuntos):
Sumidos ← π id_aluno ( σ status='ativa' (assinatura) ) − π id_aluno ( σ data_aula ≥ hoje−21 (checkin) )
Resultado ← π nome, sobrenome ( Sumidos ⋈ id_aluno = id_pessoa pessoa )

Alunos ativos por unidade (pergunta 1):
γ unidade.nome ; COUNT(id_aluno)→alunos_ativos (
    σ status='ativa' ∧ data_inicio ≤ hoje ≤ data_fim (assinatura) ⋈ assinatura.id_unidade = unidade.id_unidade unidade )
```

### 5 · DDL

Em `01_criacao`: tipos (`INT`, `VARCHAR`, `CHAR`, `DATE`, `DATETIME`, `TIME`, `DECIMAL`, `ENUM`, `TEXT`),
`PRIMARY KEY` simples e composta, `FOREIGN KEY` (com `ON DELETE CASCADE` onde faz sentido; nas outras, o banco bloqueia a exclusão), `NOT NULL`, `UNIQUE`
e 16 regras `CHECK` (exemplos: nota entre 1 e 5, data de fim depois da de início, parcela paga precisa
ter data e forma de pagamento).
No fim do arquivo, quatro `ALTER TABLE`: remove a coluna `perfil` de unidade e acrescenta regras
UNIQUE/CHECK em cidade, unidade e pessoa (UF, CEP, CPF, e-mail).

### 6 · DML

- **INSERT:** `02_povoamento` (gerado por um script que simulou a rede mês a mês).
- **UPDATE com WHERE:** `03_dml`, parte 1 (registra o pagamento da parcela em aberto mais antiga).
- **DELETE com WHERE:** `03_dml`, parte 2 (apaga uma pessoa de teste e mostra o `ON DELETE CASCADE`;
  depois mostra a chave estrangeira bloqueando a exclusão de uma cidade que tem unidade).
- **SELECTs:** `03_dml`, parte 3. Cobrem WHERE + ORDER BY + JOIN, GROUP BY, HAVING, subconsulta no
  FROM, JOIN de 4 tabelas e subconsulta correlacionada (`NOT EXISTS`).

### 7 a 11 · Objetos do banco (`05_objetos`)

- **VIEW `vw_painel_unidade`:** um painel com uma linha por unidade: alunos ativos, alunos que já passaram,
  taxa de cancelamento, nota média das aulas e receita total.
- **FUNCTION `fn_ocupacao_turma`:** a ocupação real de uma turma (média de alunos por aula ÷ vagas).
- **PROCEDURE `sp_matricular_aluno`:** cadastra pessoa, aluno, assinatura e parcelas numa única transação.
  Se algo falha, o `EXIT HANDLER` faz `ROLLBACK`.
- **TRIGGER `trg_checkin_valida`:** antes de cada check-in, confere o dia da semana da turma, se há
  assinatura ativa e se há créditos, e desconta um crédito.
- **TRIGGER `trg_turma_sem_conflito`:** impede a mesma instrutora em duas turmas no mesmo horário.
- **ÍNDICE `idx_checkin_data`:** o `EXPLAIN` mostra a busca por data saindo de leitura da tabela
  inteira (~39 mil linhas) para busca por faixa (~1,1 mil linhas).
- **TRANSAÇÕES:** uma demonstração com `ROLLBACK` (desfaz um cancelamento feito por engano) e outra
  com `COMMIT`, além da transação dentro da procedure. A explicação das propriedades ACID está na
  apresentação, aba Desenvolvimento, item 11.

### 12 · Aplicação (`app/06_app_lotus_yoga.py`)

- Conexão pelo driver oficial `mysql-connector-python`.
- Padrão **Repository**: `AlunoRepository`, `CheckinRepository` e `UnidadeRepository` concentram o
  SQL, e o resto do programa só chama métodos.
- **Consulta parametrizada** com `%s`. O programa compara com uma versão insegura que monta o SQL
  juntando texto: com a entrada `' OR '1'='1`, a versão insegura devolve 730 alunos e a
  parametrizada devolve 0.

---

## Ferramentas

MySQL Server, MySQL Workbench, Python 3, mysql-connector-python e o terminal do macOS.
Usei o Claude para ajudar a gerar os dados de povoamento e para construir a página da apresentação.
