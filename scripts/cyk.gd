
extends RefCounted
class_name CYKParser

# Gramática em Forma Normal de Chomsky.
#
# P -> P P
# P -> V D1
# P -> C D1
# P -> I A1
#
# D1 -> I D2
# D2 -> COL D3 | ASS D5
# D3 -> TYP D4
# D4 -> ASS D5
# D5 -> E NL
#
# A1 -> ASS A2
# A2 -> E NL
#
# E -> E O | L X | NUM | I | STR
# O -> T_PLUS E
# O -> T_MINUS E
# O -> T_MULT E
# O -> T_DIV E
# X -> E R
#
# Produções terminais:
# V -> VAR
# C -> CONST
# I -> IDENTIFIER
# COL -> COLON
# TYP -> TYPE
# ASS -> ASSIGN
# NL -> NEWLINE
# NUM -> NUMBER
# STR -> STRING
# L -> LPAREN
# R -> RPAREN
# T_PLUS -> PLUS
# T_MINUS -> MINUS
# T_MULT -> MULTIPLY
# T_DIV -> DIVIDE


const GRAMMAR = {
	# Programa
	"P": [
		["P", "P"],
		["V", "D1"],
		["C", "D1"],
		["I", "A1"]
	],

	# Declarações
	"D1": [
		["I", "D2"]
	],

	"D2": [
		["COL", "D3"],
		["ASS", "D5"]
	],

	"D3": [
		["TYP", "D4"]
	],

	"D4": [
		["ASS", "D5"]
	],

	"D5": [
		["E", "NL"]
	],

	# Atribuições
	"A1": [
		["ASS", "A2"]
	],

	"A2": [
		["E", "NL"]
	],

	# Expressões
	"E": [
		["E", "O"],
		["L", "X"],
		["NUMBER"],
		["IDENTIFIER"],
		["STRING"],
		["TRUE"],
		["FALSE"]
	],

	"X": [
		["E", "R"]
	],

	"O": [
		["T_PLUS", "E"],
		["T_MINUS", "E"],
		["T_MULT", "E"],
		["T_DIV", "E"]
	],

	# Não terminais intermediários
	"V": [["VAR"]],
	"C": [["CONST"]],
	"I": [["IDENTIFIER"]],
	"COL": [["COLON"]],
	"TYP": [["TYPE"]],
	"ASS": [["ASSIGN"]],
	"NL": [["NEWLINE"]],
	"L": [["LPAREN"]],
	"R": [["RPAREN"]],

	"T_PLUS": [["PLUS"]],
	"T_MINUS": [["MINUS"]],
	"T_MULT": [["MULTIPLY"]],
	"T_DIV": [["DIVIDE"]]
}


var table: Array = []
var trace: Array = []


func parse(input_tokens: Array) -> Dictionary:
	trace.clear()
	table.clear()

	var tokens = normalize_tokens(input_tokens)
	var input: Array = []

	for token in tokens:
		if token["type"] == "EOF":
			continue

		input.append(token_symbol(token))

	trace.append("Iniciando algoritmo CYK.")
	trace.append("Entrada normalizada: " + str(input))

	# A cadeia vazia é aceita como programa vazio.
	if input.is_empty():
		trace.append("Cadeia vazia: programa vazio aceito.")

		return {
			"success": true,
			"table": [],
			"trace": trace.duplicate(),
			"errors": []
		}

	var n = input.size()

	# Criação da matriz triangular.
	for i in range(n):
		var row: Array = []

		for j in range(n):
			row.append([])

		table.append(row)

	trace.append("Inicializando células com produções A -> a.")

	# ETAPA 1: produções terminais.
	for i in range(n):
		for lhs in GRAMMAR:
			for production in GRAMMAR[lhs]:
				if production.size() == 1:
					if production[0] == input[i]:
						if not lhs in table[i][i]:
							table[i][i].append(lhs)

		trace.append(
			"Posição " + str(i) +
			": " + str(input[i]) +
			" -> " + str(table[i][i])
		)

	# ETAPA 2: combinação de subcadeias.
	trace.append("Iniciando combinações A -> BC.")

	for length in range(2, n + 1):

		for start in range(n - length + 1):

			var end = start + length - 1

			for split in range(start, end):

				var left_cell = table[start][split]
				var right_cell = table[split + 1][end]

				for lhs in GRAMMAR:

					for production in GRAMMAR[lhs]:

						if production.size() != 2:
							continue

						var left_symbol = production[0]
						var right_symbol = production[1]

						if left_symbol in left_cell and right_symbol in right_cell:

							if not lhs in table[start][end]:
								table[start][end].append(lhs)

								trace.append(
									lhs + " -> " +
									left_symbol + " " +
									right_symbol +
									" | divisão " +
									str(start) + "-" +
									str(split) + " / " +
									str(split + 1) + "-" +
									str(end)
								)

	# ETAPA 3: verificação do símbolo inicial.
	var accepted = "P" in table[0][n - 1]
	var csv_path = export_table_csv(input)

	if csv_path != "":
		trace.append("Tabela CYK exportada para: " + csv_path)
	else:
		trace.append("Erro ao exportar a tabela CYK.")

	if accepted:
		trace.append("Símbolo inicial P encontrado.")
		trace.append("Cadeia aceita pelo CYK.")
	else:
		trace.append("Símbolo inicial P não encontrado.")
		trace.append("Cadeia rejeitada pelo CYK.")

	return {
		"success": accepted,
		"table": table.duplicate(true),
		"trace": trace.duplicate(),
		"errors": [],
		"csv_path": csv_path
	}


# Converte os tokens do lexer em terminais da gramática.
func token_symbol(token: Dictionary) -> String:
	var type = token["type"]
	var value = str(token.get("value", ""))

	if type == "KEYWORD":
		match value:
			"var":
				return "VAR"

			"const":
				return "CONST"

			"true":
				return "TRUE"

			"false":
				return "FALSE"

	if type == "TYPE":
		return "TYPE"

	return type

# Mesma normalização utilizada pelos outros analisadores.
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

	result.append({
		"type": "EOF",
		"value": ""
	})

	return result
func export_table_csv(input: Array) -> String:
	var directory = "res://output"
	var file_path = directory + "/cyk_table.csv"

	# Cria a pasta output caso não exista.
	var dir = DirAccess.open("res://")

	if not dir.dir_exists("output"):
		var error = dir.make_dir("output")

		if error != OK:
			push_error("Não foi possível criar a pasta output.")
			return ""

	var file = FileAccess.open(file_path, FileAccess.WRITE)

	if file == null:
		push_error("Não foi possível criar o arquivo CSV: " + file_path)
		return ""

	# Cabeçalho.
	var header := PackedStringArray()
	header.append("Inicio/Fim")

	for i in range(input.size()):
		header.append(str(i) + ": " + str(input[i]))

	file.store_csv_line(header)

	# Conteúdo da tabela CYK.
	for start in range(input.size()):
		var row := PackedStringArray()

		row.append(str(start) + ": " + str(input[start]))

		for end in range(input.size()):
			if end < start:
				row.append("")
				continue

			var symbols := PackedStringArray()

			for symbol in table[start][end]:
				symbols.append(str(symbol))

			row.append(" | ".join(symbols))

		file.store_csv_line(row)
	print("Criado")
	file.close()

	return file_path
