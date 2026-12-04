extends RefCounted
class_name BacktrackingParser

const LexerScript = preload("res://scripts/lexer.gd")

# Analisador sintático descendente recursivo COM BACKTRACKING.
#
# - Cada não terminal é uma função; as alternativas são testadas em ordem.
# - Antes de cada alternativa a posição da entrada é salva (ponto de escolha).
# - Se a alternativa falhar em QUALQUER etapa, mesmo depois de consumir
#   tokens, a posição é restaurada e a próxima alternativa é testada.
# - A gramática NÃO é fatorada: várias produções têm prefixo comum, o que
#   provoca retrocessos (ex.: declaração tipada x inferida).
# - Não há recursão à esquerda e todo ciclo recursivo consome tokens.
#
# Gramática utilizada (sem fatoração):
#
#   PROGRAM       -> STMT_LIST EOF
#   STMT_LIST     -> STMT STMT_LIST | ε
#   STMT          -> TYPED_DECL NEWLINE | INFERRED_DECL NEWLINE
#                  | ASSIGNMENT NEWLINE | CALL_STMT NEWLINE
#                  | RETURN_STMT NEWLINE | pass NEWLINE
#                  | IF_STMT | WHILE_STMT | FOR_STMT | FUNC_DEF
#   TYPED_DECL    -> DECL_KW IDENTIFIER : TYPE = EXPR
#   INFERRED_DECL -> DECL_KW IDENTIFIER = EXPR
#   DECL_KW       -> var | const
#   ASSIGNMENT    -> IDENTIFIER = EXPR
#   CALL_STMT     -> IDENTIFIER ( ARGS )
#   RETURN_STMT   -> return EXPR | return
#   IF_STMT       -> if CONDITION : BLOCK ELSE_PART
#   ELSE_PART     -> elif CONDITION : BLOCK ELSE_PART | else : BLOCK | ε
#   WHILE_STMT    -> while CONDITION : BLOCK
#   FOR_STMT      -> for IDENTIFIER in EXPR : BLOCK
#   FUNC_DEF      -> func IDENTIFIER ( PARAMS ) : BLOCK
#   PARAMS        -> PARAM_LIST | ε
#   PARAM_LIST    -> PARAM , PARAM_LIST | PARAM
#   PARAM         -> IDENTIFIER : TYPE | IDENTIFIER
#   BLOCK         -> NEWLINE INDENT STMT STMT_LIST DEDENT
#   CONDITION     -> EXPR RELOP EXPR | EXPR
#   RELOP         -> == | != | < | > | <= | >=
#   EXPR          -> TERM EXPR_TAIL
#   EXPR_TAIL     -> ADD_OP TERM EXPR_TAIL | ε
#   ADD_OP        -> + | -
#   TERM          -> FACTOR TERM_TAIL
#   TERM_TAIL     -> MUL_OP FACTOR TERM_TAIL | ε
#   MUL_OP        -> * | /
#   FACTOR        -> IDENTIFIER ( ARGS ) | IDENTIFIER | NUMBER | STRING
#                  | true | false | ( EXPR ) | - FACTOR
#   ARGS          -> ARG_LIST | ε
#   ARG_LIST      -> EXPR , ARG_LIST | EXPR
#
# As alternativas mais longas vêm primeiro e ε vem por último.

const RELOPS = ["EQUAL", "NOT_EQUAL", "LESS", "GREATER", "LESS_EQUAL", "GREATER_EQUAL"]

var tokens: Array = []
var position: int = 0
var depth: int = 0
var trace: Array = []
var errors: Array = []

# Estatísticas para comparar com o preditivo.
var attempts: int = 0
var backtracks: int = 0
var reread_tokens: int = 0

# Ponto mais distante alcançado, usado na mensagem de erro.
var furthest: int = 0
var furthest_expected: Array = []

# Maior posição alcançada dentro da tentativa atual.
var peak: int = 0


func parse(input_tokens: Array) -> Dictionary:
	tokens = input_tokens
	position = 0
	depth = 0
	attempts = 0
	backtracks = 0
	reread_tokens = 0
	furthest = 0
	furthest_expected = []
	peak = 0
	trace.clear()
	errors.clear()

	trace.append("Início da análise com BACKTRACKING.")

	var success := program()

	if success:
		trace.append("Cadeia completa reconhecida: ACEITA.")
	else:
		var token := token_at(furthest)
		var text := (
			"Erro sintático: nenhuma alternativa reconheceu a entrada. " +
			"Ponto mais distante: token " + str(furthest) + " = " + str(token["type"]) +
			" (linha " + str(token.get("line", 0)) + ", coluna " + str(token.get("column", 0)) +
			"); esperado: " + ", ".join(PackedStringArray(furthest_expected))
		)
		errors.append(text)
		trace.append("✗ " + text)
		trace.append("Todas as alternativas falharam: REJEITADA.")

	return {
		"success": success,
		"trace": trace.duplicate(),
		"errors": errors.duplicate(),
		"position": position,
		"stats": (
			"Tentativas de produção: " + str(attempts) +
			" | retrocessos após consumir tokens: " + str(backtracks) +
			" | tokens relidos: " + str(reread_tokens)
		)
	}


# ---------------------------------------------------------------
# Funções auxiliares
# ---------------------------------------------------------------

func token_at(index: int) -> Dictionary:
	if index >= tokens.size():
		return {"type": "EOF", "value": "", "line": 0, "column": 0}
	return tokens[index]


func current_type() -> String:
	return token_at(position)["type"]


func pad() -> String:
	return "  ".repeat(depth)


func match_token(expected: String) -> bool:
	if current_type() == expected:
		trace.append(pad() + "✓ consome " + LexerScript.describe(token_at(position)))
		position += 1
		peak = maxi(peak, position)
		return true

	# Guarda o que era esperado no ponto mais distante.
	if position > furthest:
		furthest = position
		furthest_expected = [expected]
	elif position == furthest and not expected in furthest_expected:
		furthest_expected.append(expected)

	return false


func match_any(expected: Array) -> bool:
	for type in expected:
		if current_type() == type:
			return match_token(type)
	for type in expected:
		match_token(type)  # registra os esperados
	return false


# Testa as alternativas de um não terminal com salvamento e restauração.
# alternatives: [[descrição da produção, nome da função], ...]
func try_alternatives(non_terminal: String, alternatives: Array) -> bool:
	var saved_position := position  # ponto de escolha

	for i in range(alternatives.size()):
		var label: String = alternatives[i][0]
		var method: String = alternatives[i][1]
		attempts += 1

		trace.append(
			pad() + "[" + str(i + 1) + "/" + str(alternatives.size()) + "] " +
			non_terminal + " → " + label + "   (posição salva: " + str(saved_position) + ")"
		)

		var outer_peak := peak
		peak = position

		depth += 1
		var ok: bool = call(method)
		depth -= 1

		var read := peak - saved_position
		peak = maxi(outer_peak, peak)

		if ok:
			trace.append(pad() + "  ✔ " + non_terminal + " → " + label + " aceita")
			return true

		var consumed := position - saved_position
		if consumed > 0:
			backtracks += 1
			reread_tokens += consumed
			trace.append(
				pad() + "  ↩ RETROCESSO: a alternativa consumiu " + str(consumed) +
				" token(s) e falhou em " + current_type() +
				"; posição restaurada para " + str(saved_position)
			)
		elif read > 0:
			trace.append(
				pad() + "  ✗ falhou depois de ler " + str(read) +
				" token(s), já devolvidos no nível interno (posição " + str(saved_position) + ")"
			)
		else:
			trace.append(pad() + "  ✗ falhou sem consumir tokens")

		position = saved_position

	trace.append(pad() + "  ✗ " + non_terminal + ": todas as alternativas falharam")
	return false


# Executa um não terminal com apenas uma produção.
func single(non_terminal: String, label: String, method: String) -> bool:
	return try_alternatives(non_terminal, [[label, method]])


# ---------------------------------------------------------------
# Não terminais e suas alternativas
# ---------------------------------------------------------------

# PROGRAM -> STMT_LIST EOF
func program() -> bool:
	return single("PROGRAM", "STMT_LIST EOF", "program_1")

func program_1() -> bool:
	return stmt_list() and match_token("EOF")


# STMT_LIST -> STMT STMT_LIST | ε
func stmt_list() -> bool:
	return try_alternatives("STMT_LIST", [
		["STMT STMT_LIST", "stmt_list_1"],
		["ε", "epsilon"]
	])

func stmt_list_1() -> bool:
	return statement() and stmt_list()

func epsilon() -> bool:
	return true


# STMT -> ...
func statement() -> bool:
	return try_alternatives("STMT", [
		["TYPED_DECL NEWLINE", "stmt_typed"],
		["INFERRED_DECL NEWLINE", "stmt_inferred"],
		["ASSIGNMENT NEWLINE", "stmt_assignment"],
		["CALL_STMT NEWLINE", "stmt_call"],
		["RETURN_STMT NEWLINE", "stmt_return"],
		["pass NEWLINE", "stmt_pass"],
		["IF_STMT", "if_stmt"],
		["WHILE_STMT", "while_stmt"],
		["FOR_STMT", "for_stmt"],
		["FUNC_DEF", "func_def"]
	])

func stmt_typed() -> bool:
	return typed_decl() and match_token("NEWLINE")

func stmt_inferred() -> bool:
	return inferred_decl() and match_token("NEWLINE")

func stmt_assignment() -> bool:
	return assignment() and match_token("NEWLINE")

func stmt_call() -> bool:
	return call_stmt() and match_token("NEWLINE")

func stmt_return() -> bool:
	return return_stmt() and match_token("NEWLINE")

func stmt_pass() -> bool:
	return match_token("PASS") and match_token("NEWLINE")


# TYPED_DECL -> DECL_KW IDENTIFIER : TYPE = EXPR
func typed_decl() -> bool:
	return single("TYPED_DECL", "DECL_KW IDENTIFIER : TYPE = EXPR", "typed_decl_1")

func typed_decl_1() -> bool:
	return (
		match_any(["VAR", "CONST"]) and match_token("IDENTIFIER") and
		match_token("COLON") and match_token("TYPE") and
		match_token("ASSIGN") and expression()
	)


# INFERRED_DECL -> DECL_KW IDENTIFIER = EXPR
func inferred_decl() -> bool:
	return single("INFERRED_DECL", "DECL_KW IDENTIFIER = EXPR", "inferred_decl_1")

func inferred_decl_1() -> bool:
	return (
		match_any(["VAR", "CONST"]) and match_token("IDENTIFIER") and
		match_token("ASSIGN") and expression()
	)


# ASSIGNMENT -> IDENTIFIER = EXPR
func assignment() -> bool:
	return single("ASSIGNMENT", "IDENTIFIER = EXPR", "assignment_1")

func assignment_1() -> bool:
	return match_token("IDENTIFIER") and match_token("ASSIGN") and expression()


# CALL_STMT -> IDENTIFIER ( ARGS )
func call_stmt() -> bool:
	return single("CALL_STMT", "IDENTIFIER ( ARGS )", "call_stmt_1")

func call_stmt_1() -> bool:
	return match_token("IDENTIFIER") and match_token("LPAREN") and args() and match_token("RPAREN")


# RETURN_STMT -> return EXPR | return
func return_stmt() -> bool:
	return try_alternatives("RETURN_STMT", [
		["return EXPR", "return_1"],
		["return", "return_2"]
	])

func return_1() -> bool:
	return match_token("RETURN") and expression()

func return_2() -> bool:
	return match_token("RETURN")


# IF_STMT -> if CONDITION : BLOCK ELSE_PART
func if_stmt() -> bool:
	return single("IF_STMT", "if CONDITION : BLOCK ELSE_PART", "if_stmt_1")

func if_stmt_1() -> bool:
	return (
		match_token("IF") and condition() and match_token("COLON") and
		block() and else_part()
	)


# ELSE_PART -> elif CONDITION : BLOCK ELSE_PART | else : BLOCK | ε
func else_part() -> bool:
	return try_alternatives("ELSE_PART", [
		["elif CONDITION : BLOCK ELSE_PART", "else_part_1"],
		["else : BLOCK", "else_part_2"],
		["ε", "epsilon"]
	])

func else_part_1() -> bool:
	return (
		match_token("ELIF") and condition() and match_token("COLON") and
		block() and else_part()
	)

func else_part_2() -> bool:
	return match_token("ELSE") and match_token("COLON") and block()


# WHILE_STMT -> while CONDITION : BLOCK
func while_stmt() -> bool:
	return single("WHILE_STMT", "while CONDITION : BLOCK", "while_stmt_1")

func while_stmt_1() -> bool:
	return match_token("WHILE") and condition() and match_token("COLON") and block()


# FOR_STMT -> for IDENTIFIER in EXPR : BLOCK
func for_stmt() -> bool:
	return single("FOR_STMT", "for IDENTIFIER in EXPR : BLOCK", "for_stmt_1")

func for_stmt_1() -> bool:
	return (
		match_token("FOR") and match_token("IDENTIFIER") and match_token("IN") and
		expression() and match_token("COLON") and block()
	)


# FUNC_DEF -> func IDENTIFIER ( PARAMS ) : BLOCK
func func_def() -> bool:
	return single("FUNC_DEF", "func IDENTIFIER ( PARAMS ) : BLOCK", "func_def_1")

func func_def_1() -> bool:
	return (
		match_token("FUNC") and match_token("IDENTIFIER") and match_token("LPAREN") and
		params() and match_token("RPAREN") and match_token("COLON") and block()
	)


# PARAMS -> PARAM_LIST | ε
func params() -> bool:
	return try_alternatives("PARAMS", [
		["PARAM_LIST", "param_list"],
		["ε", "epsilon"]
	])


# PARAM_LIST -> PARAM , PARAM_LIST | PARAM
func param_list() -> bool:
	return try_alternatives("PARAM_LIST", [
		["PARAM , PARAM_LIST", "param_list_1"],
		["PARAM", "param"]
	])

func param_list_1() -> bool:
	return param() and match_token("COMMA") and param_list()


# PARAM -> IDENTIFIER : TYPE | IDENTIFIER
func param() -> bool:
	return try_alternatives("PARAM", [
		["IDENTIFIER : TYPE", "param_1"],
		["IDENTIFIER", "param_2"]
	])

func param_1() -> bool:
	return match_token("IDENTIFIER") and match_token("COLON") and match_token("TYPE")

func param_2() -> bool:
	return match_token("IDENTIFIER")


# BLOCK -> NEWLINE INDENT STMT STMT_LIST DEDENT
func block() -> bool:
	return single("BLOCK", "NEWLINE INDENT STMT STMT_LIST DEDENT", "block_1")

func block_1() -> bool:
	return (
		match_token("NEWLINE") and match_token("INDENT") and
		statement() and stmt_list() and match_token("DEDENT")
	)


# CONDITION -> EXPR RELOP EXPR | EXPR
func condition() -> bool:
	return try_alternatives("CONDITION", [
		["EXPR RELOP EXPR", "condition_1"],
		["EXPR", "expression"]
	])

func condition_1() -> bool:
	return expression() and match_any(RELOPS) and expression()


# EXPR -> TERM EXPR_TAIL
func expression() -> bool:
	return single("EXPR", "TERM EXPR_TAIL", "expression_1")

func expression_1() -> bool:
	return term() and expr_tail()


# EXPR_TAIL -> ADD_OP TERM EXPR_TAIL | ε
func expr_tail() -> bool:
	return try_alternatives("EXPR_TAIL", [
		["ADD_OP TERM EXPR_TAIL", "expr_tail_1"],
		["ε", "epsilon"]
	])

func expr_tail_1() -> bool:
	return match_any(["PLUS", "MINUS"]) and term() and expr_tail()


# TERM -> FACTOR TERM_TAIL
func term() -> bool:
	return single("TERM", "FACTOR TERM_TAIL", "term_1")

func term_1() -> bool:
	return factor() and term_tail()


# TERM_TAIL -> MUL_OP FACTOR TERM_TAIL | ε
func term_tail() -> bool:
	return try_alternatives("TERM_TAIL", [
		["MUL_OP FACTOR TERM_TAIL", "term_tail_1"],
		["ε", "epsilon"]
	])

func term_tail_1() -> bool:
	return match_any(["MULTIPLY", "DIVIDE"]) and factor() and term_tail()


# FACTOR -> IDENTIFIER ( ARGS ) | IDENTIFIER | NUMBER | STRING
#         | true | false | ( EXPR ) | - FACTOR
func factor() -> bool:
	return try_alternatives("FACTOR", [
		["IDENTIFIER ( ARGS )", "factor_call"],
		["IDENTIFIER", "factor_identifier"],
		["NUMBER", "factor_number"],
		["STRING", "factor_string"],
		["true", "factor_true"],
		["false", "factor_false"],
		["( EXPR )", "factor_paren"],
		["- FACTOR", "factor_negative"]
	])

func factor_call() -> bool:
	return match_token("IDENTIFIER") and match_token("LPAREN") and args() and match_token("RPAREN")

func factor_identifier() -> bool:
	return match_token("IDENTIFIER")

func factor_number() -> bool:
	return match_token("NUMBER")

func factor_string() -> bool:
	return match_token("STRING")

func factor_true() -> bool:
	return match_token("TRUE")

func factor_false() -> bool:
	return match_token("FALSE")

func factor_paren() -> bool:
	return match_token("LPAREN") and expression() and match_token("RPAREN")

func factor_negative() -> bool:
	return match_token("MINUS") and factor()


# ARGS -> ARG_LIST | ε
func args() -> bool:
	return try_alternatives("ARGS", [
		["ARG_LIST", "arg_list"],
		["ε", "epsilon"]
	])


# ARG_LIST -> EXPR , ARG_LIST | EXPR
func arg_list() -> bool:
	return try_alternatives("ARG_LIST", [
		["EXPR , ARG_LIST", "arg_list_1"],
		["EXPR", "expression"]
	])

func arg_list_1() -> bool:
	return expression() and match_token("COMMA") and arg_list()
