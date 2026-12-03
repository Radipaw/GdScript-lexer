
extends RefCounted
class_name BacktrackingParser

var tokens: Array = []
var position: int = 0
var trace: Array = []
var errors: Array = []


func parse(input_tokens: Array) -> Dictionary:
	tokens = normalize_tokens(input_tokens)
	position = 0
	trace.clear()
	errors.clear()

	trace.append("Iniciando análise com BACKTRACKING.")

	var success = program()

	if success and current_type() != "EOF":
		errors.append("Existem tokens extras após o programa.")
		success = false

	trace.append("Análise finalizada.")

	return {
		"success": success,
		"trace": trace.duplicate(),
		"errors": errors.duplicate(),
		"position": position
	}


func normalize_tokens(input: Array) -> Array:
	var result: Array = []

	for token in input:
		if token["type"] == "EOF":
			continue

		if token["type"] == "NEWLINE":
			if result.is_empty():
				continue
			if result.back()["type"] == "NEWLINE":
				continue

		result.append(token.duplicate())

	if not result.is_empty():
		if result.back()["type"] != "NEWLINE":
			result.append({
				"type": "NEWLINE",
				"value": "\\n"
			})

	result.append({"type": "EOF", "value": ""})

	return result


func current_type() -> String:
	if position >= tokens.size():
		return "EOF"
	return tokens[position]["type"]


func current_value() -> String:
	if position >= tokens.size():
		return ""
	return tokens[position].get("value", "")


func match_token(expected: String) -> bool:
	if current_type() == expected:
		trace.append("Consumindo " + current_value())
		position += 1
		return true

	return false


func match_keyword(expected: String) -> bool:
	if current_type() == "KEYWORD" and current_value() == expected:
		trace.append("Consumindo palavra-chave: " + expected)
		position += 1
		return true

	return false


# Tenta alternativas restaurando a posição quando necessário.
func try_alternatives(alternatives: Array) -> bool:
	for alternative in alternatives:
		var saved_position = position

		trace.append("Tentando produção: " + alternative)

		if call(alternative):
			trace.append("Produção aceita: " + alternative)
			return true

		trace.append(
			"Falha em " + alternative +
			". Restaurando posição " + str(saved_position)
		)

		position = saved_position

	return false


# PROGRAM -> STATEMENT*
func program() -> bool:
	trace.append("PROGRAM -> STATEMENT*")

	while current_type() != "EOF":
		var saved_position = position

		if not statement():
			position = saved_position
			return false

		if position == saved_position:
			return false

	return true


# STATEMENT -> DECLARATION | ASSIGNMENT
func statement() -> bool:
	if current_type() == "KEYWORD":
		if current_value() in ["var", "const"]:
			return declaration()

	if current_type() == "IDENTIFIER":
		return assignment()

	return false


# DECLARATION -> TYPED | INFERRED
func declaration() -> bool:
	return try_alternatives([
		"typed_declaration",
		"inferred_declaration"
	])


# var x : int = 10
func typed_declaration() -> bool:
	if not match_keyword("var") and not match_keyword("const"):
		return false

	if not match_token("IDENTIFIER"):
		return false

	if not match_token("COLON"):
		return false

	if not match_token("TYPE"):
		return false

	if not match_token("ASSIGN"):
		return false

	if not expression():
		return false

	return match_token("NEWLINE")


# var x = 10
func inferred_declaration() -> bool:
	if not match_keyword("var") and not match_keyword("const"):
		return false

	if not match_token("IDENTIFIER"):
		return false

	if not match_token("ASSIGN"):
		return false

	if not expression():
		return false

	return match_token("NEWLINE")


# x = 10
func assignment() -> bool:
	if not match_token("IDENTIFIER"):
		return false

	if not match_token("ASSIGN"):
		return false

	if not expression():
		return false

	return match_token("NEWLINE")


# EXPR -> FACTOR (OP FACTOR)*
func expression() -> bool:
	if not factor():
		return false

	while current_type() in [
		"PLUS",
		"MINUS",
		"MULTIPLY",
		"DIVIDE"
	]:
		position += 1

		if not factor():
			return false

	return true

# FACTOR -> NUMBER | STRING | ID | BOOLEAN | (EXPR)
func factor() -> bool:
	return try_alternatives([
		"number",
		"string",
		"identifier",
		"boolean",
		"parenthesized"
	])


func number() -> bool:
	return match_token("NUMBER")


func string() -> bool:
	return match_token("STRING")


func identifier() -> bool:
	return match_token("IDENTIFIER")


func parenthesized() -> bool:
	if not match_token("LPAREN"):
		return false

	if not expression():
		return false

	return match_token("RPAREN")
func boolean() -> bool:
	if current_type() == "KEYWORD":
		if current_value() in ["true", "false"]:
			trace.append("Consumindo booleano: " + current_value())
			position += 1
			return true

	return false
