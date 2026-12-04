extends RefCounted
class_name Analyzer

# Executa o lexer uma única vez e entrega a MESMA cadeia de tokens
# aos três analisadores sintáticos. Usado pela interface e pela CLI.

const LexerScript = preload("res://scripts/lexer.gd")
const PredictiveScript = preload("res://scripts/predictive.gd")
const BacktrackingScript = preload("res://scripts/backtracking.gd")
const CYKScript = preload("res://scripts/cyk.gd")


static func analyze(source: String) -> Dictionary:
	var lexer = LexerScript.new()
	var lexical: Dictionary = lexer.tokenize(source)

	if not lexical["success"]:
		return {
			"lexical_ok": false,
			"lexical_error": lexical["error"],
			"tokens": []
		}

	var tokens: Array = lexical["tokens"]

	var predictive = PredictiveScript.new()
	var backtracking = BacktrackingScript.new()
	var cyk = CYKScript.new()

	var result := {
		"lexical_ok": true,
		"tokens": tokens,
		"predictive": predictive.parse(tokens),
		"backtracking": backtracking.parse(tokens),
		"cyk": cyk.parse(tokens)
	}
	result["cyk_table_text"] = cyk.format_table()
	return result


static func token_lines(tokens: Array) -> Array:
	var lines: Array = []
	for i in range(tokens.size()):
		var t: Dictionary = tokens[i]
		lines.append("%3d  %3d:%-3d  %-14s %s" % [
			i, t["line"], t["column"], t["type"],
			"" if str(t["value"]) in ["", "\\n"] else "'" + str(t["value"]) + "'"
		])
	return lines


static func token_sequence(tokens: Array) -> String:
	var types := PackedStringArray()
	for t in tokens:
		types.append(t["type"])
	return " ".join(types)


static func status(result: Dictionary) -> String:
	return "ACEITA" if result.get("success", false) else "REJEITADA"


static func verdict(result: Dictionary) -> String:
	if not result["lexical_ok"]:
		return "ERRO LÉXICO: " + result["lexical_error"]

	var p: bool = result["predictive"]["success"]
	var b: bool = result["backtracking"]["success"]
	var c: bool = result["cyk"]["success"]

	if p and b and c:
		return "ENTRADA SINTATICAMENTE VÁLIDA nos três métodos."
	if not p and not b and not c:
		return "ERRO SINTÁTICO: a entrada foi rejeitada pelos três métodos."
	return "ATENÇÃO: os métodos discordaram (preditivo=" + str(p) + \
		", backtracking=" + str(b) + ", CYK=" + str(c) + ")."


# Relatório completo em texto puro (usado pela CLI).
static func plain_report(source_name: String, result: Dictionary, with_traces: bool) -> String:
	var out := PackedStringArray()
	out.append("=".repeat(70))
	out.append("ARQUIVO: " + source_name)
	out.append("=".repeat(70))

	if not result["lexical_ok"]:
		out.append(verdict(result))
		return "\n".join(out)

	out.append("TOKENS (" + str(result["tokens"].size()) + "): " + token_sequence(result["tokens"]))

	for key in ["predictive", "backtracking", "cyk"]:
		var r: Dictionary = result[key]
		var title: String = {"predictive": "PREDITIVO", "backtracking": "BACKTRACKING", "cyk": "CYK"}[key]
		out.append("")
		out.append("--- " + title + ": " + status(r) + " | " + str(r.get("stats", "")))
		if with_traces:
			for line in r["trace"]:
				out.append(str(line))
		for e in r["errors"]:
			out.append("    " + str(e))

	if with_traces:
		out.append("")
		out.append("--- TABELA CYK")
		out.append(result["cyk_table_text"])
		if not result["cyk"]["tree"].is_empty():
			out.append("")
			out.append("--- DERIVAÇÃO RECONSTRUÍDA PELO CYK")
			for line in result["cyk"]["tree"]:
				out.append(str(line))

	out.append("")
	out.append(">>> " + verdict(result))
	return "\n".join(out)
