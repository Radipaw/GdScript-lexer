
# GDScript Lexer
### Analisador Léxico e Sintático — GDScript

Projeto desenvolvido em **GDScript**, utilizando a **Godot Engine 4**, com o objetivo de implementar um analisador léxico e três métodos diferentes de análise sintática.

---

## 📑 Sumário

- [1. Introdução](#1-introdução)
- [2. Linguagem Utilizada](#2-linguagem-utilizada)
- [3. Recorte da Linguagem Implementada](#3-recorte-da-linguagem-implementada)
  - [3.1. Declaração de Variáveis](#31-declaração-de-variáveis)
  - [3.2. Declaração de Constantes](#32-declaração-de-constantes)
  - [3.3. Atribuições](#33-atribuições)
  - [3.4. Expressões Aritméticas](#34-expressões-aritméticas)
  - [3.5. Tipos de Dados](#35-tipos-de-dados)
- [4. Gramática Utilizada](#4-gramática-utilizada)
- [5. Analisador Léxico](#5-analisador-léxico--lexergd)
- [6. Analisador Preditivo](#6-analisador-preditivo--predictivegd)
- [7. Analisador com Backtracking](#7-analisador-com-backtracking--backtrackinggd)
- [8. Algoritmo CYK](#8-algoritmo-cyk--cykgd)
- [9. Interface do Programa](#9-interface-do-programa--maingd-e-maintsn)
- [10. Testes](#10-testes)
- [11. Limitações Gerais](#11-limitações-gerais-do-projeto)
- [12. Como Executar](#12-como-executar)
- [13. Conclusão](#13-conclusão)

---

## 1. Introdução

Este projeto consiste na implementação de um analisador léxico e de três analisadores sintáticos utilizando a linguagem GDScript, na plataforma Godot 4.

O objetivo é reconhecer um subconjunto da linguagem GDScript por meio de três métodos diferentes:

1. **Análise sintática descendente recursiva preditiva.**
2. **Análise sintática descendente com backtracking.**
3. **Análise sintática ascendente utilizando o algoritmo CYK (Cocke-Younger-Kasami).**

Os três analisadores recebem a mesma sequência de tokens, produzida pelo analisador léxico, e verificam se o código fornecido pertence à linguagem definida pelo projeto.

## 2. Linguagem Utilizada

A linguagem escolhida como referência foi o **GDScript**, linguagem de programação utilizada no motor de jogos Godot.

O GDScript possui sintaxe semelhante à de linguagens como Python, utilizando indentação para delimitar blocos de código e permitindo tipagem estática ou inferida.

Entretanto, implementar toda a linguagem GDScript exigiria uma gramática muito extensa. Por isso, foi definido um recorte simplificado, contendo construções suficientes para demonstrar o funcionamento dos três métodos de análise sintática.

## 3. Recorte da Linguagem Implementada

O projeto reconhece as seguintes construções:

### 3.1. Declaração de Variáveis

Permite declarar variáveis com tipagem explícita ou inferida.

**Exemplos:**

```gdscript
var idade: int = 20
var velocidade: float = 10.5
var nome: String = "Jogador"
var resultado = 100
```

### 3.2. Declaração de Constantes

Permite declarar constantes utilizando a palavra reservada `const`.

**Exemplos:**

```gdscript
const PI: float = 3.14
const LIMITE = 100
```

### 3.3. Atribuições

Permite atribuir novos valores a identificadores já declarados sintaticamente.

**Exemplos:**

```gdscript
idade = 25
velocidade = 15.5
resultado = 10 + 20
```

O analisador verifica a estrutura sintática da atribuição, mas não verifica se a variável foi previamente declarada ou se o valor atribuído possui o tipo correto.

### 3.4. Expressões Aritméticas

São reconhecidas as seguintes operações:

- Adição (`+`);
- Subtração (`-`);
- Multiplicação (`*`);
- Divisão (`/`);
- Agrupamento com parênteses.

**Exemplos:**

```gdscript
var soma = 10 + 20
var subtracao = 30 - 10
var multiplicacao = 5 * 4
var divisao = 20 / 2
var resultado = (10 + 5) * 2
```

Nesta versão, os operadores possuem o mesmo nível de precedência na gramática simplificada. Portanto, o objetivo é reconhecer a estrutura das expressões, não reproduzir integralmente as regras de avaliação do GDScript.

### 3.5. Tipos de Dados

O recorte contempla tipos como:

- `int`
- `float`
- `bool`
- `String`
- `Array`
- `Dictionary`
- `Vector2`
- `Vector3`
- `Color`
- `Node`
- `Object`
- `void`
- `Variant`

A presença desses tipos no lexer não significa que todos os recursos associados a eles sejam aceitos pelos analisadores sintáticos.

## 4. Gramática Utilizada

A gramática simplificada de referência é:

```text
PROGRAM         -> STATEMENT PROGRAM
                 | ε

STATEMENT       -> DECLARATION
                 | ASSIGNMENT

DECLARATION     -> var IDENTIFIER : TYPE = EXPRESSION NEWLINE
                 | const IDENTIFIER : TYPE = EXPRESSION NEWLINE
                 | var IDENTIFIER = EXPRESSION NEWLINE
                 | const IDENTIFIER = EXPRESSION NEWLINE

ASSIGNMENT      -> IDENTIFIER = EXPRESSION NEWLINE

EXPRESSION      -> FACTOR EXPRESSION_TAIL

EXPRESSION_TAIL -> OPERATOR FACTOR EXPRESSION_TAIL
                 | ε

OPERATOR        -> +
                 | -
                 | *
                 | /

FACTOR          -> NUMBER
                 | STRING
                 | IDENTIFIER
                 | ( EXPRESSION )
```

A gramática é adaptada de maneira diferente para cada algoritmo:

- **Preditivo:** utiliza produções adequadas à escolha de alternativas pelo próximo token.
- **Backtracking:** testa alternativas com salvamento e restauração da posição dos tokens.
- **CYK:** utiliza uma gramática convertida para a Forma Normal de Chomsky (FNC), com produções do tipo `A → BC` ou `A → a`.

## 5. Analisador Léxico — `lexer.gd`

O arquivo `lexer.gd` é responsável por transformar o código-fonte em uma sequência de tokens.

O processo consiste em percorrer o texto de entrada, identificar os elementos da linguagem e classificá-los de acordo com seus tipos.

### 5.1. Elementos Reconhecidos

**Palavras reservadas:**

```text
var, const, func, static,
if, elif, else,
while, for, in,
return, pass, break, continue,
match, class, extends, class_name,
super, self, as, is,
and, or, not,
await, signal, enum,
preload, load, assert,
true, false, null
```

**Identificadores:**

Nomes de variáveis, funções e outros elementos definidos pelo programador.

Exemplos:

```gdscript
idade
velocidade
nome_jogador
_ready
```

**Números:**

Reconhece números inteiros e decimais, incluindo notação científica.

Exemplos:

```text
10
25
10.5
1.5e3
```

**Strings:**

Reconhece textos delimitados por aspas simples ou duplas.

Exemplos:

```gdscript
"Olá, mundo!"
'Jogador'
```

**Operadores:**

Reconhece operadores aritméticos, relacionais, lógicos, bit a bit e de atribuição.

Exemplos:

```text
+  -  *  /  %
=  ==  !=  <  >  <=  >=
+=  -=  *=  /=
and  or  not
```

**Delimitadores:**

Reconhece elementos utilizados na organização das expressões e estruturas.

Exemplos:

```text
( )  [ ]  { }
:  ;  ,  .
```

**Outros elementos:**

- Quebras de linha (`NEWLINE`);
- Comentários iniciados por `#`;
- Final da entrada (`EOF`);
- Tipos de dados conhecidos pelo lexer.

O lexer também registra a linha e a coluna em que cada token foi encontrado, permitindo identificar a localização de erros léxicos.

### 5.2. O que o Lexer Não Abrange Integralmente

Embora tenha sido inspirado na sintaxe do GDScript, o lexer não constitui uma implementação completa do analisador léxico oficial do Godot.

Entre suas limitações estão:

- Não implementa completamente strings multilinha.
- Não implementa a interpolação de strings do GDScript.
- Não interpreta a indentação como tokens `INDENT` e `DEDENT`.
- Não verifica se identificadores representam variáveis ou funções válidas.
- Não verifica compatibilidade entre tipos.
- Não executa expressões.
- Não verifica a validade semântica das construções.
- Não reconhece automaticamente todas as particularidades sintáticas do GDScript.

Portanto, o lexer consegue identificar diversos elementos da linguagem, mas a aceitação sintática depende das produções implementadas nos analisadores.

> **Importante:** um token ser reconhecido pelo lexer não significa que sua construção seja aceita pelos analisadores sintáticos.

Por exemplo, o lexer reconhece a palavra `if`, mas o recorte sintático atual não implementa estruturas condicionais.

## 6. Analisador Preditivo — `predictive.gd`

O analisador preditivo utiliza a estratégia descendente recursiva.

Cada função representa uma parte da gramática e o próximo token determina qual produção deve ser utilizada.

O algoritmo não realiza retrocesso.

**Exemplo:**

```gdscript
var idade: int = 20
```

O analisador identifica `var` e escolhe a produção de declaração. Em seguida, verifica o identificador, o tipo, o operador de atribuição e a expressão.

Se algum elemento estiver incorreto, a análise é interrompida e a entrada é rejeitada.

## 7. Analisador com Backtracking — `backtracking.gd`

O analisador com backtracking também utiliza a estratégia descendente recursiva, mas permite testar alternativas.

Antes de testar uma produção, o algoritmo salva a posição atual na sequência de tokens.

Se a produção falhar, a posição é restaurada e outra alternativa é testada.

**Exemplo:**

```gdscript
var idade = 20
```

O analisador pode inicialmente tentar reconhecer uma declaração com tipagem explícita.

Ao encontrar `=`, em vez de `:`, essa alternativa falha. O algoritmo restaura a posição e tenta reconhecer uma declaração com tipagem inferida.

Essa característica demonstra o funcionamento do retrocesso.

## 8. Algoritmo CYK — `cyk.gd`

O CYK utiliza uma estratégia ascendente (*Bottom-Up*) para verificar se uma cadeia pertence à linguagem gerada por uma gramática livre de contexto em Forma Normal de Chomsky.

Diferentemente dos outros dois métodos, o CYK utiliza uma tabela para armazenar os não terminais capazes de gerar diferentes trechos da entrada.

O algoritmo possui três etapas principais:

1. Inicialização das células com base nas produções que geram terminais.
2. Combinação de subcadeias utilizando produções com dois não terminais.
3. Verificação da presença do símbolo inicial na célula correspondente à entrada completa.

Se o símbolo inicial estiver presente na célula que representa toda a sequência, a entrada é aceita.

A gramática utilizada pelo CYK é uma transformação equivalente da gramática de referência, adaptada à Forma Normal de Chomsky.

A tabela gerada também pode ser exibida pelo programa, permitindo acompanhar as combinações realizadas durante o reconhecimento.

## 9. Interface do Programa — `main.gd` e `main.tscn`

A interface foi desenvolvida no Godot utilizando GDScript.

O usuário pode selecionar um arquivo `.txt` contendo o código que deseja analisar.

Após selecionar o arquivo, o programa:

1. Lê o conteúdo do arquivo.
2. Executa o analisador léxico.
3. Exibe os tokens encontrados.
4. Envia a mesma sequência de tokens aos três analisadores sintáticos.
5. Exibe o resultado de cada método.
6. Apresenta os registros de execução e a tabela do CYK.

A interface permite comparar os resultados dos três métodos utilizando uma única entrada.

## 10. Testes

Os testes devem contemplar entradas válidas e inválidas.

### Exemplos de Entradas Válidas

**Declaração com tipagem explícita:**

```gdscript
var idade: int = 20
```

**Declaração com tipagem inferida:**

```gdscript
var velocidade = 10.5
```

**Expressão aritmética:**

```gdscript
var resultado: int = (10 + 5) * 2
```

**Atribuição:**

```gdscript
idade = 25
```

### Exemplos de Entradas Inválidas

**Expressão incompleta:**

```gdscript
var idade: int =
```

**Operador sem operando:**

```gdscript
var idade: int = 10 +
```

**Dois valores sem operador:**

```gdscript
var idade: int = 20 30
```

Os três métodos devem produzir o mesmo resultado para todas as entradas que pertençam ao recorte implementado.

## 11. Limitações Gerais do Projeto

O projeto não pretende reproduzir integralmente o GDScript.

Não estão implementados no recorte sintático atual:

- Estruturas condicionais (`if`, `elif`, `else`);
- Laços de repetição (`while`, `for`);
- Definições de funções (`func`);
- Chamadas de funções;
- Classes e herança;
- Declarações com blocos indentados;
- Arrays e dicionários como expressões;
- Verificação de tipos;
- Análise semântica;
- Execução do código analisado.

Alguns desses elementos são identificados pelo lexer, mas ainda não fazem parte da gramática reconhecida pelos três analisadores.

Essas limitações foram estabelecidas para manter o recorte da linguagem pequeno e permitir a comparação dos três algoritmos de análise sintática.

## 12. Como Executar

### Dependências

- Godot Engine 4.x;
- GDScript;
- Sistema operacional compatível com o Godot.

Não são utilizadas bibliotecas externas de geração ou execução de analisadores sintáticos.

### Estrutura de Arquivos

```text
ProjetoAnalisador/
│
├── project.godot
├── main.tscn
├── scripts/
│   ├── main.gd
│   ├── lexer.gd
│   ├── predictive.gd
│   ├── backtracking.gd
│   └── cyk.gd
│
└── testes/
    ├── valido1.txt
    ├── valido2.txt
    ├── valido3.txt
    ├── invalido1.txt
    └── invalido2.txt
```

### Passos para Execução

1. Abrir o projeto no Godot.
2. Executar a cena principal com `F5`.
3. Clicar em **"Abrir arquivo TXT"**.
4. Selecionar um arquivo contendo código do recorte implementado.
5. Observar os tokens e os resultados das três análises.

## 13. Conclusão

O projeto demonstra três estratégias diferentes de reconhecimento sintático aplicadas a um mesmo subconjunto de uma linguagem de programação existente.

A análise preditiva demonstra como uma gramática adequada permite escolher produções sem retrocesso.

O backtracking demonstra como alternativas podem ser testadas por meio do salvamento e da restauração de posições na entrada.

O CYK demonstra uma estratégia ascendente baseada na Forma Normal de Chomsky e na combinação de subcadeias.

A utilização de uma mesma entrada e de uma gramática equivalente permite comparar as características, vantagens e limitações dos três métodos.

O trabalho também evidencia a importância da integração entre análise léxica e análise sintática no processo de reconhecimento de linguagens de programação.

---

**Tecnologias utilizadas:** GDScript • Godot Engine 4 • Análise Léxica • Análise Sintática • CYK
