extends HFlowContainer
## Wrap whole rewards so quantities never break away from their icons.
const MU = preload("res://scripts/ui/mu_theme.gd")

func _init() -> void:
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 4)

func display(rewards: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var experience := int(rewards.get("exp", 0))
	var gold := int(rewards.get("gold", 0))
	if experience > 0:
		_chip("✦ 经验  %d" % experience)
	if gold > 0:
		_chip("● 金币  %d" % gold)
	for item in rewards.get("items", []):
		var id := int(item.tplId)
		_chip("%s  ×%d" % [ServerRules.item_name(id), int(item.count)], id)
	visible = get_child_count() > 0

func _chip(text: String, item_id := 0) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MU._flat_box(Color("1a140e"), Color("886531"), 1, 4, 8, 3))
	add_child(card)
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 28
	card.add_child(line)
	var path := "res://assets/ui/icons/item_%d.png" % item_id
	if item_id > 0 and ResourceLoader.exists(path):
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = load(path)
		line.add_child(icon)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", MU.GOLD_HI)
	line.add_child(label)
