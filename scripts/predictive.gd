
extends RefCounted
class_name PredictiveParser

var tokens: Array = []
var position: int = 0
var trace: Array = []
var errors: Array = []

func parse(input_tokens: Array) -> Dictionary:
	tokens = normalize_tokens(input_tokens)
	position = 0
	trace.clear()
	errors.clear()

	trace.append("Iniciando análise preditiva.")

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


# Padroniza as entradas dos três analisadores.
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


func consume(expected: String) -> bool:
	trace.append(
		"Esperado: " + expected +
		" | Encontrado: " + current_type()
	)

	if current_type() == expected:
		trace.append("Consumindo " + current_value())
		position += 1
		return true

	errors.append(
		"Esperado " + expected +
		", encontrado " + current_type()
	)

	return false


func consume_value(expected: String) -> bool:
	if current_value() == expected:
		trace.append("Consumindo " + expected)
		position += 1
		return true

	errors.append("Esperado: " + expected)
	return false


# PROGRAM -> STATEMENT*
func program() -> bool:
	trace.append("PROGRAM -> STATEMENT*")

	while current_type() != "EOF":
		var previous_position = position

		if not statement():
			return false

		if position == previous_position:
			return false

	return true


# STATEMENT -> DECLARATION | ASSIGNMENT
func statement() -> bool:
	trace.append("STATEMENT")

	if current_type() == "KEYWORD":
		if current_value() == "var" or current_value() == "const":
			return declaration()

	if current_type() == "IDENTIFIER":
		return assignment()

	errors.append("Comando inválido.")
	return false


# DECLARATION -> var/const ID : TYPE = EXPR NEWLINE
#             | var/const ID = EXPR NEWLINE
func declaration() -> bool:
	trace.append("DECLARATION")

	if not consume("KEYWORD"):
		return false

	if not consume("IDENTIFIER"):
		return false

	# Decisão preditiva pelo próximo token.
	if current_type() == "COLON":
		trace.append("Produção escolhida: declaração tipada")

		if not consume("COLON"):
			return false

		if not consume("TYPE"):
			return false

	elif current_type() == "ASSIGN":
		trace.append("Produção escolhida: declaração inferida")

	else:
		errors.append("Esperado ':' ou '=' na declaração.")
		return false

	if not consume("ASSIGN"):
		return false

	if not expression():
		return false

	return consume("NEWLINE")


# ASSIGNMENT -> ID = EXPR NEWLINE
func assignment() -> bool:
	trace.append("ASSIGNMENT")

	if not consume("IDENTIFIER"):
		return false

	if not consume("ASSIGN"):
		return false

	if not expression():
		return false

	return consume("NEWLINE")


# EXPR -> FACTOR (OP FACTOR)*
func expression() -> bool:
	trace.append("EXPRESSION")

	if not factor():
		return false

	while current_type() in [
		"PLUS",
		"MINUS",
		"MULTIPLY",
		"DIVIDE"
	]:
		var operator = current_type()
		trace.append("Operador: " + operator)
		position += 1

		if not factor():
			return false

	return true

# FACTOR -> NUMBER | STRING | ID | BOOLEAN | (EXPR)
func factor() -> bool:
	trace.append("FACTOR")

	if current_type() in ["NUMBER", "STRING", "IDENTIFIER"]:
		position += 1
		return true

	# Reconhecimento de booleanos.
	if current_type() == "KEYWORD":
		if current_value() in ["true", "false"]:
			trace.append("Valor booleano: " + current_value())
			position += 1
			return true

	if current_type() == "LPAREN":
		position += 1

		if not expression():
			return false

		return consume("RPAREN")

	errors.append("Fator inválido: " + current_type())
	return false
