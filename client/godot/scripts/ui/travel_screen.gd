## Opaque transition backdrop. Reads published tables only; never starts resource work.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const BRONZE := Color("856333")
const DEFAULT_ART := preload("res://assets/ui/backdrops/login_backdrop.jpg")
const MAP_ART := {
	"devias": preload("res://assets/ui/backdrops/loading_devias.jpg"),
	"dungeon": preload("res://assets/ui/backdrops/loading_dungeon.jpg"),
	"noria": preload("res://assets/ui/backdrops/loading_noria.jpg"),
	"atlans": preload("res://assets/ui/backdrops/loading_atlans.jpg"),
	"tarkan": preload("res://assets/ui/backdrops/loading_tarkan.jpg"),
	"icarus": preload("res://assets/ui/backdrops/loading_icarus.jpg"),
	"raklion": preload("res://assets/ui/backdrops/loading_raklion.jpg"),
	"elbeland": preload("res://assets/ui/backdrops/loading_elbeland.jpg"),
	"darkforest": preload("res://assets/ui/backdrops/loading_darkforest.jpg"),
	"crywolf": preload("res://assets/ui/backdrops/loading_crywolf.jpg"),
	"kanturu_ruins": preload("res://assets/ui/backdrops/loading_kanturu.jpg"),
	"kanturu": preload("res://assets/ui/backdrops/loading_kanturu.jpg"),
	"kalima": preload("res://assets/ui/backdrops/loading_kalima.jpg"),
	"karutan": preload("res://assets/ui/backdrops/loading_karutan.jpg"),
	"loren": preload("res://assets/ui/backdrops/loading_loren.jpg"),
	"bloodcastle": preload("res://assets/ui/backdrops/loading_bloodcastle.jpg"),
	"devilsquare": preload("res://assets/ui/backdrops/loading_devilsquare.jpg"),
}
var _art: Texture2D = DEFAULT_ART
var _band := GradientTexture2D.new()
var destination := "奇迹大陆"
var percent := 0
var failed := false

func _ready() -> void:
	_band.fill_to = Vector2.DOWN
	_band.gradient = Gradient.new()
	_band.gradient.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	_band.gradient.colors = PackedColorArray([Color("06060e00"), Color("06060ed8"), Color("06060efa")])

func set_destination(mid: String) -> void:
	_art = MAP_ART.get(mid, DEFAULT_ART)
	var maps: Dictionary = StaticGameData.table("res://assets/map_data.json").get("maps", {})
	var region: Dictionary = maps.get(mid, StaticGameData.table("res://assets/%s_region.json" % mid))
	destination = "勇者大陆" if mid == "lorencia" else str(region.get("name", mid)).strip_edges()
	if destination.is_empty():
		destination = "奇迹大陆"
	queue_redraw()

func set_progress(value: int) -> void:
	if percent != value:
		percent = value
		queue_redraw()

func _draw() -> void:
	var c := Vector2(roundf(size.x * 0.5), size.y - 182)
	var frame := Rect2(Vector2.ZERO, size).grow(-24)
	draw_rect(Rect2(Vector2.ZERO, size), Color("09090e"))
	var source := _art.get_size()
	var crop := size / maxf(size.x / source.x, size.y / source.y)
	draw_texture_rect_region(_art, Rect2(Vector2.ZERO, size), Rect2((source - crop) * 0.5, crop))
	draw_texture_rect(_band, Rect2(0, size.y - 340, size.x, 340), false)
	draw_rect(frame, Color("594327"), false)
	MuTheme.draw_gold_corners(self, frame, 20)
	var width := minf(620, size.x - 100)
	var left := c.x - width * 0.5
	var half_title := MuTheme.title_font().get_string_size(destination, HORIZONTAL_ALIGNMENT_LEFT, -1, 52).x * 0.5
	if half_title + 32 < width * 0.5:
		for side in [-1, 1]:
			draw_line(c + Vector2(side * (half_title + 24), -22), c + Vector2(side * width * 0.5, -22), BRONZE)
	var body := MuTheme.body_font()
	draw_string(MuTheme.title_font(), Vector2(left, c.y - 3), destination, HORIZONTAL_ALIGNMENT_CENTER, width, 52, MuTheme.GOLD_HI)
	var status := Vector2(left, c.y + 52)
	draw_string(body, status, "资源加载失败，请重试" if failed else "正在进入地图", HORIZONTAL_ALIGNMENT_LEFT, width, 22, MuTheme.TEXT_MAIN)
	if not failed:
		draw_string(body, status, "%d%%" % percent, HORIZONTAL_ALIGNMENT_RIGHT, width, 28, MuTheme.TEXT_GOLD)
	var track := Rect2(status + Vector2(0, 18), Vector2(width, 16))
	draw_rect(track, Color("241b11"))
	draw_rect(track, BRONZE, false)
	var fill := track.grow(-3)
	fill.size.x *= percent / 100.0
	draw_rect(fill, MuTheme.GOLD_DIM)
	fill.size.y = 3
	draw_rect(fill, MuTheme.GOLD_HI)
	draw_string(body, Vector2(left, c.y + 130), "提示  ·  在背包中点击装备可查看属性", HORIZONTAL_ALIGNMENT_CENTER, width, 24, MuTheme.TEXT_SUB)
