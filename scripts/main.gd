
extends Control

const LexerScript = preload("res://scripts/lexer.gd")
const PredictiveScript = preload("res://scripts/predictive.gd")
const BacktrackingScript = preload("res://scripts/backtracking.gd")
const CYKScript = preload("res://scripts/cyk.gd")

var file_dialog: FileDialog

var output: RichTextLabel
var file_label: Label
var open_button: Button

func _ready():
	print("MAIN INICIADO")

	output = get_node_or_null("VBoxContainer/Output")
	file_label = get_node_or_null("VBoxContainer/FileLabel")
	open_button = get_node_or_null("VBoxContainer/OpenButton")

	if output == null:
		push_error("Nó Output não encontrado!")
		return

	if file_label == null:
		push_error("Nó FileLabel não encontrado!")
		return

	if open_button == null:
		push_error("Nó OpenButton não encontrado!")
		return

	open_button.pressed.connect(_on_open_button_pressed)

	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.txt", "Arquivos de texto")
	file_dialog.file_selected.connect(load_file)

	add_child(file_dialog)

	output.clear()
	output.append_text("Analisador léxico e sintático iniciado!\n")
	output.append_text("Clique em 'Abrir arquivo TXT' para começar.\n")

func _on_open_button_pressed():
	file_dialog.popup_centered_ratio(0.7)

func load_file(path: String):
	var file = FileAccess.open(path, FileAccess.READ)

	if file == null:
		output.text = "Erro ao abrir arquivo: " + path
		return

	var source = file.get_as_text()
	file.close()

	file_label.text = "Arquivo: " + path
	run_analysis(source)

func run_analysis(source: String):
	output.clear()

	output.append_text("[b]CÓDIGO FONTE[/b]\n")
	output.append_text(source + "\n\n")

	var lexer = LexerScript.new()
	var lexical_result = lexer.tokenize(source)

	if not lexical_result["success"]:
		output.append_text("[color=red]ERRO LÉXICO: " + str(lexical_result["error"]) + "[/color]")
		return

	var tokens = lexical_result["tokens"]

	output.append_text("[b]TOKENS[/b]\n")

	for token in tokens:
		output.append_text(str(token) + "\n")

	output.append_text("\n[b]ANÁLISE PREDITIVA[/b]\n")
	var predictive = PredictiveScript.new()
	var predictive_result = predictive.parse(tokens)
	show_result(predictive_result)

	output.append_text("\n[b]ANÁLISE BACKTRACKING[/b]\n")
	var backtracking = BacktrackingScript.new()
	var backtracking_result = backtracking.parse(tokens)
	show_result(backtracking_result)

	output.append_text("\n[b]ANÁLISE CYK[/b]\n")
	var cyk = CYKScript.new()
	var cyk_result = cyk.parse(tokens)
	show_result(cyk_result)

	output.append_text("\n[b]TABELA CYK[/b]\n")
	output.append_text(str(cyk_result.get("table", [])) + "\n")
	# Verifica se os três analisadores concordaram

	var predictive_ok = predictive_result.get("success", false)
	var backtracking_ok = backtracking_result.get("success", false)
	var cyk_ok = cyk_result.get("success", false)

	output.append_text("\n[b]DIAGNÓSTICO FINAL[/b]\n")

	if not predictive_ok and not backtracking_ok and not cyk_ok:
		output.append_text(
			"[color=red]ERRO SINTÁTICO: " +
	        "A entrada não pertence à gramática definida.[/color]\n"
		)

	elif predictive_ok and backtracking_ok and cyk_ok:
		output.append_text(
	        "[color=green]ENTRADA SINTATICAMENTE VÁLIDA![/color]\n"
		)

	else:
		output.append_text(
	        "[color=orange]ATENÇÃO: Os analisadores apresentaram resultados diferentes![/color]\n"
	)

func show_result(result: Dictionary):
	var status = "ACEITA" if result.get("success", false) else "REJEITADA"

	output.append_text("[b]Resultado: " + status + "[/b]\n")

	for line in result.get("trace", []):
		output.append_text(str(line) + "\n")

	for error in result.get("errors", []):
		output.append_text("[color=red]" + str(error) + "[/color]\n")
