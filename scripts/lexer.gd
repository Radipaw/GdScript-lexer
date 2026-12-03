
extends RefCounted
class_name Lexer

const KEYWORDS = [
	"var", "const", "func", "static",
	"if", "elif", "else",
	"while", "for", "in",
	"return", "pass", "break", "continue",
	"match", "class", "extends", "class_name",
	"super", "self", "as", "is",
	"and", "or", "not",
	"await", "signal", "enum",
	"preload", "load", "assert",
	"true", "false", "null"
]

const TYPES = [
	"int", "float", "bool", "String",
	"Array", "Dictionary", "Vector2",
	"Vector3", "Color", "Node", "Object",
	"void", "Variant"
]

const OPERATORS = [
	["ARROW", "->"],
	["EQUAL", "=="],
	["NOT_EQUAL", "!="],
	["LESS_EQUAL", "<="],
	["GREATER_EQUAL", ">="],
	["PLUS_ASSIGN", "+="],
	["MINUS_ASSIGN", "-="],
	["MULTIPLY_ASSIGN", "*="],
	["DIVIDE_ASSIGN", "/="],
	["POWER", "**"],
	["FLOOR_DIVIDE", "//"],
	["AND_ASSIGN", "&="],
	["OR_ASSIGN", "|="],
	["SHIFT_LEFT", "<<"],
	["SHIFT_RIGHT", ">>"],
	["ASSIGN", "="],
	["PLUS", "+"],
	["MINUS", "-"],
	["MULTIPLY", "*"],
	["DIVIDE", "/"],
	["MODULO", "%"],
	["LESS", "<"],
	["GREATER", ">"],
	["NOT", "!"],
	["BIT_AND", "&"],
	["BIT_OR", "|"],
	["BIT_XOR", "^"],
	["BIT_NOT", "~"],
	["LPAREN", "("],
	["RPAREN", ")"],
	["LBRACKET", "["],
	["RBRACKET", "]"],
	["LBRACE", "{"],
	["RBRACE", "}"],
	["COLON", ":"],
	["SEMICOLON", ";"],
	["COMMA", ","],
	["DOT", "."],
	["QUESTION", "?"]
]

func tokenize(source: String) -> Dictionary:
	var tokens: Array = []
	var remaining := source
	var line := 1
	var column := 1

	while not remaining.is_empty():

		# Espaços
		if remaining[0] == " " or remaining[0] == "\t":
			remaining = remaining.substr(1)
			column += 1
			continue

		# Quebra de linha
		if remaining[0] == "\n":
			tokens.append({
				"type": "NEWLINE",
				"value": "\\n",
				"line": line,
				"column": column
			})

			remaining = remaining.substr(1)
			line += 1
			column = 1
			continue

		# Retorno de carro
		if remaining[0] == "\r":
			remaining = remaining.substr(1)
			continue

		# Comentários GDScript: #
		if remaining.begins_with("#"):
			var end := remaining.find("\n")

			if end == -1:
				break

			column += end
			remaining = remaining.substr(end)
			continue

		# Strings
		if remaining.begins_with("\"") or remaining.begins_with("'"):
			var quote := remaining[0]
			var value := ""
			var closed := false
			var consumed := 1

			while consumed < remaining.length():
				var character := remaining[consumed]

				if character == "\\":
					if consumed + 1 < remaining.length():
						value += character + remaining[consumed + 1]
						consumed += 2
						continue

				if character == quote:
					closed = true
					consumed += 1
					break

				if character == "\n":
					break

				value += character
				consumed += 1

			if not closed:
				return lexical_error(
					"String não terminada",
					line,
					column
				)

			tokens.append({
				"type": "STRING",
				"value": value,
				"line": line,
				"column": column
			})

			remaining = remaining.substr(consumed)
			column += consumed
			continue

		# Números inteiros e decimais
		var number_regex := RegEx.new()
		number_regex.compile("^\\d+(\\.\\d+)?([eE][+-]?\\d+)?")

		var number_match = number_regex.search(remaining)

		if number_match:
			var value := number_match.get_string()

			tokens.append({
				"type": "NUMBER",
				"value": value,
				"line": line,
				"column": column
			})

			remaining = remaining.substr(value.length())
			column += value.length()
			continue

		# Identificadores e palavras reservadas
		var identifier_regex := RegEx.new()
		identifier_regex.compile("^[a-zA-Z_][a-zA-Z0-9_]*")

		var identifier_match = identifier_regex.search(remaining)

		if identifier_match:
			var value := identifier_match.get_string()
			var type := "IDENTIFIER"

			if value in KEYWORDS:
				type = "KEYWORD"
			elif value in TYPES:
				type = "TYPE"

			tokens.append({
				"type": type,
				"value": value,
				"line": line,
				"column": column
			})

			remaining = remaining.substr(value.length())
			column += value.length()
			continue

		# Operadores e delimitadores
		var found := false

		for operator in OPERATORS:
			var operator_type: String = operator[0]
			var operator_value: String = operator[1]

			if remaining.begins_with(operator_value):
				tokens.append({
					"type": operator_type,
					"value": operator_value,
					"line": line,
					"column": column
				})

				remaining = remaining.substr(operator_value.length())
				column += operator_value.length()
				found = true
				break

		if found:
			continue

		return lexical_error(
			"Caractere inválido: " + remaining[0],
			line,
			column
		)

	tokens.append({
		"type": "EOF",
		"value": "",
		"line": line,
		"column": column
	})

	return {
		"success": true,
		"tokens": tokens
	}


func lexical_error(message: String, line: int, column: int) -> Dictionary:
	return {
		"success": false,
		"error": message + " (linha " + str(line) + ", coluna " + str(column) + ")"
	}
