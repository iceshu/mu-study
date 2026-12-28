extends SceneTree

## Headless smoke: preload key scripts/scenes touched by dye/platform/role UI, then quit.
func _init() -> void:
	var paths: PackedStringArray = [
		"res://autoload/game_app.gd",
		"res://scripts/game/entity_view.gd",
		"res://scripts/ui/item_detail.gd",
		"res://scripts/ui/login_ui.gd",
		"res://scripts/ui/platform_select.gd",
		"res://scripts/ui/role_input.gd",
		"res://scripts/ui/params_config.gd",
		"res://scripts/ui/mu_theme.gd",
		"res://scripts/ui/equip_panel.gd",
		"res://scripts/net/handlers/inventory.gd",
		"res://scripts/net/proto.gd",
	]
	var failed := 0
	for p in paths:
		var r: Resource = load(p)
		if r == null:
			push_error("LOAD_FAIL " + p)
			failed += 1
		else:
			print("LOAD_OK " + p)
	var scenes: PackedStringArray = [
		"res://scenes/boot.tscn",
		"res://scenes/platform_select.tscn",
		"res://scenes/role_input.tscn",
		"res://scenes/params_config.tscn",
		"res://scripts/ui/mu_confirm_dialog.gd",
		"res://scenes/mu_confirm_dialog.tscn",
		"res://scripts/ui/mu_tip_dialog.gd",
		"res://scenes/mu_tip_dialog.tscn",
		"res://scripts/ui/mu_update_dialog.gd",
		"res://scenes/mu_update_dialog.tscn",
		"res://scripts/ui/mu_welcome_dialog.gd",
		"res://scenes/mu_welcome_dialog.tscn",
	]
	for p in scenes:
		var sc: Resource = load(p)
		if sc == null:
			push_error("LOAD_FAIL " + p)
			failed += 1
		else:
			print("LOAD_OK " + p)
	if failed > 0:
		print("SMOKE_FAIL count=" + str(failed))
		quit(1)
	print("SMOKE_OK")
	quit(0)
