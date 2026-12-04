extends SceneTree

# Teste de equivalência entre os três métodos.
# Gera programas válidos a partir da gramática, aplica mutações
# (remover, inserir ou trocar tokens) e confere se preditivo,
# backtracking e CYK dão sempre o mesmo veredito.
#
#   godot --headless --path . -s res://scripts/fuzz.gd -- 500

const PredictiveScript = preload("res://scripts/predictive.gd")
const BacktrackingScript = preload("res://scripts/backtracking.gd")
const CYKScript = preload("res://scripts/cyk.gd")

const ALL_TERMINALS = [
	"VAR", "CONST", "IDENTIFIER", "TYPE", "COLON", "ASSIGN", "NUMBER", "STRING",
	"TRUE", "FALSE", "PLUS", "MINUS", "MULTIPLY", "DIVIDE", "LPAREN", "RPAREN",
	"COMMA", "NEWLINE", "INDENT", "DEDENT", "IF", "ELIF", "ELSE", "WHILE", "FOR",
	"IN", "FUNC", "RETURN", "PASS", "LESS", "EQUAL", "GREATER_EQUAL"
]

var rng := RandomNumberGenerator.new()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var total := int(args[0]) if args.size() > 0 else 300
	rng.seed = 2026

	var stats := {"valid": 0, "invalid": 0, "disagree": 0}

	for k in range(total):
		var seq := gen_program(0)
		if rng.randf() < 0.6:
			seq = mutate(seq)
		if seq.size() > 45:
			continue

		var tokens: Array = []
		for t in seq:
			tokens.append({"type": t, "value": "", "line": 1, "column": 1})
		tokens.append({"type": "EOF", "value": "", "line": 1, "column": 1})

		var p: bool = PredictiveScript.new().parse(tokens)["success"]
		var b: bool = BacktrackingScript.new().parse(tokens)["success"]
		var c: bool = CYKScript.new().parse(tokens)["success"]

		if p == b and b == c:
			stats["valid" if p else "invalid"] += 1
		else:
			stats["disagree"] += 1
			print("DIVERGÊNCIA p=", p, " b=", b, " c=", c, " : ", " ".join(PackedStringArray(seq)))

	print("Cadeias testadas: ", stats["valid"] + stats["invalid"] + stats["disagree"],
		" | aceitas pelos 3: ", stats["valid"], " | rejeitadas pelos 3: ", stats["invalid"],
		" | divergências: ", stats["disagree"])
	quit(0)


func pick(options: Array):
	return options[rng.randi_range(0, options.size() - 1)]


func gen_program(depth: int) -> Array:
	var out: Array = []
	for i in range(rng.randi_range(0, 2)):
		out += gen_stmt(depth)
	return out


func gen_stmt(depth: int) -> Array:
	var kind: int = rng.randi_range(0, 9 if depth < 2 else 5)
	match kind:
		0: return ["VAR", "IDENTIFIER", "COLON", "TYPE", "ASSIGN"] + gen_expr(0) + ["NEWLINE"]
		1: return [pick(["VAR", "CONST"]), "IDENTIFIER", "ASSIGN"] + gen_expr(0) + ["NEWLINE"]
		2: return ["IDENTIFIER", "ASSIGN"] + gen_expr(0) + ["NEWLINE"]
		3: return ["IDENTIFIER", "LPAREN"] + gen_args() + ["RPAREN", "NEWLINE"]
		4: return ["RETURN"] + (gen_expr(0) if rng.randf() < 0.5 else []) + ["NEWLINE"]
		5: return ["PASS", "NEWLINE"]
		6:
			var s: Array = ["IF"] + gen_cond() + ["COLON"] + gen_block(depth)
			if rng.randf() < 0.4:
				s += ["ELIF"] + gen_cond() + ["COLON"] + gen_block(depth)
			if rng.randf() < 0.4:
				s += ["ELSE", "COLON"] + gen_block(depth)
			return s
		7: return ["WHILE"] + gen_cond() + ["COLON"] + gen_block(depth)
		8: return ["FOR", "IDENTIFIER", "IN"] + gen_expr(0) + ["COLON"] + gen_block(depth)
		_:
			var params: Array = []
			for i in range(rng.randi_range(0, 2)):
				if i > 0:
					params.append("COMMA")
				params += ["IDENTIFIER", "COLON", "TYPE"] if rng.randf() < 0.5 else ["IDENTIFIER"]
			return ["FUNC", "IDENTIFIER", "LPAREN"] + params + ["RPAREN", "COLON"] + gen_block(depth)


func gen_block(depth: int) -> Array:
	var body: Array = gen_stmt(depth + 1)
	if rng.randf() < 0.3:
		body += gen_stmt(depth + 1)
	return ["NEWLINE", "INDENT"] + body + ["DEDENT"]


func gen_cond() -> Array:
	var e: Array = gen_expr(0)
	if rng.randf() < 0.6:
		e += [pick(["LESS", "EQUAL", "GREATER_EQUAL"])] + gen_expr(0)
	return e


func gen_args() -> Array:
	var out: Array = []
	for i in range(rng.randi_range(0, 2)):
		if i > 0:
			out.append("COMMA")
		out += gen_expr(1)
	return out


func gen_expr(depth: int) -> Array:
	var out: Array = gen_factor(depth)
	for i in range(rng.randi_range(0, 2)):
		out += [pick(["PLUS", "MINUS", "MULTIPLY", "DIVIDE"])] + gen_factor(depth)
	return out


func gen_factor(depth: int) -> Array:
	var kind: int = rng.randi_range(0, 7 if depth < 2 else 4)
	match kind:
		0: return ["NUMBER"]
		1: return ["STRING"]
		2: return [pick(["TRUE", "FALSE"])]
		3, 4: return ["IDENTIFIER"]
		5: return ["LPAREN"] + gen_expr(depth + 1) + ["RPAREN"]
		6: return ["MINUS"] + gen_factor(depth + 1)
		_: return ["IDENTIFIER", "LPAREN"] + gen_args() + ["RPAREN"]


func mutate(seq: Array) -> Array:
	var s: Array = seq.duplicate()
	var op := rng.randi_range(0, 2)
	if s.is_empty() or op == 1:
		s.insert(rng.randi_range(0, s.size()), pick(ALL_TERMINALS))
	elif op == 0:
		s.remove_at(rng.randi_range(0, s.size() - 1))
	else:
		s[rng.randi_range(0, s.size() - 1)] = pick(ALL_TERMINALS)
	return s
