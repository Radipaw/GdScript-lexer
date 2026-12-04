# Analisador Léxico e Sintático — recorte de GDScript

Trabalho AV2 de **Pesquisa e Implementação de Autômatos e Compiladores** (CESUPA).
Implementação, em **GDScript / Godot 4**, de um analisador léxico e de três métodos de análise sintática que recebem a **mesma cadeia de tokens**:

1. **Descendente recursivo preditivo** (LL(1), sem retrocesso) — `scripts/predictive.gd`
2. **Descendente recursivo com backtracking** — `scripts/backtracking.gd`
3. **Algoritmo CYK** (ascendente, gramática na Forma Normal de Chomsky) — `scripts/cyk.gd`

Nenhuma biblioteca geradora de analisadores foi usada; toda a lógica é código da equipe.

---

## 1. Dependências

- **Godot Engine 4.7** (testado com `4.7.stable.official`). Versões 4.4 ou mais novas devem funcionar.
- Nenhuma outra dependência.

## 2. Como executar

### Interface gráfica
1. Abra o Godot e importe a pasta do projeto (`project.godot`).
2. Pressione **F5** (cena principal: `Scenes/main.tscn`).
3. Clique em **Abrir arquivo TXT** e escolha um arquivo da pasta `testes/`, **ou** digite o código no editor à esquerda e clique em **Analisar**.
4. Veja o resultado nas abas: **Resumo**, **Tokens**, **Preditivo**, **Backtracking**, **CYK** e **Tabela CYK** (passe o mouse numa célula para ver a combinação `A → B C` que a formou).

### Linha de comando (os três métodos de uma vez)
Na pasta do projeto (na primeira vez, rode `godot --headless --path . --import` para gerar o cache):

```bash
# relatório completo (tokens, registro de cada método, tabela CYK e derivação)
godot --headless --path . -s res://scripts/cli.gd -- testes/valido1_retrocesso.txt

# só o resumo de todos os testes
godot --headless --path . -s res://scripts/cli.gd -- --resumo testes/*.txt

# teste de equivalência: cadeias aleatórias válidas e mutadas nos três métodos
godot --headless --path . -s res://scripts/fuzz.gd -- 2000
```

A tabela do CYK também é salva em `output/cyk_table.csv`.

## 3. Formato da entrada

Arquivo `.txt` com código no recorte de GDScript abaixo. Os blocos são definidos por **indentação** (tab ou espaços), como no GDScript real. Comentários começam com `#`.

```gdscript
func calcular_dano(base: int, bonus):
	var total = base + bonus * 2
	if total > 100:
		return 100
	elif total < 0:
		return 0
	else:
		return total
```

## 4. Recorte da linguagem

| Recurso | Exemplo |
|---|---|
| Declaração com tipo explícito | `var vida: int = 100` · `const G: float = 9.8` |
| Declaração com tipo inferido | `var vida = 100` |
| Atribuição | `vida = vida - 10` |
| Expressões com precedência (`* /` antes de `+ -`), parênteses e menos unário | `(10 + 5) * 2 - -3` |
| Literais | números (`10`, `10.5`, `1.5e3`), strings, `true`, `false` |
| Chamada de função (comando e expressão) | `print(nome, dano)` · `x = calcular(1, 2)` |
| Condicional | `if` / `elif` / `else` |
| Laços | `while cond:` · `for i in range(3):` |
| Função | `func nome(a: int, b):` com `return` e `pass` |
| Condições | `==  !=  <  >  <=  >=` |

## 5. Analisador léxico (`scripts/lexer.gd`)

Percorre o código linha a linha e produz tokens `{type, value, line, column}`.
O campo `type` é o próprio terminal da gramática:

- palavras reservadas → terminal próprio em maiúsculas (`var` → `VAR`, `if` → `IF`, `true` → `TRUE`…);
- `IDENTIFIER`, `TYPE` (`int`, `float`, `String`, …), `NUMBER`, `STRING`;
- operadores e delimitadores (`ASSIGN`, `PLUS`, `LPAREN`, `COLON`, `EQUAL`, …);
- **`NEWLINE`** no fim de cada linha com código, **`INDENT`/`DEDENT`** quando a indentação aumenta/diminui (pilha de níveis), **`EOF`** no fim.

Linhas em branco e só com comentário são ignoradas. Erros léxicos informam linha e coluna (caractere inválido, string não terminada, identificador iniciado por dígito, indentação inconsistente).

## 6. Gramáticas

### 6.1 Gramática de referência (LL(1)) — usada pelo **preditivo**

```text
PROGRAM        -> STMT_LIST EOF
STMT_LIST      -> STMT STMT_LIST | ε
STMT           -> SIMPLE_STMT NEWLINE | COMPOUND_STMT
SIMPLE_STMT    -> DECLARATION | ID_STMT | RETURN_STMT | pass
DECLARATION    -> DECL_KW IDENTIFIER DECL_TAIL
DECL_KW        -> var | const
DECL_TAIL      -> : TYPE = EXPR | = EXPR
ID_STMT        -> IDENTIFIER ID_TAIL
ID_TAIL        -> = EXPR | ( ARGS )
RETURN_STMT    -> return RETURN_VALUE
RETURN_VALUE   -> EXPR | ε
COMPOUND_STMT  -> IF_STMT | WHILE_STMT | FOR_STMT | FUNC_DEF
IF_STMT        -> if CONDITION : BLOCK ELSE_PART
ELSE_PART      -> elif CONDITION : BLOCK ELSE_PART | else : BLOCK | ε
WHILE_STMT     -> while CONDITION : BLOCK
FOR_STMT       -> for IDENTIFIER in EXPR : BLOCK
FUNC_DEF       -> func IDENTIFIER ( PARAMS ) : BLOCK
PARAMS         -> PARAM PARAMS_TAIL | ε
PARAMS_TAIL    -> , PARAM PARAMS_TAIL | ε
PARAM          -> IDENTIFIER PARAM_TYPE
PARAM_TYPE     -> : TYPE | ε
BLOCK          -> NEWLINE INDENT STMT STMT_LIST DEDENT
CONDITION      -> EXPR CONDITION_TAIL
CONDITION_TAIL -> RELOP EXPR | ε
RELOP          -> == | != | < | > | <= | >=
EXPR           -> TERM EXPR_TAIL
EXPR_TAIL      -> ADD_OP TERM EXPR_TAIL | ε
ADD_OP         -> + | -
TERM           -> FACTOR TERM_TAIL
TERM_TAIL      -> MUL_OP FACTOR TERM_TAIL | ε
MUL_OP         -> * | /
FACTOR         -> NUMBER | STRING | true | false | IDENTIFIER CALL_OPT | ( EXPR ) | - FACTOR
CALL_OPT       -> ( ARGS ) | ε
ARGS           -> EXPR ARGS_TAIL | ε
ARGS_TAIL      -> , EXPR ARGS_TAIL | ε
```

Sem recursão à esquerda e fatorada: os conjuntos FIRST das alternativas de cada não terminal são disjuntos, e onde há ε o FIRST das outras alternativas é disjunto do FOLLOW (ex.: `FOLLOW(ELSE_PART)` não contém `elif`/`else`; `FOLLOW(CALL_OPT)` não contém `(`).

### 6.2 Adaptação para o **backtracking** (sem fatoração)

As alternativas com prefixo comum são mantidas separadas para provocar retrocesso; as mais longas vêm primeiro e `ε` por último:

```text
STMT          -> TYPED_DECL NEWLINE | INFERRED_DECL NEWLINE | ASSIGNMENT NEWLINE
               | CALL_STMT NEWLINE | RETURN_STMT NEWLINE | pass NEWLINE
               | IF_STMT | WHILE_STMT | FOR_STMT | FUNC_DEF
TYPED_DECL    -> DECL_KW IDENTIFIER : TYPE = EXPR
INFERRED_DECL -> DECL_KW IDENTIFIER = EXPR
ASSIGNMENT    -> IDENTIFIER = EXPR
CALL_STMT     -> IDENTIFIER ( ARGS )
RETURN_STMT   -> return EXPR | return
CONDITION     -> EXPR RELOP EXPR | EXPR
PARAM_LIST    -> PARAM , PARAM_LIST | PARAM
PARAM         -> IDENTIFIER : TYPE | IDENTIFIER
FACTOR        -> IDENTIFIER ( ARGS ) | IDENTIFIER | NUMBER | STRING | true | false | ( EXPR ) | - FACTOR
ARG_LIST      -> EXPR , ARG_LIST | EXPR
(demais produções iguais à gramática de referência)
```

### 6.3 Adaptação para o **CYK** (Forma Normal de Chomsky)

Todas as produções têm a forma `A → B C` ou `A → a`; a única exceção é `S0 → ε`, e **S0 não aparece no lado direito** de nenhuma produção (63 não terminais, 144 produções). Etapas da conversão: novo símbolo inicial `S0`; eliminação das produções ε (as listas e partes opcionais viraram alternativas sem o trecho opcional); eliminação das produções unitárias (as produções de `F` foram copiadas para `T`, `E`, `C` e `A`; as de `ST` para `LIST` e `S0`); pré-terminais `T_x → x` para os terminais em produções longas; quebra das produções longas em cadeias binárias (`D1`, `D2`, `FN1`, …). Como o CYK não precisa evitar recursão à esquerda, as expressões ficam `E → E ADDT`, `T → T MULF`.

```text
S0   -> ST LIST | SMP T_NL | T_IF IFR | T_WHILE WR | T_FOR FR1 | T_FUNC FN1   (e S0 -> ε)
LIST -> ST LIST | SMP T_NL | T_IF IFR | T_WHILE WR | T_FOR FR1 | T_FUNC FN1
ST   -> SMP T_NL | T_IF IFR | T_WHILE WR | T_FOR FR1 | T_FUNC FN1
SMP  -> KW D1 | T_ID IDT | T_RETURN E | return | pass
KW   -> var | const          D1 -> T_ID D2        D2 -> T_COLON D3 | T_ASSIGN E
D3   -> T_TYPE AE            AE -> T_ASSIGN E     IDT -> T_ASSIGN E | T_LP T_RP | T_LP A_RP
IFR  -> C CB | C CBE         CB -> T_COLON BLK    CBE -> CB ELS     ELS -> T_ELIF IFR | T_ELSE CB
WR   -> C CB                 FR1 -> T_ID FR2      FR2 -> T_IN FR3   FR3 -> E CB
FN1  -> T_ID FN2             FN2 -> T_LP FN3      FN3 -> T_RP CB | PL FN4    FN4 -> T_RP CB
PL   -> IDENTIFIER | T_ID PTY | PRM CPL           CPL -> T_COMMA PL
PRM  -> IDENTIFIER | T_ID PTY                     PTY -> T_COLON T_TYPE
BLK  -> T_NL BLK1            BLK1 -> T_INDENT BLK2                 BLK2 -> LIST T_DEDENT
F    -> T_ID CALL | T_LP E_RP | T_MINUS F | NUMBER | STRING | true | false | IDENTIFIER
T    -> T MULF | (produções de F)
E    -> E ADDT | T MULF | (produções de F)
C    -> E RELE | E ADDT | T MULF | (produções de F)
A    -> E COMMA_A | E ADDT | T MULF | (produções de F)
MULF -> MULOP F      ADDT -> ADDOP T     RELE -> RELOP E     COMMA_A -> T_COMMA A
E_RP -> E T_RP       A_RP -> A T_RP      CALL -> T_LP T_RP | T_LP A_RP
ADDOP -> + | -       MULOP -> * | /      RELOP -> == | != | < | > | <= | >=
T_ID -> IDENTIFIER   T_NL -> NEWLINE     T_IF -> if   ...  (um pré-terminal por token)
```

### 6.4 Por que as três versões reconhecem a mesma linguagem

- A gramática do backtracking é a de referência **antes da fatoração à esquerda**; fatorar não muda a linguagem gerada.
- A FNC foi obtida pelas transformações padrão (novo símbolo inicial, eliminação de ε, de unitárias e binarização), que preservam a linguagem; a cadeia vazia é tratada por `S0 → ε`.
- No backtracking, a alternativa mais longa vem primeiro e `ε` por último; como a gramática de referência é LL(1), a primeira alternativa que dá certo é sempre a mesma que o preditivo escolheria.
- Verificação empírica: `scripts/fuzz.gd` gerou **1.638 cadeias** (válidas e com tokens removidos, inseridos ou trocados) e os três métodos deram o **mesmo veredito em 100%** (679 aceitas, 959 rejeitadas, 0 divergências).

## 7. Testes

| Arquivo | Descrição | Tokens | Esperado | Preditivo | Backtracking | CYK |
|---|---|---:|---|---|---|---|
| `valido1_retrocesso.txt` | `var vida = 100` (provoca retrocesso) | 6 | Aceita | Aceita | Aceita | Aceita |
| `valido2_declaracoes.txt` | declarações, tipos, expressões, chamada | 58 | Aceita | Aceita | Aceita | Aceita |
| `valido3_controle.txt` | `func`, `if/elif/else`, `while`, `for`, `return`, `pass` | 105 | Aceita | Aceita | Aceita | Aceita |
| `valido4_vazio.txt` | arquivo vazio (`S0 → ε`) | 1 | Aceita | Aceita | Aceita | Aceita |
| `invalido1_prefixo_extra.txt` | programa válido + `)` extra no fim | 16 | Rejeita | Rejeita | Rejeita | Rejeita |
| `invalido2_sintatico.txt` | `if` sem `:` | 22 | Rejeita | Rejeita | Rejeita | Rejeita |
| `invalido4_bloco_vazio.txt` | `while` sem bloco indentado | 10 | Rejeita | Rejeita | Rejeita | Rejeita |
| `invalido5_operador_ausente.txt` | `20 30` (dois valores sem operador) | 9 | Rejeita | Rejeita | Rejeita | Rejeita |
| `invalido3_lexico.txt` | `var 123nome = 10` | — | Erro léxico | — | — | — |

Contagem de tokens inclui `EOF`. Estatísticas de cada execução (funções chamadas, tentativas, retrocessos, células do CYK) aparecem na interface e na CLI.

## 8. Limitações

- Sem operadores lógicos (`and`, `or`, `not`), `match`, `class`, arrays/dicionários literais, acesso a membros (`a.b`), atribuição composta (`+=`) e tipo de retorno (`-> int`). O lexer reconhece esses tokens, mas a gramática não os aceita.
- Sem continuação de linha dentro de parênteses.
- Apenas análise sintática: não há verificação de tipos, de declaração prévia nem execução.
- O backtracking tem custo exponencial no pior caso; o CYK é O(n³·|G|) e fica lento acima de algumas centenas de tokens.

## 9. Estrutura

```text
project.godot
Scenes/main.tscn
scripts/
  lexer.gd          analisador léxico (INDENT/DEDENT)
  predictive.gd     descendente recursivo preditivo
  backtracking.gd   descendente recursivo com backtracking
  cyk.gd            algoritmo CYK (gramática em FNC)
  analyzer.gd       roda o lexer e entrega os mesmos tokens aos três métodos
  main.gd           interface gráfica
  cli.gd            execução por linha de comando
  fuzz.gd           teste de equivalência entre os métodos
testes/             entradas válidas e inválidas
```
