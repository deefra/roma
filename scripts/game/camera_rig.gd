class_name CameraRig
extends RefCounted
## The camera: zoom in and out, never further out than where the map fills
## the window. Part of main.gd.

var main: Main


func _init(game: Main) -> void:
	main = game


## Zooms the camera in (+1) or out (-1) by one step (settings.json, zoom).
func zoom_by(steps: int) -> void:
	set_zoom(main.camera.zoom.x * pow(float(Content.settings["zoom"]["step"]), steps))


## Sets the camera zoom (2 = normal, higher = closer), never further out
## than where the map fills the window, so nothing outside it shows.
func set_zoom(z: float) -> void:
	var view := main.get_viewport().get_visible_rect().size
	var furthest := maxf(view.x / main.city_map.world_size.x, view.y / main.city_map.world_size.y)
	z = clampf(z, furthest, float(Content.settings["zoom"]["closest"]))
	main.camera.zoom = Vector2(z, z)
