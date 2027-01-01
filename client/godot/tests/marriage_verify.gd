extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/marriage2-g269/after"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func capture(ui, dim: Vector2i, tag: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(Rect2(Vector2.ZERO,Vector2(dim)).encloses(ui.panel.get_global_rect()), "fits %s" % dim)
	for button in [ui.primary,ui.secondary,ui.picker,ui.claim,ui.trial,ui.invite,ui.refresh,ui.bond]:
		if button.visible: check(ui.panel.get_global_rect().encloses(button.get_global_rect()),button.text)
	var img := root.get_texture().get_image()
	check(img.get_size()==dim and img.save_png(OUT+"/%s_%dx%d.png" % [tag,dim.x,dim.y])==OK,tag)

func merged(base: Dictionary, extra: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(extra,true)
	return d

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	var handler = load("res://scripts/net/handlers/social.gd").new(app)
	var route = handler.routes()[1147]
	check(Proto.C2S_MARRIAGE == 1146 and route.is_valid(),"protocol")
	DirAccess.make_dir_recursive_absolute(OUT)
	var now := 1800000000
	var data := {"now":now,"weddingGold":100000,"divorceGold":50000,"reward":500000,"bonus":10,"minIntimacy":100}
	for dim in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dim
		await process_frame
		handler.handle_friend(1141,0,{"rows":[{"kind":"friend","name":"苍月剑心","online":true,"points":78,"map":"lorencia","unread":0,"last":now}]})
		route.call(1147,0,data)
		var friends = hud.open_friends()
		friends.marriage.pressed.emit()
		var ui = friends.get_node("MarriageUI")
		check(ui.picker.item_count==2,"online friend")
		ui.picker.select(1)
		ui.picker.item_selected.emit(1)
		check(ui.primary.disabled and ui._proposal_gap()==22,"proposal shortfall")
		await capture(ui,dim,"proposal")
		handler.handle_friend(1141,0,{"rows":[{"kind":"friend","name":"苍月剑心","online":true,"points":100,"map":"lorencia","unread":0,"last":now}]})
		check(not ui.primary.disabled and ui.picker.selected==1,"threshold reached")
		route.call(1147,0,merged(data,{"proposal":"苍月剑心","expires":now+120}))
		check(ui.primary.text=="接受求婚" and ui.secondary.text=="婉拒","offer")
		var married := merged(data,{"spouse":"苍月剑心","line":"苍月剑心 的伴侣","level":92,"online":true,"points":378,"trialSeconds":240,"trialGuards":4,"trialBoss":"哥布林王","trialPoints":50,"bondProgress":23,"bondStep":10,"bondGold":5000,"destination":"勇者大陆","sameMap":true,"since":now-367*86400,"claimAt":now-86400})
		route.call(1147,0,married)
		check(ui.claim.visible and not ui.primary.disabled,"anniversary & jump")
		check(ui.bond.text=="领取 10000 金币" and not ui.invite.disabled,"bulk payout & party")
		check(ui._bond_remainder()==3 and ui.claim.text=="领取 500000 金币","retained progress and anniversary amount")
		check(ui._trial_preview()=="240 秒内击败 4 名守卫和哥布林王","trial preview")
		await capture(ui,dim,"marriage")
		route.call(1147,0,merged(married,{"jumpBlock":"副本内不可传送","sameMap":false,"bondProgress":3,"claimAt":now+7200}))
		check(ui.primary.disabled and ui.bond.disabled and ui.invite.disabled,"blocked destination & remainder")
		check(ui.bond.text=="还差 7 点" and not ui.claim.visible,"next reward gap")
		await capture(ui,dim,"progress")
		route.call(1147,0,merged(married,{"trialPoints":0,"bondProgress":10}))
		check(ui.trial.disabled and ui._bond_remainder()==0 and not ui.bond.disabled,"closed trial and exact milestone")
		route.call(1147,0,merged(married,{"online":false,"sameMap":false}))
		check(ui.primary.disabled and not ui.bond.disabled,"offline rewards")
		route.call(1147,0,married)
		ui.secondary.pressed.emit()
		check(ui.confirm and not ui.claim.visible,"divorce confirmation")
		route.call(1147,0,merged(married,{"jumpAt":now+600,"divorceAt":now+200}))
		check(ui.primary.disabled and ui.secondary.disabled,"server cooldowns")
		friends.queue_free()
		await process_frame
	print("marriage_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
