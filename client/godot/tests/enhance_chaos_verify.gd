extends SceneTree
class CaptureClient extends MirClient:
	var requests := []
	func is_open() -> bool:
		return true
	func send_cmd(cmd: int, payload: Variant = {}, _seq: int = -1) -> int:
		requests.append(payload)
		return 1

var failures := 0
var app: Node
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ")+text)
	if not ok: failures += 1
func run() -> void:
	app = root.get_node("GameApp")
	app.offline = true
	var server := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../server/internal/proto/msg.go"))
	var client := FileAccess.get_file_as_string("res://scripts/net/proto.gd")
	for pair in [["CmdC2SEnhance","C2S_ENHANCE"],["CmdS2CEnhanceResult","S2C_ENHANCE_RESULT"],["CmdC2SChaosCombine","C2S_CHAOS_COMBINE"],["CmdS2CChaosResult","S2C_CHAOS_RESULT"],["CmdC2SUnsocket","C2S_UNSOCKET"],["CmdS2CUnsocketResult","S2C_UNSOCKET_RESULT"]]:
		var a := RegEx.new()
		a.compile(pair[0]+"\\s+uint16\\s*=\\s*(\\d+)")
		var b := RegEx.new()
		b.compile("const "+pair[1]+"\\s*:=\\s*(\\d+)")
		check(a.search(server).get_string(1)==b.search(client).get_string(1),pair[0])
	for spec in [["EnhanceReq",app.enhance_payload(2,3)],["ChaosReq",app.chaos_payload(7,[1,2])],["UnsocketReq",app.unsocket_payload(2,3,0)]]:
		var re := RegEx.new()
		re.compile("type "+spec[0]+" struct \\{([^}]+)\\}")
		var tags := RegEx.new()
		tags.compile('json:"([^"]+)"')
		var found := tags.search_all(re.search(server).get_string(1))
		check(found.size()==spec[1].size(),spec[0]+" field count")
		for tag in found: check(spec[1].has(tag.get_string(1)),spec[0]+" "+tag.get_string(1))
	check(app.enhance_payload(2,3)=={"itemSlot":2,"jewelSlot":3,"useCharm":false},"bag indexes exact")
	check(app.chaos_payload(7,[1,2])=={"npcId":7,"slots":[1,2]},"NPC and slot array exact")
	check(app.unsocket_payload(2,3,0)=={"itemSlot":2,"jewelSlot":3,"socket":0},"unsocket payload socket=0")
	check(app.unsocket_payload(2,3,2)=={"itemSlot":2,"jewelSlot":3,"socket":2},"unsocket payload socket=2")
	seed_inventory()
	var enhance = load("res://scripts/ui/enhance_ui.gd").new()
	root.add_child(enhance)
	enhance.open_item(0)
	enhance.select_jewel(1)
	check(enhance.reason().is_empty(),"soul +7 permitted")
	enhance.pending = true
	var before: Dictionary = app.inventory.bag.duplicate(true)
	check(enhance.displayed_level==7,"level before reply")
	app._on_frame(1046,0,{"ok":true,"success":false,"level":6,"itemSlot":0})
	check(app.inventory.bag==before and enhance.displayed_level==6,"failure shows server level without changing bag")
	enhance.waiting_sync = false
	enhance.pending = true
	app._on_frame(1046,0,{"ok":true,"success":true,"level":8,"itemSlot":0})
	check(app.inventory.bag==before and enhance.displayed_level==8,"success level only after result; bag waits for 1026")
	app._on_frame(1026,0,{"gold":6000,"slots":[{"slot":0,"tplId":1,"count":1,"lvl":8}]})
	check(app.inventory.bag[0].lvl==8 and not enhance.waiting_sync,"1026 authoritative refresh")
	verify_batch(enhance)
	enhance.queue_free()
	await process_frame
	# N7: unsocket button + 1098 result does not mutate bag until 1026.
	seed_socketed_inventory()
	var u = load("res://scripts/ui/enhance_ui.gd").new()
	root.add_child(u)
	u.open_item(0)
	check(u.unsocket_btn != null and u.unsocket_btn.visible, "unsocket button visible for socketed gear")
	check(not u.unsocket_reason().is_empty(), "unsocket needs seed jewel first")
	u.select_jewel(1)
	check(u.unsocket_reason().is_empty(), "seed jewel + gold permits unsocket")
	check(not u.unsocket_btn.disabled, "unsocket button enabled")
	check(u.summary.text.contains("已镶嵌 2 孔") or u.summary.text.contains("卸孔"), "summary shows socket / unsocket line")
	u.mode = "unsocket"
	u.pending = true
	before = app.inventory.bag.duplicate(true)
	var gold_before := int(app.inventory.gold)
	app._on_frame(1098,0,{"ok":true,"success":true,"itemSlot":0,"socket":2,"msg":"ok"})
	check(app.inventory.bag==before and app.inventory.gold==gold_before, "unsocket success keeps bag until 1026")
	check(u.message.text.contains("卸孔成功"), "unsocket success feedback")
	app._on_frame(1026,0,{"gold":40000,"slots":[{"slot":0,"tplId":1,"count":1,"lvl":7,"exc":["socket:1"]},{"slot":1,"tplId":205,"count":1}]})
	check(socket_rank(app.inventory.bag[0])==1 and not u.waiting_sync, "1026 refreshes socket summary after unsocket")
	check(u.summary.text.contains("已镶嵌 1 孔") or u.summary.text.contains("孔1") or u.summary.text.contains("卸孔"), "rebuild shows reduced sockets")
	u.queue_free()
	await process_frame
	seed_inventory()
	var chaos = load("res://scripts/ui/chaos_ui.gd").new()
	chaos.npc_id = 3
	root.add_child(chaos)
	chaos.slots = [0]
	check(not str(chaos.materials().reason).is_empty(),"refuse without Maya")
	chaos.slots = [0,2]
	app.inventory.gold = 4999
	check(chaos.materials().reason=="金币不足 5000","refuse without 5000 gold")
	app.inventory.gold = 6000
	chaos.slots = [0,1,2]
	check(chaos.materials().rate==63,"20 + 7*5 + 2*4 = 63 percent")
	chaos.pending = true
	before = app.inventory.bag.duplicate(true)
	app._on_frame(1048,0,{"ok":true,"success":false,"rate":63})
	check(app.inventory.bag==before and app.inventory.gold==6000,"chaos failure waits for inventory sync")
	chaos.queue_free()
	await process_frame
	if OS.get_cmdline_user_args().has("--screenshots"):
		await screenshots()
	print("ENHANCE_CHAOS failures=",failures)
	quit(1 if failures else 0)
func verify_batch(ui) -> void:
	var old = app.client
	var net := CaptureClient.new()
	app.client = net
	app.offline = false
	var gear := {"slot":0,"tplId":1,"count":1,"lvl":9,"pity":2}
	var jewels := {"slot":1,"tplId":202,"count":5}
	var sync := {"gold":30000,"slots":[gear,jewels,{"slot":2,"tplId":210,"count":1}],"pityRules":{"cap":4,"step":10,"charm":210,"boost":15}}
	app._on_frame(1026,0,sync)
	ui.open_item(0)
	ui.select_jewel(1)
	check(ui.batch_plan().size()==2 and ui.batch_btn.text.contains("30000"),"batch capped by cumulative gold")
	ui.toggle_charm()
	check(not ui.batch_btn.visible,"charm is single use only")
	ui.toggle_charm()
	sync.gold = 90000
	app._on_frame(1026,0,sync)
	check(ui.batch_plan().size()==3,"maximum three rolls")
	ui.start_batch()
	ui.start_batch()
	app._on_frame(1046,0,{"ok":true,"itemSlot":0,"success":true,"level":10})
	check(net.requests==[app.enhance_payload(0,1,false)] and ui.waiting_sync,"no duplicate or early request")
	gear.lvl = 10
	gear.pity = 0
	jewels.count = 4
	sync.gold = 80000
	app._on_frame(1026,0,sync)
	check(net.requests.size()==2 and ui.pending,"continue only after matching sync")
	app._on_frame(1046,0,{"ok":true,"itemSlot":0,"success":false,"level":0})
	gear.lvl = 0
	app._on_frame(1026,0,sync)
	check(net.requests.size()==2 and ui.batch.is_empty(),"failure cancels remaining rolls")
	gear.lvl = 5
	jewels.tplId = 201
	app._on_frame(1026,0,sync)
	check(not ui.batch_btn.visible,"never cross jewel tiers")
	gear.lvl = 1
	app._on_frame(1026,0,sync)
	ui.start_batch()
	app._on_frame(1046,0,{"ok":true,"itemSlot":0,"success":true,"level":2})
	gear.lvl = 2
	jewels.count = 3
	gear.tplId = 2
	app._on_frame(1026,0,sync)
	check(net.requests.size()==3 and ui.batch.is_empty(),"replaced gear cancels batch")
	ui.start_batch()
	app._on_frame(1046,0,{"ok":false,"itemSlot":0,"msg":"rejected"})
	check(not ui.pending and ui.batch.is_empty() and not ui.waiting_sync,"rejection unlocks without sync")
	ui.start_batch()
	for level in [3,4,5]:
		app._on_frame(1046,0,{"ok":true,"itemSlot":0,"success":true,"level":level})
		gear.lvl = level
		jewels.count -= 1
		app._on_frame(1026,0,sync)
	check(net.requests.size()==7 and ui.batch.is_empty() and ui.message.text.contains("连强完成"),"three successes finish without extra send")
	app.offline = true
	app.client = old

func socket_rank(it: Dictionary) -> int:
	var n := 0
	for raw in it.get("exc", []):
		var code := str(raw)
		if code.begins_with("socket:"):
			n = maxi(n, int(code.get_slice(":", 1)))
	return n
func seed_inventory() -> void:
	app.inventory.apply_sync({"gold":6000,"slots":[{"slot":0,"tplId":1,"count":1,"lvl":7},{"slot":1,"tplId":202,"count":2},{"slot":2,"tplId":203,"count":1},{"slot":3,"tplId":201,"count":3}],"equip":[]})
func seed_socketed_inventory() -> void:
	app.inventory.apply_sync({"gold":60000,"slots":[{"slot":0,"tplId":1,"count":1,"lvl":7,"exc":["socket:1","socket:2"]},{"slot":1,"tplId":205,"count":2},{"slot":2,"tplId":203,"count":1}],"equip":[]})
func shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/home/hatch/workspace/verification/enhance-chaos/"+name+".png")
func screenshots() -> void:
	for resolution in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = resolution
		var suffix := "_%dx%d" % [resolution.x,resolution.y]
		seed_inventory()
		var e = load("res://scripts/ui/enhance_ui.gd").new()
		root.add_child(e)
		e.open_item(0)
		e.select_jewel(1)
		await shot("enhance"+suffix)
		e.pending = true
		e.result({"ok":true,"success":true,"itemSlot":0,"level":8})
		await shot("enhance_success"+suffix)
		e.pending = true
		e.result({"ok":true,"success":false,"itemSlot":0,"level":6})
		await shot("enhance_failure"+suffix)
		e.queue_free()
		await process_frame
		seed_socketed_inventory()
		var u = load("res://scripts/ui/enhance_ui.gd").new()
		root.add_child(u)
		u.open_item(0)
		u.select_jewel(1)
		await shot("unsocket"+suffix)
		u.mode = "unsocket"
		u.pending = true
		u.unsocket_result({"ok":true,"success":true,"itemSlot":0,"socket":2})
		await shot("unsocket_success"+suffix)
		u.queue_free()
		await process_frame
		seed_inventory()
		var c = load("res://scripts/ui/chaos_ui.gd").new()
		c.npc_id = 3
		root.add_child(c)
		c.slots = [0,1,2]
		c.rebuild()
		await shot("chaos"+suffix)
		c.pending = true
		c.result({"ok":true,"success":true,"rate":63,"resultTplId":403})
		await shot("chaos_success"+suffix)
		c.pending = true
		c.result({"ok":true,"success":false,"rate":63})
		await shot("chaos_failure"+suffix)
		c.queue_free()
		await process_frame
