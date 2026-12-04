extends RefCounted
class_name CYKParser

# Algoritmo CYK (Cocke-Younger-Kasami) — análise ASCENDENTE (bottom-up).
#
# A gramática está na Forma Normal de Chomsky (FNC):
#   A -> B C   (dois não terminais)
#   A -> a     (um terminal)
#   S0 -> ε    (exceção: só o símbolo inicial, que não aparece à direita)
#
# Nomes dos não terminais:
#   S0  símbolo inicial        LIST lista de comandos   ST comando
#   SMP comando simples        F/T/E fator/termo/expressão
#   C   condição               A lista de argumentos
#   T_x pré-terminal do token x (ex.: T_IF -> IF)
#
# A tabela table[i][j] guarda os não terminais que geram os tokens i..j.

# Produções de fator, copiadas para T, E, C e A (eliminação das
# produções unitárias E -> T -> F da gramática original).
const ATOMS = ["NUMBER", "STRING", "TRUE", "FALSE", "IDENTIFIER"]
const F_BIN = [["T_ID", "CALL"], ["T_LP", "E_RP"], ["T_MINUS", "F"]]

# Produções de comando, copiadas para LIST e S0 (eliminação de LIST -> ST).
const ST_BIN = [
	["SMP", "T_NL"],
	["T_IF", "IFR"],
	["T_WHILE", "WR"],
	["T_FOR", "FR1"],
	["T_FUNC", "FN1"]
]

var GRAMMAR: Dictionary = {}

var table: Array = []
var back: Array = []
var trace: Array = []
var symbols: Array = []
var by_pair: Dictionary = {}
var by_terminal: Dictionary = {}


func _init() -> void:
	GRAMMAR = build_grammar()
	index_grammar()


func build_grammar() -> Dictionary:
	var g := {}

	# ---- Programa e lista de comandos ----
	g["S0"] = [["ST", "LIST"]] + ST_BIN          # S0 -> ε tratado à parte
	g["LIST"] = [["ST", "LIST"]] + ST_BIN
	g["ST"] = ST_BIN.duplicate()

	# ---- Comandos simples (terminam em NEWLINE no ST) ----
	g["SMP"] = [
		["KW", "D1"],             # var/const x ...
		["T_ID", "IDT"],          # x = ...  |  f(...)
		["T_RETURN", "E"],        # return EXPR
		["RETURN"], ["PASS"]      # return | pass
	]
	g["KW"] = [["VAR"], ["CONST"]]
	g["D1"] = [["T_ID", "D2"]]
	g["D2"] = [["T_COLON", "D3"], ["T_ASSIGN", "E"]]
	g["D3"] = [["T_TYPE", "AE"]]
	g["AE"] = [["T_ASSIGN", "E"]]
	g["IDT"] = [["T_ASSIGN", "E"], ["T_LP", "T_RP"], ["T_LP", "A_RP"]]

	# ---- if / elif / else ----
	g["IFR"] = [["C", "CB"], ["C", "CBE"]]
	g["CB"] = [["T_COLON", "BLK"]]
	g["CBE"] = [["CB", "ELS"]]
	g["ELS"] = [["T_ELIF", "IFR"], ["T_ELSE", "CB"]]

	# ---- while / for ----
	g["WR"] = [["C", "CB"]]
	g["FR1"] = [["T_ID", "FR2"]]
	g["FR2"] = [["T_IN", "FR3"]]
	g["FR3"] = [["E", "CB"]]

	# ---- func ----
	g["FN1"] = [["T_ID", "FN2"]]
	g["FN2"] = [["T_LP", "FN3"]]
	g["FN3"] = [["T_RP", "CB"], ["PL", "FN4"]]
	g["FN4"] = [["T_RP", "CB"]]
	g["PL"] = [["IDENTIFIER"], ["T_ID", "PTY"], ["PRM", "CPL"]]
	g["CPL"] = [["T_COMMA", "PL"]]
	g["PRM"] = [["IDENTIFIER"], ["T_ID", "PTY"]]
	g["PTY"] = [["T_COLON", "T_TYPE"]]

	# ---- bloco indentado ----
	g["BLK"] = [["T_NL", "BLK1"]]
	g["BLK1"] = [["T_INDENT", "BLK2"]]
	g["BLK2"] = [["LIST", "T_DEDENT"]]

	# ---- expressões (precedência: * / antes de + -) ----
	var atoms: Array = []
	for a in ATOMS:
		atoms.append([a])

	g["F"] = F_BIN + atoms
	g["T"] = [["T", "MULF"]] + F_BIN + atoms
	g["E"] = [["E", "ADDT"], ["T", "MULF"]] + F_BIN + atoms
	g["C"] = [["E", "RELE"], ["E", "ADDT"], ["T", "MULF"]] + F_BIN + atoms
	g["A"] = [["E", "COMMA_A"], ["E", "ADDT"], ["T", "MULF"]] + F_BIN + atoms
	g["MULF"] = [["MULOP", "F"]]
	g["ADDT"] = [["ADDOP", "T"]]
	g["RELE"] = [["RELOP", "E"]]
	g["COMMA_A"] = [["T_COMMA", "A"]]
	g["E_RP"] = [["E", "T_RP"]]
	g["A_RP"] = [["A", "T_RP"]]
	g["CALL"] = [["T_LP", "T_RP"], ["T_LP", "A_RP"]]

	g["ADDOP"] = [["PLUS"], ["MINUS"]]
	g["MULOP"] = [["MULTIPLY"], ["DIVIDE"]]
	g["RELOP"] = [
		["EQUAL"], ["NOT_EQUAL"], ["LESS"],
		["GREATER"], ["LESS_EQUAL"], ["GREATER_EQUAL"]
	]

	# ---- pré-terminais T_x -> x ----
	var pre_terminals := {
		"T_ID": "IDENTIFIER", "T_TYPE": "TYPE", "T_COLON": "COLON",
		"T_ASSIGN": "ASSIGN", "T_NL": "NEWLINE", "T_INDENT": "INDENT",
		"T_DEDENT": "DEDENT", "T_LP": "LPAREN", "T_RP": "RPAREN",
		"T_COMMA": "COMMA", "T_MINUS": "MINUS", "T_IF": "IF",
		"T_ELIF": "ELIF", "T_ELSE": "ELSE", "T_WHILE": "WHILE",
		"T_FOR": "FOR", "T_IN": "IN", "T_FUNC": "FUNC", "T_RETURN": "RETURN"
	}
	for name in pre_terminals:
		g[name] = [[pre_terminals[name]]]

	return g


# Índices para acelerar a busca: "B C" -> [A...] e a -> [A...].
func index_grammar() -> void:
	by_pair.clear()
	by_terminal.clear()
	for lhs in GRAMMAR:
		for production in GRAMMAR[lhs]:
			if production.size() == 2:
				var key: String = production[0] + " " + production[1]
				if not by_pair.has(key):
					by_pair[key] = []
				by_pair[key].append(lhs)
			else:
				var terminal: String = production[0]
				if not by_terminal.has(terminal):
					by_terminal[terminal] = []
				by_terminal[terminal].append(lhs)


func count_productions() -> int:
	var total := 0
	for lhs in GRAMMAR:
		total += GRAMMAR[lhs].size()
	return total + 1  # + S0 -> ε


func parse(input_tokens: Array) -> Dictionary:
	trace.clear()
	table.clear()
	back.clear()
	symbols.clear()

	# A entrada do CYK é a mesma cadeia de tokens, sem o EOF.
	for token in input_tokens:
		if token["type"] != "EOF":
			symbols.append(token["type"])

	trace.append("Início do algoritmo CYK (gramática em FNC: " +
		str(GRAMMAR.size()) + " não terminais, " + str(count_productions()) + " produções).")
	trace.append("Entrada (" + str(symbols.size()) + " tokens): " + " ".join(PackedStringArray(symbols)))

	# Cadeia vazia: tratada à parte pela produção S0 -> ε.
	if symbols.is_empty():
		trace.append("Entrada vazia: aceita pela produção S0 → ε.")
		return {
			"success": true, "table": [], "trace": trace.duplicate(),
			"errors": [], "stats": "n = 0", "tree": ["S0 → ε"],
			"back": [], "symbols": []
		}

	var n := symbols.size()

	for i in range(n):
		var row: Array = []
		var back_row: Array = []
		for j in range(n):
			row.append([])
			back_row.append({})
		table.append(row)
		back.append(back_row)

	# ETAPA 1: trechos de 1 token, produções A -> a.
	trace.append("ETAPA 1 — trechos de tamanho 1 (produções A → a):")
	for i in range(n):
		for lhs in by_terminal.get(symbols[i], []):
			table[i][i].append(lhs)
			back[i][i][lhs] = [symbols[i]]
		trace.append("  [" + str(i) + "," + str(i) + "] " + symbols[i] + " → {" +
			", ".join(PackedStringArray(table[i][i])) + "}")

	# ETAPA 2: trechos maiores, combinando A -> B C em cada divisão.
	trace.append("ETAPA 2 — combinação de trechos (produções A → B C):")
	var combinations := 0

	for length in range(2, n + 1):
		for start in range(n - length + 1):
			var end := start + length - 1

			for split in range(start, end):
				var left_cell: Array = table[start][split]
				var right_cell: Array = table[split + 1][end]
				if left_cell.is_empty() or right_cell.is_empty():
					continue

				for b in left_cell:
					for c in right_cell:
						var key: String = b + " " + c
						if not by_pair.has(key):
							continue
						for lhs in by_pair[key]:
							combinations += 1
							if lhs in table[start][end]:
								continue
							table[start][end].append(lhs)
							back[start][end][lhs] = [split, b, c]
							trace.append(
								"  [" + str(start) + "," + str(end) + "] " + lhs + " → " + b + " " + c +
								"   (" + b + " ∈ [" + str(start) + "," + str(split) + "], " +
								c + " ∈ [" + str(split + 1) + "," + str(end) + "])"
							)

	# ETAPA 3: aceita se S0 está na célula da cadeia completa.
	var accepted: bool = "S0" in table[0][n - 1]
	trace.append("ETAPA 3 — célula [0," + str(n - 1) + "] = {" +
		", ".join(PackedStringArray(table[0][n - 1])) + "}")

	var errors: Array = []
	var tree: Array = []

	if accepted:
		trace.append("S0 está na célula da cadeia completa: ACEITA.")
		build_tree("S0", 0, n - 1, 0, tree)
	else:
		trace.append("S0 não está na célula [0," + str(n - 1) + "]: REJEITADA.")
		errors.append("Erro sintático: o símbolo inicial S0 não gera a cadeia completa " +
			"(" + longest_prefix_message(n) + ").")

	var csv_path := export_table_csv()
	if csv_path != "":
		trace.append("Tabela exportada para: " + csv_path)

	return {
		"success": accepted,
		"table": table.duplicate(true),
		"trace": trace.duplicate(),
		"errors": errors,
		"tree": tree,
		"back": back.duplicate(true),
		"symbols": symbols.duplicate(),
		"stats": "n = " + str(n) + " tokens | células: " + str(n * (n + 1) / 2) +
			" | combinações A → B C encontradas: " + str(combinations)
	}


# Diagnóstico: maior prefixo que já forma um programa completo.
func longest_prefix_message(n: int) -> String:
	for end in range(n - 1, -1, -1):
		if "S0" in table[0][end]:
			return ("os tokens 0.." + str(end) + " formam um programa válido, mas há " +
				str(n - 1 - end) + " token(s) extra(s) a partir de " + symbols[end + 1])
	return "nenhum prefixo da entrada forma um programa válido"


# Reconstrói uma derivação a partir dos ponteiros guardados na tabela.
func build_tree(symbol: String, i: int, j: int, level: int, out: Array) -> void:
	var info: Array = back[i][j][symbol]
	var prefix := "  ".repeat(level)

	if info.size() == 1:
		out.append(prefix + symbol + " → " + str(info[0]) + "   [" + str(i) + "]")
		return

	var split: int = info[0]
	out.append(prefix + symbol + " → " + info[1] + " " + info[2] +
		"   [" + str(i) + "," + str(j) + "] dividido em " + str(split))
	build_tree(info[1], i, split, level + 1, out)
	build_tree(info[2], split + 1, j, level + 1, out)


# Tabela triangular em texto (linha = tamanho do trecho).
func format_table(max_tokens: int = 14) -> String:
	var n := symbols.size()
	if n == 0:
		return "(entrada vazia)"

	var lines: Array = []

	if n > max_tokens:
		lines.append("Entrada com " + str(n) + " tokens: exibindo apenas as células não vazias.")
		for length in range(n, 0, -1):
			for start in range(n - length + 1):
				var cell: Array = table[start][start + length - 1]
				if not cell.is_empty():
					lines.append("[" + str(start) + "," + str(start + length - 1) + "] " +
						", ".join(PackedStringArray(cell)))
		return "\n".join(PackedStringArray(lines))

	var width := 10
	for i in range(n):
		for j in range(i, n):
			width = max(width, ",".join(PackedStringArray(table[i][j])).length() + 2)
		width = max(width, symbols[i].length() + 2)

	for length in range(n, 0, -1):
		var line := "tam %2d | " % length
		for start in range(n - length + 1):
			var cell: Array = table[start][start + length - 1]
			var text := ",".join(PackedStringArray(cell)) if not cell.is_empty() else "∅"
			line += text.rpad(width)
		lines.append(line)

	var separator := "-------+-"
	var header := "token  | "
	var index := "índice | "
	for i in range(n):
		separator += "-".repeat(width)
		header += symbols[i].rpad(width)
		index += str(i).rpad(width)
	lines.append(separator)
	lines.append(header)
	lines.append(index)

	return "\n".join(PackedStringArray(lines))


func export_table_csv() -> String:
	var n := symbols.size()
	var file_path := "res://output/cyk_table.csv"

	var dir := DirAccess.open("res://")
	if dir == null or (not dir.dir_exists("output") and dir.make_dir("output") != OK):
		file_path = "user://cyk_table.csv"

	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		file_path = "user://cyk_table.csv"
		file = FileAccess.open(file_path, FileAccess.WRITE)
		if file == null:
			return ""

	var header := PackedStringArray(["inicio\\fim"])
	for i in range(n):
		header.append(str(i) + ": " + symbols[i])
	file.store_csv_line(header)

	for start in range(n):
		var row := PackedStringArray([str(start) + ": " + symbols[start]])
		for end in range(n):
			if end < start:
				row.append("")
			else:
				row.append(" | ".join(PackedStringArray(table[start][end])))
		file.store_csv_line(row)

	file.close()
	return ProjectSettings.globalize_path(file_path)
