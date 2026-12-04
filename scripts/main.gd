extends Control

# Interface do analisador.
# A entrada pode ser aberta de um arquivo .txt ou digitada no editor.
# O lexer roda uma vez e a mesma cadeia de tokens vai para os três métodos.

const AnalyzerScript = preload("res://scripts/analyzer.gd")

var file_dialog: FileDialog
var editor: TextEdit
var file_label: Label
var tabs: TabContainer
var pages := {}
var mono: SystemFont
var table_grid: GridContainer
var tree_label: Label


func _ready() -> void:
	mono = SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Liberation Mono", "monospace"])
	build_ui()

	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.txt", "Arquivos de texto")
	file_dialog.file_selected.connect(load_file)
	add_child(file_dialog)

	set_page("Resumo", "Abra um arquivo .txt ou digite o código à esquerda e clique em \"Analisar\".", true)


func build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	add_child(root)

	var title := Label.new()
	title.text = "ANALISADOR LÉXICO E SINTÁTICO — recorte de GDScript (Preditivo • Backtracking • CYK)"
	title.add_theme_font_size_override("font_size", 18)
	root.add_child(title)

	var bar := HBoxContainer.new()
	root.add_child(bar)

	var run_button := Button.new()
	run_button.text = "Analisar"
	run_button.pressed.connect(func(): run_analysis(editor.text))
	bar.add_child(run_button)

	file_label = Label.new()
	file_label.text = "Nenhum arquivo selecionado"
	bar.add_child(file_label)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 380
	root.add_child(split)

	editor = TextEdit.new()
	editor.custom_minimum_size = Vector2(320, 0)
	editor.add_theme_font_override("font", mono)
	editor.placeholder_text = "var vida = 100"
	split.add_child(editor)

	tabs = TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(tabs)

	for name in ["Resumo", "Tokens", "Preditivo", "Backtracking", "CYK"]:
		var page := RichTextLabel.new()
		page.name = name
		page.selection_enabled = true
		page.scroll_following = false
		page.add_theme_font_override("normal_font", mono)
		page.add_theme_font_override("bold_font", mono)
		tabs.add_child(page)
		pages[name] = page

	# Aba da tabela CYK: grade com rolagem + derivação reconstruída.
	var scroll := ScrollContainer.new()
	scroll.name = "Tabela CYK"
	tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var hint := Label.new()
	hint.text = "Linha = tamanho do trecho; coluna = token inicial. Passe o mouse numa célula para ver a combinação A → B C."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(hint)
	table_grid = GridContainer.new()
	table_grid.add_theme_constant_override("h_separation", 2)
	table_grid.add_theme_constant_override("v_separation", 2)
	box.add_child(table_grid)
	tree_label = Label.new()
	tree_label.add_theme_font_override("font", mono)
	box.add_child(tree_label)


func set_page(name: String, text: String, bbcode: bool = false) -> void:
	var page: RichTextLabel = pages[name]
	page.clear()
	page.bbcode_enabled = bbcode
	if bbcode:
		page.append_text(text)
	else:
		page.text = text


func load_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		file_label.text = "Erro ao abrir: " + path
		return
	editor.text = file.get_as_text()
	file.close()
	file_label.text = "Arquivo: " + path
	run_analysis(editor.text)


func color_status(result: Dictionary) -> String:
	if result.get("success", false):
		return "[color=green]ACEITA[/color]"
	return "[color=red]REJEITADA[/color]"


func esc(text: String) -> String:
	return text.replace("[", "[lb]")


func run_analysis(source: String) -> void:
	var result: Dictionary = AnalyzerScript.analyze(source)

	if not result["lexical_ok"]:
		set_page("Resumo", "[color=red][b]ERRO LÉXICO[/b][/color]\n" + esc(result["lexical_error"]) +
			"\n\nA análise sintática não é executada quando o lexer falha.", true)
		for name in ["Tokens", "Preditivo", "Backtracking", "CYK"]:
			set_page(name, "(sem tokens: erro léxico)")
		fill_table({"symbols": [], "table": [], "back": [], "tree": []})
		tabs.current_tab = 0
		return

	var tokens: Array = result["tokens"]

	# Tokens
	var token_text := "Cadeia entregue aos três métodos (" + str(tokens.size()) + " tokens):\n"
	token_text += AnalyzerScript.token_sequence(tokens) + "\n\n"
	token_text += "  #  lin:col  tipo           lexema\n"
	token_text += "\n".join(PackedStringArray(AnalyzerScript.token_lines(tokens)))
	set_page("Tokens", token_text)

	# Registros de cada método
	for pair in [["Preditivo", "predictive"], ["Backtracking", "backtracking"], ["CYK", "cyk"]]:
		var r: Dictionary = result[pair[1]]
		var text: String = "Resultado: " + AnalyzerScript.status(r) + "\n" + str(r.get("stats", "")) + "\n\n"
		text += "\n".join(PackedStringArray(r["trace"]))
		if not r["errors"].is_empty():
			text += "\n\n" + "\n".join(PackedStringArray(r["errors"]))
		set_page(pair[0], text)

	# Tabela CYK e derivação reconstruída
	fill_table(result["cyk"])

	# Resumo comparativo
	var summary := "[b]Resultado por método[/b]\n\n"
	summary += "Preditivo     " + color_status(result["predictive"]) + "   " + esc(result["predictive"]["stats"]) + "\n"
	summary += "Backtracking  " + color_status(result["backtracking"]) + "   " + esc(result["backtracking"]["stats"]) + "\n"
	summary += "CYK           " + color_status(result["cyk"]) + "   " + esc(result["cyk"]["stats"]) + "\n\n"

	for key in ["predictive", "backtracking", "cyk"]:
		for e in result[key]["errors"]:
			summary += "[color=orange]" + esc(str(e)) + "[/color]\n"

	var verdict := AnalyzerScript.verdict(result)
	var color := "green" if verdict.begins_with("ENTRADA") else ("red" if verdict.begins_with("ERRO") else "orange")
	summary += "\n[b][color=" + color + "]" + esc(verdict) + "[/color][/b]"
	set_page("Resumo", summary, true)
	tabs.current_tab = 0


func make_cell(text: String, tooltip: String, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_content_margin_all(4)
	panel.add_theme_stylebox_override("panel", style)
	panel.tooltip_text = tooltip
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", mono)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return panel


func fill_table(cyk: Dictionary) -> void:
	for child in table_grid.get_children():
		child.queue_free()

	var symbols: Array = cyk.get("symbols", [])
	var table: Array = cyk.get("table", [])
	var back: Array = cyk.get("back", [])
	var n := symbols.size()

	if n == 0:
		table_grid.columns = 1
		table_grid.add_child(make_cell("Entrada vazia: aceita por S0 → ε" if cyk.get("success", false) else "(sem tabela)", "", Color(0.2, 0.2, 0.2)))
		tree_label.text = ""
		return

	table_grid.columns = n + 1
	var header_color := Color(0.15, 0.22, 0.35)
	var empty_color := Color(0.18, 0.18, 0.18)
	var full_color := Color(0.22, 0.3, 0.22)
	var start_color := Color(0.2, 0.45, 0.2)

	for length in range(n, 0, -1):
		table_grid.add_child(make_cell("tam " + str(length), "", header_color))
		for start in range(n):
			if start > n - length:
				var spacer := Control.new()
				table_grid.add_child(spacer)
				continue
			var end := start + length - 1
			var cell: Array = table[start][end]
			var lines := PackedStringArray()
			for symbol in cell:
				var info: Array = back[start][end][symbol]
				if info.size() == 1:
					lines.append(symbol + " → " + str(info[0]))
				else:
					lines.append(symbol + " → " + info[1] + " " + info[2] +
						"   (" + info[1] + " ∈ [" + str(start) + "," + str(info[0]) + "], " +
						info[2] + " ∈ [" + str(info[0] + 1) + "," + str(end) + "])")
			var tooltip := "Trecho [" + str(start) + "," + str(end) + "]: " + \
				" ".join(PackedStringArray(symbols.slice(start, end + 1))) + "\n" + "\n".join(lines)
			var color := empty_color
			if not cell.is_empty():
				color = start_color if ("S0" in cell and start == 0 and end == n - 1) else full_color
			table_grid.add_child(make_cell("∅" if cell.is_empty() else "\n".join(PackedStringArray(cell)), tooltip, color))

	table_grid.add_child(make_cell("token", "", header_color))
	for i in range(n):
		table_grid.add_child(make_cell(str(i) + ": " + symbols[i], "", header_color))

	if cyk.get("tree", []).is_empty():
		tree_label.text = "\nS0 não está na célula do trecho completo: entrada rejeitada."
	else:
		tree_label.text = "\nDerivação reconstruída a partir da tabela:\n" + "\n".join(PackedStringArray(cyk["tree"]))
