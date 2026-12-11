extends SceneTree
## 地图 3D 沙盘中景接管阈值校验：
## 远景世界纸图（zoom <= 3.20）保持纯 2D 羊皮纸地图；
## 中景洲际视角（3.20 起平滑淡入，5.60 完全呈现 3D 地形、山体起伏与国界光晕）。

const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")
const Map3DDiorama = preload("res://scripts/map/map_3d_diorama.gd")

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func _initialize() -> void:
	# 1) 阈值常量：中景洲际高度提前展示 3D 地形（3.20 / 5.60）
	check(MapPainter.DIORAMA_ZOOM_START >= 3.0 and MapPainter.DIORAMA_ZOOM_START <= 3.6, "Mid-zoom diorama start in [3.0, 3.6] (got %.2f)" % MapPainter.DIORAMA_ZOOM_START)
	check(MapPainter.DIORAMA_ZOOM_FULL >= 5.0 and MapPainter.DIORAMA_ZOOM_FULL <= 6.5, "Mid-zoom diorama full takeover in [5.0, 6.5] (got %.2f)" % MapPainter.DIORAMA_ZOOM_FULL)
	check(MapPainter.DIORAMA_ZOOM_FULL > MapPainter.DIORAMA_ZOOM_START, "Fade window stays ordered")

	# 2) 纯函数淡入曲线：世界总览保持纯 2D，中景进入 3D 地形
	check(MapPainter.diorama_fade_for_zoom(1.55) == 0.0, "World zoom 1.55 stays fully 2D paper map")
	check(MapPainter.diorama_fade_for_zoom(3.00) == 0.0, "Continental paper zoom 3.00 stays fully 2D")
	check(absf(MapPainter.diorama_fade_for_zoom((MapPainter.DIORAMA_ZOOM_START + MapPainter.DIORAMA_ZOOM_FULL) * 0.5) - 0.5) < 0.01, "Fade midpoint is 0.5 (smooth crossfade preserved)")
	check(MapPainter.diorama_fade_for_zoom(MapPainter.DIORAMA_ZOOM_FULL) == 1.0, "Full 3D terrain at mid-zoom full threshold")
	check(MapPainter.diorama_fade_for_zoom(60.0) == 1.0, "Deep zoom clamps to full 3D")

	# 3) 集成：真实 attach 的 painter，diorama 激活/淡入跟随中景阈值
	var sim = Simulation.new()
	sim.reset("USA")
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)
	var painter = MapPainter.new(host)
	painter.layer = "political"

	painter.zoom = 2.4
	painter.pan = Vector2.ZERO
	painter.sync_stage()
	check(not painter.is_diorama_active(), "Diorama dormant at world zoom 2.4")
	check(painter.diorama.fade_amount() == 0.0, "Diorama fade is 0 at zoom 2.4")

	painter.zoom = 3.2
	painter.sync_stage()
	check(not painter.is_diorama_active(), "Diorama remains dormant at exact 3.20 start threshold")
	check(painter.diorama.fade_amount() == 0.0, "Diorama fade is 0.0 at zoom 3.20")

	painter.zoom = 4.4
	painter.sync_stage()
	check(painter.is_diorama_active(), "Diorama activates past 3.20 start threshold")
	check(absf(painter.diorama.fade_amount() - MapPainter.diorama_fade_for_zoom(4.4)) < 0.001, "Diorama fade follows schedule at zoom 4.4 (got %.3f)" % painter.diorama.fade_amount())
	check(painter.diorama.fade_amount() > 0.35 and painter.diorama.fade_amount() < 0.65, "Crossfade smooth mid-transition at zoom 4.4 (got %.3f)" % painter.diorama.fade_amount())

	painter.zoom = 5.6
	painter.sync_stage()
	check(is_equal_approx(painter.diorama.fade_amount(), 1.0), "Full 3D terrain active at mid-zoom 5.6")

	painter.zoom = 1.6
	painter.sync_stage()
	check(not painter.is_diorama_active() and painter.diorama.fade_amount() == 0.0, "Zooming back out cleanly returns to 2D paper map")

	host.free()
	print("MAP 3D THRESHOLD TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
