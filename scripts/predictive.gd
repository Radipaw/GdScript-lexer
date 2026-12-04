extends RefCounted
class_name PredictiveParser

const LexerScript = preload("res://scripts/lexer.gd")

# Analisador sintático descendente recursivo PREDITIVO (LL(1)).
#
# - Existe uma função para cada não terminal da gramática LL(1).
# - O próximo token (lookahead) escolhe a produção; não há retrocesso.
# - A gramática não tem recursão à esquerda e está fatorada.
#
# Gramática LL(1) utilizada (ε = cadeia vazia):
#
#   PROGRAM        -> STMT_LIST EOF
#   STMT_LIST      -> STMT STMT_LIST | ε
#   STMT           -> SIMPLE_STMT NEWLINE | COMPOUND_STMT
#   SIMPLE_STMT    -> DECLARATION | ID_STMT | RETURN_STMT | pass
#   DECLARATION    -> DECL_KW IDENTIFIER DECL_TAIL
#   DECL_KW        -> var | const
#   DECL_TAIL      -> : TYPE = EXPR | = EXPR
#   ID_STMT        -> IDENTIFIER ID_TAIL
#   ID_TAIL        -> = EXPR | ( ARGS )
#   RETURN_STMT    -> return RETURN_VALUE
#   RETURN_VALUE   -> EXPR | ε
#   COMPOUND_STMT  -> IF_STMT | WHILE_STMT | FOR_STMT | FUNC_DEF
#   IF_STMT        -> if CONDITION : BLOCK ELSE_PART
#   ELSE_PART      -> elif CONDITION : BLOCK ELSE_PART | else : BLOCK | ε
#   WHILE_STMT     -> while CONDITION : BLOCK
#   FOR_STMT       -> for IDENTIFIER in EXPR : BLOCK
#   FUNC_DEF       -> func IDENTIFIER ( PARAMS ) : BLOCK
#   PARAMS         -> PARAM PARAMS_TAIL | ε
#   PARAMS_TAIL    -> , PARAM PARAMS_TAIL | ε
#   PARAM          -> IDENTIFIER PARAM_TYPE
#   PARAM_TYPE     -> : TYPE | ε
#   BLOCK          -> NEWLINE INDENT STMT STMT_LIST DEDENT
#   CONDITION      -> EXPR CONDITION_TAIL
#   CONDITION_TAIL -> RELOP EXPR | ε
#   RELOP          -> == | != | < | > | <= | >=
#   EXPR           -> TERM EXPR_TAIL
#   EXPR_TAIL      -> ADD_OP TERM EXPR_TAIL | ε
#   ADD_OP         -> + | -
#   TERM           -> FACTOR TERM_TAIL
#   TERM_TAIL      -> MUL_OP FACTOR TERM_TAIL | ε
#   MUL_OP         -> * | /
#   FACTOR         -> NUMBER | STRING | true | false | IDENTIFIER CALL_OPT
#                   | ( EXPR ) | - FACTOR
#   CALL_OPT       -> ( ARGS ) | ε
#   ARGS           -> EXPR ARGS_TAIL | ε
#   ARGS_TAIL      -> , EXPR ARGS_TAIL | ε

const FIRST_EXPR = ["NUMBER", "STRING", "TRUE", "FALSE", "IDENTIFIER", "LPAREN", "MINUS"]
const FIRST_SIMPLE = ["VAR", "CONST", "IDENTIFIER", "RETURN", "PASS"]
const FIRST_COMPOUND = ["IF", "WHILE", "FOR", "FUNC"]
const RELOPS = ["EQUAL", "NOT_EQUAL", "LESS", "GREATER", "LESS_EQUAL", "GREATER_EQUAL"]

var tokens: Array = []
var position: int = 0
var depth: int = 0
var trace: Array = []
var errors: Array = []
var calls: int = 0


func parse(input_tokens: Array) -> Dictionary:
	tokens = input_tokens
	position = 0
	depth = 0
	calls = 0
	trace.clear()
	errors.clear()

	trace.append("Início da análise preditiva (LL(1), sem retrocesso).")

	var success := program()

	if success:
		trace.append("Cadeia completa reconhecida: ACEITA.")
	else:
		trace.append("Análise interrompida no token " + str(position) + ": REJEITADA.")

	return {
		"success": success,
		"trace": trace.duplicate(),
		"errors": errors.duplicate(),
		"position": position,
		"stats": "Funções chamadas: " + str(calls) + " | tokens consumidos: " + str(position)
	}


# ---------------------------------------------------------------
# Funções auxiliares
# ---------------------------------------------------------------

func current_type() -> String:
	if position >= tokens.size():
		return "EOF"
	return tokens[position]["type"]


func current_token() -> Dictionary:
	if position >= tokens.size():
		return {"type": "EOF", "value": "", "line": 0, "column": 0}
	return tokens[position]


func pad() -> String:
	return "  ".repeat(depth)


# Registra a função chamada e a produção escolhida pelo lookahead.
func produce(non_terminal: String, production: String) -> void:
	calls += 1
	trace.append(
		pad() + non_terminal + " → " + production +
		"    [lookahead: " + current_type() + "]"
	)


# Consome o token esperado ou registra um erro.
func consume(expected: String) -> bool:
	if current_type() == expected:
		trace.append(pad() + "  ✓ consome " + LexerScript.describe(current_token()))
		position += 1
		return true

	return fail("esperado " + expected)


func fail(message: String) -> bool:
	var token := current_token()
	var text := (
		"Erro sintático: " + message + ", encontrado " + current_type() +
		" (linha " + str(token.get("line", 0)) +
		", coluna " + str(token.get("column", 0)) + ")"
	)
	trace.append(pad() + "  ✗ " + text)
	errors.append(text)
	return false


# Executa a função de um não terminal aumentando o recuo do registro.
func call_nt(function_name: String) -> bool:
	depth += 1
	var ok: bool = call(function_name)
	depth -= 1
	return ok


# ---------------------------------------------------------------
# Uma função por não terminal
# ---------------------------------------------------------------

# PROGRAM -> STMT_LIST EOF
func program() -> bool:
	produce("PROGRAM", "STMT_LIST EOF")
	if not call_nt("stmt_list"):
		return false
	# A aceitação exige consumir a cadeia inteira.
	return consume("EOF")


# STMT_LIST -> STMT STMT_LIST | ε
func stmt_list() -> bool:
	var la := current_type()

	if la in FIRST_SIMPLE or la in FIRST_COMPOUND:
		produce("STMT_LIST", "STMT STMT_LIST")
		if not call_nt("statement"):
			return false
		return call_nt("stmt_list")

	if la == "EOF" or la == "DEDENT":
		produce("STMT_LIST", "ε")
		return true

	return fail("início de comando ou fim de bloco")


# STMT -> SIMPLE_STMT NEWLINE | COMPOUND_STMT
func statement() -> bool:
	var la := current_type()

	if la in FIRST_SIMPLE:
		produce("STMT", "SIMPLE_STMT NEWLINE")
		if not call_nt("simple_stmt"):
			return false
		return consume("NEWLINE")

	if la in FIRST_COMPOUND:
		produce("STMT", "COMPOUND_STMT")
		return call_nt("compound_stmt")

	return fail("início de comando")


# SIMPLE_STMT -> DECLARATION | ID_STMT | RETURN_STMT | pass
func simple_stmt() -> bool:
	match current_type():
		"VAR", "CONST":
			produce("SIMPLE_STMT", "DECLARATION")
			return call_nt("declaration")
		"IDENTIFIER":
			produce("SIMPLE_STMT", "ID_STMT")
			return call_nt("id_stmt")
		"RETURN":
			produce("SIMPLE_STMT", "RETURN_STMT")
			return call_nt("return_stmt")
		"PASS":
			produce("SIMPLE_STMT", "pass")
			return consume("PASS")

	return fail("comando simples")


# DECLARATION -> DECL_KW IDENTIFIER DECL_TAIL
func declaration() -> bool:
	produce("DECLARATION", "DECL_KW IDENTIFIER DECL_TAIL")
	if not call_nt("decl_kw"):
		return false
	if not consume("IDENTIFIER"):
		return false
	return call_nt("decl_tail")


# DECL_KW -> var | const
func decl_kw() -> bool:
	if current_type() == "VAR":
		produce("DECL_KW", "var")
		return consume("VAR")
	if current_type() == "CONST":
		produce("DECL_KW", "const")
		return consume("CONST")
	return fail("var ou const")


# DECL_TAIL -> : TYPE = EXPR | = EXPR
func decl_tail() -> bool:
	if current_type() == "COLON":
		produce("DECL_TAIL", ": TYPE = EXPR   (tipagem explícita)")
		if not consume("COLON"):
			return false
		if not consume("TYPE"):
			return false
		if not consume("ASSIGN"):
			return false
		return call_nt("expression")

	if current_type() == "ASSIGN":
		produce("DECL_TAIL", "= EXPR   (tipagem inferida)")
		if not consume("ASSIGN"):
			return false
		return call_nt("expression")

	return fail("':' ou '=' na declaração")


# ID_STMT -> IDENTIFIER ID_TAIL
func id_stmt() -> bool:
	produce("ID_STMT", "IDENTIFIER ID_TAIL")
	if not consume("IDENTIFIER"):
		return false
	return call_nt("id_tail")


# ID_TAIL -> = EXPR | ( ARGS )
func id_tail() -> bool:
	if current_type() == "ASSIGN":
		produce("ID_TAIL", "= EXPR   (atribuição)")
		if not consume("ASSIGN"):
			return false
		return call_nt("expression")

	if current_type() == "LPAREN":
		produce("ID_TAIL", "( ARGS )   (chamada de função)")
		if not consume("LPAREN"):
			return false
		if not call_nt("args"):
			return false
		return consume("RPAREN")

	return fail("'=' ou '(' após identificador")


# RETURN_STMT -> return RETURN_VALUE
func return_stmt() -> bool:
	produce("RETURN_STMT", "return RETURN_VALUE")
	if not consume("RETURN"):
		return false
	return call_nt("return_value")


# RETURN_VALUE -> EXPR | ε
func return_value() -> bool:
	if current_type() in FIRST_EXPR:
		produce("RETURN_VALUE", "EXPR")
		return call_nt("expression")
	produce("RETURN_VALUE", "ε")
	return true


# COMPOUND_STMT -> IF_STMT | WHILE_STMT | FOR_STMT | FUNC_DEF
func compound_stmt() -> bool:
	match current_type():
		"IF":
			produce("COMPOUND_STMT", "IF_STMT")
			return call_nt("if_stmt")
		"WHILE":
			produce("COMPOUND_STMT", "WHILE_STMT")
			return call_nt("while_stmt")
		"FOR":
			produce("COMPOUND_STMT", "FOR_STMT")
			return call_nt("for_stmt")
		"FUNC":
			produce("COMPOUND_STMT", "FUNC_DEF")
			return call_nt("func_def")

	return fail("if, while, for ou func")


# IF_STMT -> if CONDITION : BLOCK ELSE_PART
func if_stmt() -> bool:
	produce("IF_STMT", "if CONDITION : BLOCK ELSE_PART")
	if not consume("IF"):
		return false
	if not call_nt("condition"):
		return false
	if not consume("COLON"):
		return false
	if not call_nt("block"):
		return false
	return call_nt("else_part")


# ELSE_PART -> elif CONDITION : BLOCK ELSE_PART | else : BLOCK | ε
func else_part() -> bool:
	if current_type() == "ELIF":
		produce("ELSE_PART", "elif CONDITION : BLOCK ELSE_PART")
		if not consume("ELIF"):
			return false
		if not call_nt("condition"):
			return false
		if not consume("COLON"):
			return false
		if not call_nt("block"):
			return false
		return call_nt("else_part")

	if current_type() == "ELSE":
		produce("ELSE_PART", "else : BLOCK")
		if not consume("ELSE"):
			return false
		if not consume("COLON"):
			return false
		return call_nt("block")

	produce("ELSE_PART", "ε")
	return true


# WHILE_STMT -> while CONDITION : BLOCK
func while_stmt() -> bool:
	produce("WHILE_STMT", "while CONDITION : BLOCK")
	if not consume("WHILE"):
		return false
	if not call_nt("condition"):
		return false
	if not consume("COLON"):
		return false
	return call_nt("block")


# FOR_STMT -> for IDENTIFIER in EXPR : BLOCK
func for_stmt() -> bool:
	produce("FOR_STMT", "for IDENTIFIER in EXPR : BLOCK")
	if not consume("FOR"):
		return false
	if not consume("IDENTIFIER"):
		return false
	if not consume("IN"):
		return false
	if not call_nt("expression"):
		return false
	if not consume("COLON"):
		return false
	return call_nt("block")


# FUNC_DEF -> func IDENTIFIER ( PARAMS ) : BLOCK
func func_def() -> bool:
	produce("FUNC_DEF", "func IDENTIFIER ( PARAMS ) : BLOCK")
	if not consume("FUNC"):
		return false
	if not consume("IDENTIFIER"):
		return false
	if not consume("LPAREN"):
		return false
	if not call_nt("params"):
		return false
	if not consume("RPAREN"):
		return false
	if not consume("COLON"):
		return false
	return call_nt("block")


# PARAMS -> PARAM PARAMS_TAIL | ε
func params() -> bool:
	if current_type() == "IDENTIFIER":
		produce("PARAMS", "PARAM PARAMS_TAIL")
		if not call_nt("param"):
			return false
		return call_nt("params_tail")
	produce("PARAMS", "ε")
	return true


# PARAMS_TAIL -> , PARAM PARAMS_TAIL | ε
func params_tail() -> bool:
	if current_type() == "COMMA":
		produce("PARAMS_TAIL", ", PARAM PARAMS_TAIL")
		if not consume("COMMA"):
			return false
		if not call_nt("param"):
			return false
		return call_nt("params_tail")
	produce("PARAMS_TAIL", "ε")
	return true


# PARAM -> IDENTIFIER PARAM_TYPE
func param() -> bool:
	produce("PARAM", "IDENTIFIER PARAM_TYPE")
	if not consume("IDENTIFIER"):
		return false
	return call_nt("param_type")


# PARAM_TYPE -> : TYPE | ε
func param_type() -> bool:
	if current_type() == "COLON":
		produce("PARAM_TYPE", ": TYPE")
		if not consume("COLON"):
			return false
		return consume("TYPE")
	produce("PARAM_TYPE", "ε")
	return true


# BLOCK -> NEWLINE INDENT STMT STMT_LIST DEDENT
func block() -> bool:
	produce("BLOCK", "NEWLINE INDENT STMT STMT_LIST DEDENT")
	if not consume("NEWLINE"):
		return false
	if not consume("INDENT"):
		return false
	if not call_nt("statement"):
		return false
	if not call_nt("stmt_list"):
		return false
	return consume("DEDENT")


# CONDITION -> EXPR CONDITION_TAIL
func condition() -> bool:
	produce("CONDITION", "EXPR CONDITION_TAIL")
	if not call_nt("expression"):
		return false
	return call_nt("condition_tail")


# CONDITION_TAIL -> RELOP EXPR | ε
func condition_tail() -> bool:
	if current_type() in RELOPS:
		produce("CONDITION_TAIL", "RELOP EXPR")
		if not call_nt("relop"):
			return false
		return call_nt("expression")
	produce("CONDITION_TAIL", "ε")
	return true


# RELOP -> == | != | < | > | <= | >=
func relop() -> bool:
	var la := current_type()
	if la in RELOPS:
		produce("RELOP", current_token()["value"])
		return consume(la)
	return fail("operador relacional")


# EXPR -> TERM EXPR_TAIL
func expression() -> bool:
	produce("EXPR", "TERM EXPR_TAIL")
	if not call_nt("term"):
		return false
	return call_nt("expr_tail")


# EXPR_TAIL -> ADD_OP TERM EXPR_TAIL | ε
func expr_tail() -> bool:
	if current_type() == "PLUS" or current_type() == "MINUS":
		produce("EXPR_TAIL", "ADD_OP TERM EXPR_TAIL")
		if not call_nt("add_op"):
			return false
		if not call_nt("term"):
			return false
		return call_nt("expr_tail")
	produce("EXPR_TAIL", "ε")
	return true


# ADD_OP -> + | -
func add_op() -> bool:
	if current_type() == "PLUS":
		produce("ADD_OP", "+")
		return consume("PLUS")
	if current_type() == "MINUS":
		produce("ADD_OP", "-")
		return consume("MINUS")
	return fail("+ ou -")


# TERM -> FACTOR TERM_TAIL
func term() -> bool:
	produce("TERM", "FACTOR TERM_TAIL")
	if not call_nt("factor"):
		return false
	return call_nt("term_tail")


# TERM_TAIL -> MUL_OP FACTOR TERM_TAIL | ε
func term_tail() -> bool:
	if current_type() == "MULTIPLY" or current_type() == "DIVIDE":
		produce("TERM_TAIL", "MUL_OP FACTOR TERM_TAIL")
		if not call_nt("mul_op"):
			return false
		if not call_nt("factor"):
			return false
		return call_nt("term_tail")
	produce("TERM_TAIL", "ε")
	return true


# MUL_OP -> * | /
func mul_op() -> bool:
	if current_type() == "MULTIPLY":
		produce("MUL_OP", "*")
		return consume("MULTIPLY")
	if current_type() == "DIVIDE":
		produce("MUL_OP", "/")
		return consume("DIVIDE")
	return fail("* ou /")


# FACTOR -> NUMBER | STRING | true | false | IDENTIFIER CALL_OPT
#         | ( EXPR ) | - FACTOR
func factor() -> bool:
	match current_type():
		"NUMBER", "STRING", "TRUE", "FALSE":
			var la := current_type()
			produce("FACTOR", la)
			return consume(la)
		"IDENTIFIER":
			produce("FACTOR", "IDENTIFIER CALL_OPT")
			if not consume("IDENTIFIER"):
				return false
			return call_nt("call_opt")
		"LPAREN":
			produce("FACTOR", "( EXPR )")
			if not consume("LPAREN"):
				return false
			if not call_nt("expression"):
				return false
			return consume("RPAREN")
		"MINUS":
			produce("FACTOR", "- FACTOR")
			if not consume("MINUS"):
				return false
			return call_nt("factor")

	return fail("número, string, booleano, identificador, '(' ou '-'")


# CALL_OPT -> ( ARGS ) | ε
func call_opt() -> bool:
	if current_type() == "LPAREN":
		produce("CALL_OPT", "( ARGS )")
		if not consume("LPAREN"):
			return false
		if not call_nt("args"):
			return false
		return consume("RPAREN")
	produce("CALL_OPT", "ε")
	return true


# ARGS -> EXPR ARGS_TAIL | ε
func args() -> bool:
	if current_type() in FIRST_EXPR:
		produce("ARGS", "EXPR ARGS_TAIL")
		if not call_nt("expression"):
			return false
		return call_nt("args_tail")
	produce("ARGS", "ε")
	return true


# ARGS_TAIL -> , EXPR ARGS_TAIL | ε
func args_tail() -> bool:
	if current_type() == "COMMA":
		produce("ARGS_TAIL", ", EXPR ARGS_TAIL")
		if not consume("COMMA"):
			return false
		if not call_nt("expression"):
			return false
		return call_nt("args_tail")
	produce("ARGS_TAIL", "ε")
	return true
