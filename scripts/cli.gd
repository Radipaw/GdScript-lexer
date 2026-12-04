extends SceneTree

# Execução pela linha de comando (sem interface gráfica).
#
#   godot --headless --path . -s res://scripts/cli.gd -- testes/valido1_backtracking.txt
#   godot --headless --path . -s res://scripts/cli.gd -- --resumo testes/*.txt
#
# Opções:
#   --resumo   mostra só tokens, resultado e estatísticas de cada método

const AnalyzerScript = preload("res://scripts/analyzer.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var with_traces := true
	var files: Array = []

	for a in args:
		if a == "--resumo":
			with_traces = false
		else:
			files.append(a)

	if files.is_empty():
		print("Uso: godot --headless --path . -s res://scripts/cli.gd -- [--resumo] arquivo.txt ...")
		quit(1)
		return

	for path in files:
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			file = FileAccess.open("res://" + path, FileAccess.READ)
		if file == null:
			print("Não foi possível abrir: " + path)
			continue

		var source := file.get_as_text()
		file.close()

		var result: Dictionary = AnalyzerScript.analyze(source)
		print(AnalyzerScript.plain_report(path, result, with_traces))
		print("")

	quit(0)
