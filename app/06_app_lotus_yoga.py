"""
Rede Lótus Yoga · item 12: aplicação Python conectada ao MySQL

Mostra:
  - conexão com o banco pelo driver oficial (mysql-connector-python);
  - padrão Repository: cada repositório concentra o acesso a um assunto,
    e o resto do programa não escreve SQL;
  - consulta parametrizada (%s) contra SQL injection, comparada com a
    versão insegura que monta o SQL juntando texto.

Como rodar (no terminal do Mac):
    pip3 install mysql-connector-python
    python3 06_app_lotus_yoga.py

O programa pede a senha do MySQL. Usuário e servidor podem ser trocados
pelas variáveis LOTUS_USER e LOTUS_HOST.
Rodar depois dos arquivos 01, 02 e 05 (o 05 cria a view e a trigger).
"""

import os
from dataclasses import dataclass
from datetime import date
from getpass import getpass

import mysql.connector
from mysql.connector import Error


# ---------------------------------------------------------------------
# Conexão
# ---------------------------------------------------------------------
def conectar():
    return mysql.connector.connect(
        host=os.getenv("LOTUS_HOST", "localhost"),
        user=os.getenv("LOTUS_USER", "root"),
        password=os.getenv("LOTUS_PASSWORD") or getpass("Senha do MySQL: "),
        database="lotus_yoga",
        charset="utf8mb4",
        collation="utf8mb4_unicode_ci",
    )


# ---------------------------------------------------------------------
# Objetos de domínio
# ---------------------------------------------------------------------
@dataclass
class Aluno:
    id_pessoa: int
    nome: str
    sobrenome: str
    cpf: str
    email: str


@dataclass
class PainelUnidade:
    unidade: str
    alunos_ativos: int
    taxa_cancelamento_pct: float
    nota_media_aulas: float


# ---------------------------------------------------------------------
# Repositórios (padrão Repository)
# ---------------------------------------------------------------------
class AlunoRepository:
    def __init__(self, conexao):
        self.conexao = conexao

    def _consultar(self, sql, parametros=None) -> list[Aluno]:
        cur = self.conexao.cursor()
        try:
            cur.execute(sql, parametros)
            return [Aluno(*linha) for linha in cur.fetchall()]
        finally:
            cur.close()

    def buscar_por_cpf(self, cpf: str) -> list[Aluno]:
        """Versão SEGURA: o valor vai separado do SQL (%s)."""
        sql = """
            SELECT p.id_pessoa, p.nome, p.sobrenome, p.cpf, p.email
            FROM pessoa p
            JOIN aluno a ON a.id_pessoa = p.id_pessoa
            WHERE p.cpf = %s
        """
        return self._consultar(sql, (cpf,))

    def buscar_por_cpf_INSEGURO(self, cpf: str) -> list[Aluno]:
        """NÃO FAZER: o valor é colado dentro do texto do SQL.
        Existe aqui só para mostrar o ataque na apresentação."""
        sql = f"""
            SELECT p.id_pessoa, p.nome, p.sobrenome, p.cpf, p.email
            FROM pessoa p
            JOIN aluno a ON a.id_pessoa = p.id_pessoa
            WHERE p.cpf = '{cpf}'
        """
        return self._consultar(sql)

    def listar_ativos_por_unidade(self, id_unidade: int) -> list[Aluno]:
        sql = """
            SELECT p.id_pessoa, p.nome, p.sobrenome, p.cpf, p.email
            FROM assinatura s
            JOIN pessoa p ON p.id_pessoa = s.id_aluno
            WHERE s.id_unidade = %s
              AND s.status = 'ativa'
            ORDER BY p.nome, p.sobrenome
        """
        return self._consultar(sql, (id_unidade,))


class CheckinRepository:
    def __init__(self, conexao):
        self.conexao = conexao

    def registrar(self, id_aluno: int, id_turma: int, data_aula: date) -> str:
        """Grava um check-in. Quem valida é a trigger do banco:
        se ela recusar, a mensagem dela volta para a aplicação."""
        sql = """
            INSERT INTO checkin (id_aluno, id_turma, data_aula, data_hora_entrada)
            VALUES (%s, %s, %s, NOW())
        """
        cur = self.conexao.cursor()
        try:
            cur.execute(sql, (id_aluno, id_turma, data_aula))
            self.conexao.commit()
            return "Check-in registrado."
        except Error as erro:
            self.conexao.rollback()
            return f"Recusado pelo banco: {erro.msg}"
        finally:
            cur.close()


class UnidadeRepository:
    def __init__(self, conexao):
        self.conexao = conexao

    def painel(self) -> list[PainelUnidade]:
        sql = """
            SELECT unidade, alunos_ativos, taxa_cancelamento_pct, nota_media_aulas
            FROM vw_painel_unidade
            ORDER BY taxa_cancelamento_pct DESC
        """
        cur = self.conexao.cursor()
        try:
            cur.execute(sql)
            return [PainelUnidade(*linha) for linha in cur.fetchall()]
        finally:
            cur.close()


# ---------------------------------------------------------------------
# Demonstração
# ---------------------------------------------------------------------
def main():
    conexao = conectar()
    alunos = AlunoRepository(conexao)
    unidades = UnidadeRepository(conexao)
    checkins = CheckinRepository(conexao)

    print("\n=== Painel da rede (vem da VIEW vw_painel_unidade) ===")
    for u in unidades.painel():
        print(f"{u.unidade:<24} ativos: {u.alunos_ativos:>3}   "
              f"cancelamento: {u.taxa_cancelamento_pct:>5}%   nota: {u.nota_media_aulas}")

    print("\n=== Alunos ativos de Blumenau (consulta parametrizada) ===")
    for a in alunos.listar_ativos_por_unidade(5):
        print(f"  {a.nome} {a.sobrenome}")

    ataque = "' OR '1'='1"
    print(f"\n=== Tentativa de SQL injection com o CPF: {ataque} ===")
    inseguro = alunos.buscar_por_cpf_INSEGURO(ataque)
    seguro = alunos.buscar_por_cpf(ataque)
    print(f"  Versão INSEGURA devolveu {len(inseguro)} alunos (vazou o cadastro inteiro)")
    print(f"  Versão SEGURA devolveu   {len(seguro)} alunos (tratou o texto como um CPF)")

    print("\n=== Check-in de um aluno sem plano ativo (a TRIGGER decide) ===")
    print(" ", checkins.registrar(id_aluno=8, id_turma=38, data_aula=date(2026, 11, 26)))

    conexao.close()


if __name__ == "__main__":
    main()
