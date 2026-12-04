extends RefCounted
class_name Lexer

# Analisador léxico do recorte de GDScript.
#
# Produz a cadeia de tokens que é entregue, sem alterações, aos três
# analisadores sintáticos (preditivo, backtracking e CYK).
#
# Cada token é um dicionário:
#   { "type": TIPO, "value": lexema, "line": linha, "column": coluna }
#
# O campo "type" é o próprio terminal da gramática. Palavras reservadas
# viram terminais próprios em maiúsculas (var -> VAR, if -> IF, ...).
#
# Como o GDScript delimita blocos por indentação, o lexer gera também:
#   NEWLINE  fim de uma linha lógica que contém código
#   INDENT   aumento de indentação no início de uma linha
#   DEDENT   retorno a um nível de indentação anterior
#   EOF      fim da entrada
# Linhas em branco e linhas só com comentário não geram tokens.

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

# A ordem importa: operadores de dois caracteres vêm antes dos de um.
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

const TAB_WIDTH = 4

var number_regex := RegEx.new()
var identifier_regex := RegEx.new()


func _init() -> void:
	number_regex.compile("^\\d+(\\.\\d+)?([eE][+-]?\\d+)?")
	identifier_regex.compile("^[a-zA-Z_][a-zA-Z0-9_]*")


func tokenize(source: String) -> Dictionary:
	var tokens: Array = []
	var indent_stack: Array = [0]
	var lines := source.replace("\r\n", "\n").replace("\r", "\n").split("\n")

	for line_index in range(lines.size()):
		var text: String = lines[line_index]
		var line_number := line_index + 1

		# 1) Mede a indentação do início da linha.
		var width := 0
		var i := 0
		while i < text.length() and (text[i] == " " or text[i] == "\t"):
			width += TAB_WIDTH if text[i] == "\t" else 1
			i += 1

		# 2) Linha em branco ou só com comentário: ignorada.
		if i >= text.length() or text[i] == "#":
			continue

		# 3) Compara com a pilha de indentação.
		if width > indent_stack.back():
			indent_stack.append(width)
			tokens.append(make_token("INDENT", "", line_number, 1))
		elif width < indent_stack.back():
			while width < indent_stack.back():
				indent_stack.pop_back()
				tokens.append(make_token("DEDENT", "", line_number, 1))
			if width != indent_stack.back():
				return lexical_error(
					"Indentação inconsistente", line_number, i + 1
				)

		# 4) Reconhece os tokens do restante da linha.
		var result := scan_line(text, i, line_number, tokens)
		if not result["success"]:
			return result

		tokens.append(make_token("NEWLINE", "\\n", line_number, text.length() + 1))

	# 5) Fecha os blocos ainda abertos no fim do arquivo.
	var last_line := lines.size()
	while indent_stack.size() > 1:
		indent_stack.pop_back()
		tokens.append(make_token("DEDENT", "", last_line, 1))

	tokens.append(make_token("EOF", "", last_line, 1))

	return {
		"success": true,
		"tokens": tokens
	}


# Reconhece os tokens de uma linha a partir da posição start.
func scan_line(text: String, start: int, line: int, tokens: Array) -> Dictionary:
	var pos := start

	while pos < text.length():
		var character := text[pos]
		var column := pos + 1

		# Espaços dentro da linha
		if character == " " or character == "\t":
			pos += 1
			continue

		# Comentário até o fim da linha
		if character == "#":
			break

		var remaining := text.substr(pos)

		# Strings com aspas simples ou duplas
		if character == "\"" or character == "'":
			var value := ""
			var closed := false
			var consumed := 1

			while consumed < remaining.length():
				var c := remaining[consumed]

				if c == "\\" and consumed + 1 < remaining.length():
					value += c + remaining[consumed + 1]
					consumed += 2
					continue

				if c == character:
					closed = true
					consumed += 1
					break

				value += c
				consumed += 1

			if not closed:
				return lexical_error("String não terminada", line, column)

			tokens.append(make_token("STRING", value, line, column))
			pos += consumed
			continue

		# Números inteiros, decimais e notação científica
		var number_match := number_regex.search(remaining)
		if number_match:
			var value := number_match.get_string()

			# Ex.: 123nome não é número nem identificador válido.
			var after := pos + value.length()
			if after < text.length() and identifier_regex.search(text.substr(after)):
				return lexical_error(
					"Identificador não pode começar com dígito: " +
					value + identifier_regex.search(text.substr(after)).get_string(),
					line, column
				)

			tokens.append(make_token("NUMBER", value, line, column))
			pos += value.length()
			continue

		# Identificadores, palavras reservadas e tipos
		var identifier_match := identifier_regex.search(remaining)
		if identifier_match:
			var value := identifier_match.get_string()
			var type := "IDENTIFIER"

			if value in KEYWORDS:
				type = value.to_upper()
			elif value in TYPES:
				type = "TYPE"

			tokens.append(make_token(type, value, line, column))
			pos += value.length()
			continue

		# Operadores e delimitadores
		var found := false
		for operator in OPERATORS:
			if remaining.begins_with(operator[1]):
				tokens.append(make_token(operator[0], operator[1], line, column))
				pos += operator[1].length()
				found = true
				break

		if found:
			continue

		return lexical_error("Caractere inválido: " + character, line, column)

	return {"success": true}


func make_token(type: String, value: String, line: int, column: int) -> Dictionary:
	return {
		"type": type,
		"value": value,
		"line": line,
		"column": column
	}


func lexical_error(message: String, line: int, column: int) -> Dictionary:
	return {
		"success": false,
		"error": message + " (linha " + str(line) + ", coluna " + str(column) + ")"
	}


# Representação curta de um token, usada nos registros (traces).
static func describe(token: Dictionary) -> String:
	var value: String = str(token.get("value", ""))
	if value == "" or value == "\\n":
		return str(token["type"])
	return str(token["type"]) + "('" + value + "')"
