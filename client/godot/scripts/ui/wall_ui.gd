extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const PAGE := 4
var panel := Control.new()
var field := LineEdit.new()
var post: Button
var prev: Button
var next: Button
var refresh: Button
var season: Button
var likes: Array[Button] = []
var rows: Array = []
var page := 0
var pending := ""
var status := ""
var rules := {}
var posts_used := 0
var likes_used := 0

func _ready() -> void:
	name = "WallUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = Vector2(792,368)
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	season = _button("赛季榜",333,8,82,_open_season)
	refresh = _button("刷新",426,8,80,_request.bind("info"))
	prev = _button("‹",518,8,52,_page.bind(-1))
	next = _button("›",658,8,52,_page.bind(1))
	MU.apply_close_button(_button("✕",727,8,46,queue_free))
	for i in PAGE:
		likes.append(_button("",644,65+i*51,126,_like.bind(i)))
	panel.add_child(field)
	field.position = Vector2(22,303)
	field.size = Vector2(565,44)
	field.add_theme_font_override("font",MU.body_font())
	field.add_theme_font_size_override("font_size",18)
	field.add_theme_stylebox_override("normal",PanelSkin.face(false))
	field.text_changed.connect(func(_text): _update())
	field.text_submitted.connect(func(_text): _post())
	post = _button("发布留言",598,303,172,_post)
	GameApp.wall_changed.connect(_reply)
	_request("info")

func _open_season() -> void:
	var ui := preload("res://scripts/ui/countseason_ui.gd").new()
	ui.kind = ui.Kind.WALL
	panel.hide()
	ui.tree_exited.connect(panel.show)
	add_child(ui)

func _fit() -> void:
	var k := minf(1.5,minf((size.x-16)/792,(size.y-16)/368))
	panel.scale = Vector2.ONE*k
	panel.position = (size-panel.size*k)*0.5

func _button(title: String,x: int,y: int,w: int,fn: Callable) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b,true)
	b.add_theme_font_override("font",MU.body_font())
	b.add_theme_font_size_override("font_size",17)
	b.text = title
	b.position = Vector2(x,y)
	b.size = Vector2(w,44)
	b.pressed.connect(fn)
	return b

func _page(delta: int) -> void:
	page += delta
	_update()

func _post() -> void:
	if not post.disabled: _request("post",field.text)

func _like(i: int) -> void:
	_request("like","",int(rows[page*PAGE+i].id))

func _request(action: String,text := "",id := 0) -> void:
	if pending != "": return
	pending = action
	status = "等待服务器…"
	_update()
	GameApp.wall_action(action,text,id)

func _reply(data: Dictionary) -> void:
	status = str(data.get("msg",""))
	if data.get("rows") is Array and data.get("rules") is Dictionary:
		rules = data.rules
		posts_used = int(data.posts)
		likes_used = int(data.likes)
		rows = data.rows
		field.max_length = int(rules.maxChars)
		field.placeholder_text = "写下冒险寄语 · 最多 %d 字" % field.max_length
		post.text = "发布 · %d 金币" % rules.postGold
		if pending == "post" and status.is_empty():
			field.clear()
			page = 0
		page = mini(page,_pages()-1)
	pending = ""
	_update()

func _pages() -> int:
	return maxi(1,ceili(float(rows.size())/PAGE))

func _update() -> void:
	var busy := pending != ""
	refresh.disabled = busy
	prev.disabled = busy or page == 0
	next.disabled = busy or page+1 >= _pages()
	field.editable = pending != "post" and not rules.is_empty()
	post.disabled = busy or rules.is_empty() or posts_used >= rules.dailyPosts or field.text.strip_edges().is_empty()
	for i in PAGE:
		var b := likes[i]
		var idx := page*PAGE+i
		b.visible = idx < rows.size()
		if not b.visible: continue
		var row: Dictionary = rows[idx]
		b.disabled = busy or row.mine or row.liked or likes_used >= rules.dailyLikes
		b.text = ("我的" if row.mine else ("已赞" if row.liked else "点赞")) + " · %d" % row.likes
		PanelSkin.chip(b,not b.disabled)
	panel.queue_redraw()

func _text(x: int,y: int,s: String,px: int,color: Color,width := -1) -> void:
	panel.draw_string(MU.title_font() if px > 20 else MU.body_font(),Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,width,px,color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO,panel.size)
	PanelSkin.draw_window(panel,rect)
	MU.draw_gold_corners(panel,rect.grow(-4),20)
	_text(24,40,"世界留言墙",26,MU.GOLD_HI)
	if not rules.is_empty():
		_text(166,36,"留言 %d/%d  ·  赞 %d/%d" % [posts_used,rules.dailyPosts,likes_used,rules.dailyLikes],15,MU.TEXT_SUB,162)
	_text(584,36,"%02d / %02d" % [page+1,_pages()],16,MU.GOLD)
	for i in PAGE:
		var idx := page*PAGE+i
		if idx >= rows.size(): break
		var r: Dictionary = rows[idx]
		var y := 87+i*51
		panel.draw_rect(Rect2(20,y-24,752,48),Color("30251a") if i%2==0 else Color("211c16"))
		_text(33,y+6,"◆",15,MU.GOLD_DIM)
		_text(62,y-1,r.name,17,MU.GOLD_HI,156)
		_text(62,y+18,r.stamp,14,MU.TEXT_SUB)
		_text(229,y+6,r.text,18,MU.TEXT_MAIN,405)
	if rows.is_empty(): _text(280,167,"还没有留言，来写下第一条吧",18,MU.TEXT_SUB)
	var hint := status
	if hint.is_empty() and not rules.is_empty(): hint = "点赞每次 %d 金币    ·    每日 00:00 重置次数    ·    仅保留最新 50 条" % rules.likeGold
	_text(24,288,hint,16,MU.GOLD if not status.is_empty() else MU.TEXT_SUB)
