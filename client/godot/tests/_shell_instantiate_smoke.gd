extends SceneTree

func _init() -> void:
	var paths: PackedStringArray = [
		"res://scenes/mu_tip_dialog.tscn",
		"res://scenes/mu_update_dialog.tscn",
		"res://scenes/mu_welcome_dialog.tscn",
		"res://scenes/mu_account_warn_dialog.tscn",
		"res://scenes/mu_account_ban_dialog.tscn",
		"res://scenes/mu_register_dialog.tscn",
		"res://scenes/mu_payment_dialog.tscn",
		"res://scenes/mu_reward_dialog.tscn",
		"res://scenes/mu_floatview.tscn",
		"res://scenes/mu_account_list.tscn",
		"res://scenes/mu_mus_dialog.tscn",
		"res://scenes/mu_googlepay.tscn",
		"res://scenes/mu_webview_toolbar.tscn",
		"res://scenes/mu_activity_login.tscn",
		"res://scenes/mu_confirm_dialog.tscn",
		"res://scenes/mu_progress_dialog.tscn",
		"res://scenes/mu_msg_tip_dialog.tscn",
			"res://scenes/mu_error_dialog.tscn",
			"res://scenes/mu_top_toast.tscn",
	]
	var failed := 0
	for p in paths:
		var sc: PackedScene = load(p) as PackedScene
		if sc == null:
			push_error("LOAD_FAIL " + p)
			failed += 1
			continue
		var n := sc.instantiate()
		if n == null:
			push_error("INST_FAIL " + p)
			failed += 1
			continue
		print("INST_OK ", p, " name=", n.name)
		n.free()
	if failed > 0:
		print("INST_DONE failed=", failed)
		quit(1)
	print("INST_DONE failed=0")
	quit(0)
