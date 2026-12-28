extends SceneTree

const GameplayView = preload("res://GameplayView.gd")
const Main = preload("res://Main.gd")

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var view = GameplayView.new()
	root.add_child(view)
	await process_frame
	var expected := {
		"NAVIGATION": ["DENSITY SCAN", "PLOT ROUTE", "EXPRESS", "SINGLE STEP", "PAUSE", "RESUME", "CANCEL"],
		"TRADING": ["DOCK · OPEN PORT", "PORT INFORMATION", "BANK BALANCE"],
		"COMMUNICATIONS": ["CHAT", "MAIL", "BROADCASTS", "NOTICES", "OFFERS", "BOUNTIES", "PLAYERS"],
		"COMPUTER": ["PLAYER INFO", "SHIP STATUS", "SECTOR INFO", "DETAILED SCAN"],
	}
	for index in range(1, view.WORKSPACES.size()):
		view._on_workspace_tab_changed(index)
		await process_frame
		var text := _button_text(view.workspace_controls_column)
		for required in expected[view.WORKSPACES[index]]:
			_check(text.has(required), "%s workspace is missing %s" % [view.WORKSPACES[index], required])
		_check(view.center_split.visible, "%s workspace lost the graphical sector viewport" % view.WORKSPACES[index])
		_check(view.workspace_stack.get_parent() == view.center_split, "%s workspace controls are not in the viewport's second column" % view.WORKSPACES[index])
		_check(view.workspace_stack.size_flags_vertical == Control.SIZE_EXPAND_FILL, "%s workspace did not fill the viewport column" % view.WORKSPACES[index])
		if view.WORKSPACES[index] == "COMPUTER":
			_check(not view.workspace_controls.visible, "%s retained a duplicate shortcut panel" % view.WORKSPACES[index])
			_check(view.command_menu.visible, "%s did not open its integrated command surface" % view.WORKSPACES[index])
		if view.WORKSPACES[index] == "COMMUNICATIONS":
			_check(view.workspace_controls.visible, "Communications workspace is not visible")
			_check(not view.command_menu.visible, "Communications retained the generic command catalogue")
		if view.WORKSPACES[index] == "TRADING":
			_check(not view.command_menu.visible, "Trading retained the generic command catalogue")
	view._on_workspace_tab_changed(0)
	await process_frame
	_check(view.center_split.visible, "Sector workspace did not show the graphical sector viewport")
	_check(_find_button(view.command_panel, "DENSITY SCAN") != null, "Sector viewport menu did not expose adjacent-sector scanning")
	view._on_workspace_tab_changed(1)
	await process_frame
	var destination := view.workspace_controls_column.find_child("NavigationDestination", true, false) as LineEdit
	_check(destination != null, "navigation destination control was not created")
	var plot_route := _find_button(view.workspace_controls_column, "PLOT ROUTE")
	var express := _find_button(view.workspace_controls_column, "EXPRESS")
	_check(plot_route != null and plot_route.disabled, "Plot Route was enabled before a destination was entered")
	_check(express != null and express.disabled, "Express was enabled before a route was plotted")
	if destination != null:
		destination.text = "999"
		destination.text_changed.emit(destination.text)
	_check(plot_route != null and not plot_route.disabled, "Plot Route did not enable for a valid destination")
	_check(express != null and express.disabled, "Express enabled before the route was plotted")
	view.show_planned_route([1, 2, 999], 999)
	_check(express != null and not express.disabled, "Express remained disabled after the route was plotted")
	view.show_command_result("Scan adjacent sectors", {"sector_id": 999, "adjacent_sectors": [{"to_sector": 331}]})
	_check(view.information_panel.visible, "Navigation scan result did not reveal the Information panel")
	view._on_workspace_tab_changed(4)
	await process_frame
	view._on_workspace_tab_changed(1)
	await process_frame
	destination = view.workspace_controls_column.find_child("NavigationDestination", true, false) as LineEdit
	_check(destination != null and destination.text == "999", "navigation destination was lost when switching workspaces")
	_check(not view.workspace_status.text.contains("server-backed commands and results"), "workspace status exposed developer-oriented placeholder text")
	_check(not view._note_content.visible, "private sector note editor is expanded by default")
	view._toggle_note_section()
	_check(view._note_content.visible, "private sector note editor did not expand")
	_check(view._note_toggle.text.contains("▾"), "expanded note editor did not update its toggle")
	view._on_workspace_tab_changed(4)
	view.command_menu.select_category("MAIL & SUBSCRIPTIONS")
	await process_frame
	var send_mail := _find_button(view.command_menu._action_list, "Send mail")
	_check(send_mail != null, "Computer command catalogue did not expose Send mail")
	if send_mail != null:
		send_mail.pressed.emit()
		await process_frame
		_check(view.command_menu._inline_form_panel.visible, "routine command parameters did not open inline")
		_check(not view.command_menu._form_dialog.visible, "routine command parameters still opened a modal")
	await _check_small_windows(view)
	view.queue_free()
	if failures.is_empty():
		print("Godot workspace layout tests: %d checks passed" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("Godot workspace layout tests: %d failed" % failures.size())
		quit(1)

func _check_small_windows(view) -> void:
	view.set_snapshot({"authenticated": true,
		"hud": {"sector_id": 4, "player_name": "Brian", "ship_name": "Used Scout Marauder", "credits": 5000, "turns_remaining": 198},
		"ship": {"has_long_range_scanner": true},
		"sector": {"sector_id": 4, "name": "Fedspace 4", "beacon": "The Federation -- Do Not Dump!", "adjacent_sector_ids": [1, 3, 5, 519], "planets": [{"planet_id": 4, "name": "Terra", "class": "M"}]}})
	var layout: Control = view.top_row.get_parent().get_parent().get_parent()
	# The narrow layout takes over below 980.
	var minimum: Vector2i = Main.MINIMUM_WINDOW_SIZE
	for width in [minimum.x, 800, 979, 980, 1015, 1152, 1400]:
		view.size = Vector2(width, minimum.y)
		for index in view.WORKSPACES.size():
			view._on_workspace_tab_changed(index)
			for _frame in 4:
				await process_frame
			var end: Vector2 = layout.get_global_rect().end
			_check(end.x <= width - 18 and end.y <= minimum.y - 14, "%s workspace needs %s in a %s window" % [view.WORKSPACES[index], end, view.size])
		_check(minf(view.sector_title.size.x, view.player_label.size.x) >= 150.0, "header names shrink to %d and %d px in a %s window" % [view.sector_title.size.x, view.player_label.size.x, view.size])
		_check(absf(view.credits_label.get_global_rect().get_center().y - view.turns_label.get_global_rect().get_center().y) < 4.0, "credits and turns are not on one line in a %s window" % view.size)
	view._on_workspace_tab_changed(0)
	for window_size in [minimum, Vector2i(1015, 560), Vector2i(1152, 648), Vector2i(1400, 900)]:
		view.size = window_size
		for _frame in 4:
			await process_frame
		var planet: Dictionary = view.sector_view._sprite_nodes["planet:4"]
		var radius: float = planet["hit_shape"].shape.radius
		var center: Vector2 = planet["root"].global_position
		var beacon: Rect2 = view.sector_view._beacon_panel.get_global_rect()
		_check(center.distance_to(center.clamp(beacon.position, beacon.end)) >= radius * 0.9, "planet covers the beacon notice in a %s window" % str(window_size))
		view._route_panel.visible = false
		view.clear_hover_hint("")
		await process_frame
		_check(view.toast_panel.visible and not beacon.intersects(view.toast_panel.get_global_rect()), "notification covers the beacon notice in a %s window" % str(window_size))

func _button_text(node: Node) -> Array[String]:
	var result: Array[String] = []
	for child in node.get_children():
		if child is Button:
			result.append(str(child.text))
		result.append_array(_button_text(child))
	return result

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)

func _find_button(node: Node, label: String) -> Button:
	for child in node.get_children():
		if child is Button and str(child.text) == label:
			return child
		var nested := _find_button(child, label)
		if nested != null:
			return nested
	return null
