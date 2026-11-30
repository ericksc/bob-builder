extends Control

const Pilot = preload("res://game/pilot.gd")
const SAVE_FILE := "user://flight-log.json"
const BG := Color("#101224")
const PANEL := Color("#191d32")
const RAISED := Color("#222742")
const BORDER := Color("#32395a")
const TEXT := Color("#f0f1ff")
const MUTED := Color("#aab1d0")
const LILAC := Color("#b7baff")
const GOLD := Color("#ffd582")
const GREEN := Color("#83e7b2")

const SUITS := {
	"standard": ["Celestial", "#aab3ff", 0],
	"ember": ["Solar Ember", "#ffa177", 100],
	"aurora": ["Aurora Green", "#78e2bb", 250],
	"crown": ["Crown Gold", "#ffd582", 450],
}
const NAMES := {"iris": "Iris Vega", "atlas": "Atlas Reed"}
const MILESTONE_REWARDS := [40, 80, 120, 160, 300]

var campaign: Dictionary
var save: Dictionary = {
	"pilot": "", "suit": "standard", "owned": ["standard"],
	"done": [], "coins": 0, "drafts": {}, "python": "",
}
var body: VBoxContainer
var header: HBoxContainer
var footer: Label
var editor: CodeEdit
var terminal: Label
var run_button: Button
var feedback_scroll: ScrollContainer
var mission_index := -1
var screen := "map"
var busy := false
var pid := -1
var response_path := ""
var request_path := ""
var run_started := 0
var run_serial := 0
var attempt_mission := -1
var display_message := ""
var show_hint := false
var show_example := false

func _ready() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game/campaign.json"))
	if not parsed is Dictionary:
		add_child(label("The mission archive could not be loaded.", 24, GOLD))
		set_process(false)
		return
	campaign = parsed
	var previous: Variant = null
	if FileAccess.file_exists(SAVE_FILE):
		previous = JSON.parse_string(FileAccess.get_file_as_string(SAVE_FILE))
	if previous is Dictionary:
		save.merge(previous, true)
	RenderingServer.set_default_clear_color(BG)
	show_screen("pilot" if save.pilot == "" else "map")

func _process(_delta: float) -> void:
	if not busy:
		return
	if FileAccess.file_exists(response_path):
		var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(response_path))
		if result is Dictionary:
			finish_attempt(result)
			return
	if Time.get_ticks_msec() - run_started > 32000:
		if OS.is_process_running(pid):
			OS.kill(pid)
		finish_attempt({"ok": false, "message": "Python did not return results. Check the interpreter in Settings."})

func _shortcut_input(event: InputEvent) -> void:
	if screen == "mission" and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER and (event.ctrl_pressed or event.meta_pressed):
			get_viewport().set_input_as_handled()
			run_mission()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_draft()

func persist() -> void:
	var file := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	if file == null:
		display_message = "Progress could not be written to disk."
		return
	file.store_string(JSON.stringify(save))

func save_draft() -> void:
	if screen == "mission" and is_instance_valid(editor) and mission_index >= 0:
		save.drafts[str(mission_index)] = editor.text
		persist()

func box(color: Color, outline: Color, radius: int = 14, padding: int = 14) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = outline
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style

func label(value: String, font_size: int = 16, color: Color = TEXT, wrap: bool = true) -> Label:
	var control := Label.new()
	control.text = value
	control.add_theme_font_size_override("font_size", font_size)
	control.add_theme_color_override("font_color", color)
	if wrap:
		control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return control

func vertical(spacing: int = 12) -> VBoxContainer:
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", spacing)
	return layout

func horizontal(spacing: int = 12) -> HBoxContainer:
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", spacing)
	return layout

func expand(control: Control) -> void:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func card(parent: Container, color: Color = PANEL, outline: Color = BORDER) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", box(color, outline, 16, 17))
	parent.add_child(panel)
	expand(panel)
	var layout := vertical()
	panel.add_child(layout)
	return layout

func action(parent: Container, title: String, callback: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", BG if primary else TEXT)
	button.add_theme_color_override("font_hover_color", BG if primary else TEXT)
	button.add_theme_color_override("font_pressed_color", BG if primary else TEXT)
	button.add_theme_color_override("font_focus_color", BG if primary else TEXT)
	button.add_theme_color_override("font_disabled_color", Color("#9aa1c7") if primary else MUTED)
	button.add_theme_stylebox_override("normal", box(LILAC if primary else RAISED, BORDER, 8, 8))
	button.add_theme_stylebox_override("hover", box(LILAC.lightened(.17) if primary else BORDER, LILAC, 8, 8))
	button.add_theme_stylebox_override("pressed", box(LILAC.darkened(.12) if primary else PANEL, LILAC, 8, 8))
	button.add_theme_stylebox_override("disabled", box(PANEL, BORDER, 8, 8))
	var focus := box(Color.TRANSPARENT, GOLD, 8, 8)
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func avatar(parent: Container, who: String, outfit: String, dimensions: Vector2) -> void:
	var portrait := Pilot.new()
	portrait.pilot = who
	portrait.suit = Color(SUITS[outfit][1])
	portrait.portrait_size = dimensions
	parent.add_child(portrait)

func completed(index: int) -> bool:
	return index in save.done

func cleared_rank(rank_index: int) -> bool:
	var first := rank_index * 3
	return completed(first) and completed(first + 1) and completed(first + 2)

func next_mission() -> int:
	for index in campaign.lessons.size():
		if not completed(index):
			return index
	return -1

func total_xp() -> int:
	var total := 0
	for index in campaign.lessons.size():
		if completed(index):
			total += int(campaign.lessons[index].xp)
	return total

func status_text() -> String:
	return "%s XP   /   %s coins" % [total_xp(), save.coins]

func title_block(kicker: String, title: String, description: String) -> void:
	body.add_child(label(kicker, 14, LILAC))
	body.add_child(label(title, 40))
	body.add_child(label(description, 17, MUTED))

func show_screen(destination: String) -> void:
	save_draft()
	screen = destination
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24 if side in ["left", "right"] else 16)
	add_child(margin)
	var root := vertical(12)
	margin.add_child(root)
	header = horizontal()
	root.add_child(header)
	var wordmark := label("PYTHON  /  ODYSSEY", 22, LILAC)
	expand(wordmark)
	header.add_child(wordmark)
	if save.pilot != "":
		action(header, "Campaign", show_screen.bind("map"))
		action(header, "Pilot", show_screen.bind("pilot"))
		action(header, "Shop", show_screen.bind("shop"))
		action(header, "Settings", show_screen.bind("settings"))
		var balance := label(status_text(), 15, GOLD, false)
		header.add_child(balance)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	body = vertical(12)
	expand(body)
	scroll.add_child(body)
	match screen:
		"pilot": build_pilots()
		"map": build_map()
		"mission": build_mission()
		"shop": build_shop()
		"settings": build_settings()
	footer = label("ODYSSEY FLIGHT SYSTEMS  /  PROGRESS SAVES ON THIS DEVICE", 13, MUTED)
	root.add_child(footer)

func build_pilots() -> void:
	title_block("FLIGHT ROSTER", "Choose your pilot", "Your pilot appears on the campaign map and in the mission terminal.")
	var options := horizontal(16)
	body.add_child(options)
	for who in NAMES:
		var profile := card(options, RAISED, LILAC if save.pilot == who else BORDER)
		avatar(profile, who, save.suit, Vector2(170, 190))
		profile.add_child(label(NAMES[who], 25))
		profile.add_child(label("Female pilot · Systems specialist" if who == "iris" else "Male pilot · Flight specialist", 16, MUTED))
		action(profile, "Continue as " + NAMES[who], select_pilot.bind(who), true)

func select_pilot(who: String) -> void:
	save.pilot = who
	persist()
	show_screen("map")

func build_map() -> void:
	var hero := card(body, RAISED, BORDER)
	var top := horizontal(20)
	hero.add_child(top)
	avatar(top, save.pilot, save.suit, Vector2(130, 144))
	var intro := vertical(5)
	expand(intro)
	top.add_child(intro)
	var upcoming := next_mission()
	intro.add_child(label("FLIGHT CONTROL  /  CAMPAIGN", 14, LILAC))
	intro.add_child(label("Chart your course", 38))
	intro.add_child(label("%s  ·  %s of %s missions cleared" % [NAMES[save.pilot], save.done.size(), campaign.lessons.size()], 16, MUTED))
	var controls := horizontal()
	intro.add_child(controls)
	if upcoming >= 0:
		action(controls, "Continue  ·  " + campaign.lessons[upcoming].title, open_mission.bind(upcoming), true)
	else:
		intro.add_child(label("CROWN STATION CLEARED  /  PYTHON ASCENDANT", 16, GOLD))
	var progress := ProgressBar.new()
	progress.max_value = campaign.lessons.size()
	progress.value = save.done.size()
	progress.show_percentage = false
	progress.custom_minimum_size.y = 8
	progress.add_theme_stylebox_override("background", box(BG, BORDER, 4, 0))
	progress.add_theme_stylebox_override("fill", box(LILAC, LILAC, 4, 0))
	hero.add_child(progress)
	for rank_index in campaign.ranks.size():
		var rank: Array = campaign.ranks[rank_index]
		var stage := card(body, PANEL, LILAC if upcoming >= 0 and upcoming / 3 == rank_index else BORDER)
		var row := horizontal()
		stage.add_child(row)
		var heading := label("%s  /  %s" % [rank[0], rank[1]], 21)
		expand(heading)
		row.add_child(heading)
		var medal := "Earned" if cleared_rank(rank_index) else "+%s bonus coins" % MILESTONE_REWARDS[rank_index]
		row.add_child(label("%s  ·  %s" % [rank[2], medal], 14, GOLD, false))
		stage.add_child(label(rank[3], 15, MUTED))
		var missions := horizontal(9)
		stage.add_child(missions)
		for index in range(rank_index * 3, rank_index * 3 + 3):
			var lesson: Dictionary = campaign.lessons[index]
			var unlocked := completed(index) or index == upcoming
			var mark := "✓  " if completed(index) else ("" if unlocked else "Locked  ·  ")
			var button := action(missions, mark + lesson.title, open_mission.bind(index), index == upcoming)
			button.disabled = not unlocked
			expand(button)

func open_mission(index: int) -> void:
	if not completed(index) and index != next_mission():
		return
	save_draft()
	mission_index = index
	show_hint = false
	show_example = false
	display_message = ""
	editor = null
	show_screen("mission")

func build_mission() -> void:
	var lesson: Dictionary = campaign.lessons[mission_index]
	var rank: Array = campaign.ranks[mission_index / 3]
	var source: Array = campaign.books[int(lesson.book)]
	var top := horizontal()
	body.add_child(top)
	var name := label("%s  /  %s" % [rank[0].to_upper(), lesson.topic.to_upper()], 14, LILAC)
	expand(name)
	top.add_child(name)
	top.add_child(label("CLEARED" if completed(mission_index) else "+%s XP  /  +%s coins" % [int(lesson.xp), int(lesson.coins)], 15, GOLD, false))
	body.add_child(label(lesson.title, 37))
	var columns := horizontal()
	body.add_child(columns)
	var briefing := card(columns)
	briefing.get_parent().custom_minimum_size.x = 300
	briefing.get_parent().size_flags_stretch_ratio = 0.65
	var pilot_row := horizontal(8)
	briefing.add_child(pilot_row)
	avatar(pilot_row, save.pilot, save.suit, Vector2(58, 70))
	pilot_row.add_child(label(NAMES[save.pilot], 17, LILAC, false))
	briefing.add_child(label("Mission briefing", 23))
	briefing.add_child(label(lesson.brief, 17))
	if lesson.pkg != "":
		briefing.add_child(label("Library loaded for this mission: " + lesson.pkg, 14, MUTED))
	briefing.add_child(label("Reading  /  " + source[0], 14, MUTED))
	action(briefing, "Open book reference", func() -> void: OS.shell_open(source[2]))
	action(briefing, "Toggle hint", toggle_hint)
	var hint := label(lesson.hint, 15, LILAC)
	hint.name = "Hint"
	hint.visible = show_hint
	briefing.add_child(hint)
	action(briefing, "Toggle worked solution", toggle_example)
	var solution := label(lesson.solution, 14, GOLD)
	solution.name = "Example"
	solution.visible = show_example
	briefing.add_child(solution)
	var station := card(columns, RAISED)
	station.get_parent().size_flags_stretch_ratio = 1.35
	var toolbar := horizontal()
	station.add_child(toolbar)
	var filename := label("mission.py", 17, LILAC)
	expand(filename)
	toolbar.add_child(filename)
	action(toolbar, "Reset code", reset_code)
	run_button = action(toolbar, "Run tests", run_mission, true)
	run_button.disabled = busy
	editor = CodeEdit.new()
	editor.custom_minimum_size.y = 245
	editor.gutters_draw_line_numbers = true
	editor.indent_size = 4
	editor.indent_use_spaces = true
	editor.indent_automatic = true
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor.text = save.drafts.get(str(mission_index), lesson.starter)
	var monospace := SystemFont.new()
	monospace.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "DejaVu Sans Mono", "monospace"])
	editor.add_theme_font_override("font", monospace)
	editor.add_theme_font_size_override("font_size", 16)
	editor.add_theme_color_override("font_color", TEXT)
	editor.add_theme_color_override("line_number_color", MUTED)
	editor.add_theme_stylebox_override("normal", box(BG, BORDER, 9, 9))
	var syntax := CodeHighlighter.new()
	for keyword in ["def", "return", "pass", "for", "in", "try", "except", "continue", "if", "yield", "import", "from", "else", "and"]:
		syntax.add_keyword_color(keyword, LILAC)
	syntax.add_color_region("#", "", MUTED, true)
	syntax.add_color_region("'", "'", GREEN)
	syntax.add_color_region('"', '"', GREEN)
	syntax.number_color = GOLD
	syntax.symbol_color = MUTED
	syntax.function_color = GREEN
	syntax.member_variable_color = TEXT
	editor.syntax_highlighter = syntax
	station.add_child(editor)
	station.add_child(label("TEST CONSOLE  /  CTRL + ENTER TO RUN", 13, MUTED))
	feedback_scroll = ScrollContainer.new()
	feedback_scroll.custom_minimum_size.y = 151
	feedback_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	station.add_child(feedback_scroll)
	terminal = label(display_message if display_message != "" else "Run your code to see test results.", 15, GREEN if completed(mission_index) else MUTED)
	expand(terminal)
	feedback_scroll.add_child(terminal)
	if completed(mission_index):
		var upcoming := next_mission()
		if upcoming >= 0:
			action(station, "Continue to " + campaign.lessons[upcoming].title, open_mission.bind(upcoming), true)
		else:
			action(station, "View completed campaign", show_screen.bind("map"), true)

func toggle_hint() -> void:
	show_hint = not show_hint
	body.find_child("Hint", true, false).visible = show_hint

func toggle_example() -> void:
	show_example = not show_example
	body.find_child("Example", true, false).visible = show_example

func reset_code() -> void:
	editor.text = campaign.lessons[mission_index].starter
	save_draft()
	editor.grab_focus()

func build_shop() -> void:
	title_block("FLIGHT OUTFITTER", "Pilot shop", "Spend your mission coins on suit colors for both pilots.")
	var shop := horizontal()
	body.add_child(shop)
	for outfit in SUITS:
		var item: Array = SUITS[outfit]
		var display := card(shop)
		avatar(display, save.pilot, outfit, Vector2(100, 120))
		display.add_child(label(item[0], 20))
		var owned: bool = outfit in save.owned
		var equipped: bool = save.suit == outfit
		display.add_child(label("Equipped" if equipped else ("Owned" if owned else "%s coins" % item[2]), 15, GOLD))
		var button := action(display, "Equipped" if equipped else ("Equip" if owned else "Buy & equip"), buy_or_equip.bind(outfit), owned and not equipped)
		button.disabled = equipped or (not owned and int(save.coins) < int(item[2]))

func buy_or_equip(outfit: String) -> void:
	if outfit not in save.owned:
		var cost := int(SUITS[outfit][2])
		if int(save.coins) < cost:
			return
		save.coins = int(save.coins) - cost
		save.owned.append(outfit)
	save.suit = outfit
	persist()
	show_screen("shop")

func build_settings() -> void:
	title_block("FLIGHT SYSTEMS", "Settings & reading", "The mission terminal runs your code with a local Python interpreter.")
	var options := card(body)
	options.add_child(label("Python executable", 23))
	options.add_child(label("Leave blank to use python on your PATH, or enter the full path to a Python executable. Data missions use NumPy, pandas, Matplotlib and scikit-learn.", 16, MUTED))
	var field := LineEdit.new()
	field.placeholder_text = "python"
	field.text = save.python
	field.custom_minimum_size.y = 38
	options.add_child(field)
	var result := label("", 15, GREEN)
	action(options, "Save interpreter", func() -> void:
		save.python = field.text.strip_edges().trim_prefix('"').trim_suffix('"')
		persist()
		result.text = "Interpreter setting saved."
	)
	options.add_child(result)
	options.add_child(label("Install the data libraries for your chosen Python interpreter:", 15))
	options.add_child(label("python -m pip install numpy pandas matplotlib scikit-learn", 15, LILAC))
	options.add_child(label("Run exercises you write or code you trust. The local interpreter has your account's normal file access.", 15, MUTED))
	var reading := card(body)
	reading.add_child(label("Reading library", 23))
	for source in campaign.books:
		action(reading, "%s  /  %s" % [source[0], source[1]], func() -> void: OS.shell_open(source[2]))

func run_mission() -> void:
	if busy or screen != "mission":
		return
	save_draft()
	var runner := ProjectSettings.globalize_path("user://odyssey_solver.py")
	var script_file := FileAccess.open(runner, FileAccess.WRITE)
	if script_file == null:
		terminal.text = "The Python runner could not be written to local storage."
		return
	script_file.store_string(FileAccess.get_file_as_string("res://game/solver.py"))
	script_file.close()
	run_serial += 1
	var run_id := "%s-%s-%s" % [OS.get_process_id(), Time.get_ticks_msec(), run_serial]
	request_path = ProjectSettings.globalize_path("user://request-" + run_id + ".json")
	response_path = ProjectSettings.globalize_path("user://result-" + run_id + ".json")
	var request := FileAccess.open(request_path, FileAccess.WRITE)
	if request == null:
		terminal.text = "The test request could not be written to local storage."
		return
	var lesson: Dictionary = campaign.lessons[mission_index]
	var grading := {"prelude": lesson.prelude, "checks": lesson.checks}
	request.store_string(JSON.stringify({"lesson": grading, "code": editor.text}))
	request.close()
	var python: String = "python" if save.python == "" else save.python
	pid = OS.create_process(python, PackedStringArray(["-E", runner, request_path, response_path]), false)
	if pid == -1:
		DirAccess.remove_absolute(request_path)
		terminal.text = "Python could not start. Set its executable path under Settings."
		return
	busy = true
	run_started = Time.get_ticks_msec()
	terminal.text = "Running Python tests…"
	attempt_mission = mission_index
	run_button.disabled = true

func finish_attempt(result: Dictionary) -> void:
	busy = false
	DirAccess.remove_absolute(request_path)
	if FileAccess.file_exists(response_path):
		DirAccess.remove_absolute(response_path)
	var attempt_index := attempt_mission
	if screen == "mission" and is_instance_valid(run_button):
		run_button.disabled = false
	var report: String = result.message
	if result.ok:
		if completed(attempt_index):
			report += "\n\nMission replay cleared."
		else:
			var lesson: Dictionary = campaign.lessons[attempt_index]
			var rank_index: int = attempt_index / 3
			save.done.append(attempt_index)
			save.coins = int(save.coins) + int(lesson.coins)
			report += "\n\nMISSION CLEARED  /  +%s XP  /  +%s coins" % [int(lesson.xp), int(lesson.coins)]
			if cleared_rank(rank_index):
				save.coins = int(save.coins) + MILESTONE_REWARDS[rank_index]
				report += "\nMILESTONE  /  %s  /  +%s bonus coins" % [campaign.ranks[rank_index][2], MILESTONE_REWARDS[rank_index]]
			persist()
	if screen == "mission" and mission_index == attempt_index:
		display_message = report
		if result.ok:
			show_screen(screen)
		else:
			terminal.text = report
			terminal.add_theme_color_override("font_color", GOLD)
	elif screen in ["map", "shop"] or bool(result.ok):
		show_screen(screen)
