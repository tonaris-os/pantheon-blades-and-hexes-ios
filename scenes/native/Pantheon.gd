extends Node

const LOBBY := preload("res://scenes/Lobby/CharacterLobby.tscn")
const WORLD := preload("res://scenes/native/NativeWorld.tscn")
const HUD := preload("res://scenes/UI/MobileHUD.tscn")

var current_world: PantheonWorld
var overlay: CanvasLayer
var lobby: Control
var _desktop_size: Vector2i

func _ready() -> void:
	_desktop_size=get_window().content_scale_size
	get_window().size_changed.connect(_fit_world.call_deferred)
	var font_path := "res://assets/pantheon-native/NotoSansTC-VF.ttf"
	if ResourceLoader.exists(font_path):
		var ui_font := FontVariation.new()
		ui_font.base_font=load(font_path)
		ui_font.variation_opentype={"wght":460}
		ui_font.variation_embolden=0.21
		ThemeDB.fallback_font=ui_font
	show_lobby()

func show_lobby() -> void:
	if is_instance_valid(current_world):
		if is_instance_valid(current_world.player):
			var position := current_world.stored_location()
			SaveManager.set_location(str(position.map),position.tile)
		SaveManager.flush()
		current_world.queue_free()
	if is_instance_valid(overlay):
		overlay.queue_free()
	overlay=null
	current_world=null
	get_window().content_scale_size=_desktop_size
	if OS.has_feature("web"):
		var display:=JavaScriptBridge.get_interface("pantheonDisplay")
		if display!=null:
			display.useGameTouch(false)
	lobby=LOBBY.instantiate()
	lobby.character_opened.connect(open_world)
	add_child(lobby)

func open_world() -> void:
	if GameDatabase.error_message!="" or SaveManager.current.is_empty():
		return
	if is_instance_valid(lobby):
		lobby.queue_free()
	current_world=WORLD.instantiate()
	add_child(current_world)
	overlay=HUD.instantiate()
	add_child(overlay)
	_fit_world()
	overlay.bind_world(current_world)
	overlay.lobby_requested.connect(show_lobby)

func _fit_world() -> void:
	if not is_instance_valid(current_world) or not is_instance_valid(overlay):
		return
	var pixels:=Vector2(get_window().size)/maxf(1.0,DisplayServer.screen_get_scale())
	var touch:=DisplayServer.is_touchscreen_available()
	var display: JavaScriptObject
	if OS.has_feature("web"):
		display=JavaScriptBridge.get_interface("pantheonDisplay")
		if display!=null:
			pixels=Vector2(float(display.width),float(display.height))
			touch=bool(display.touch)
	if pixels.x<1.0 or pixels.y<1.0:
		return
	var native_edition:=bool(ProjectSettings.get_setting("application/config/pantheon_mobile_preview",false))
	var mobile:=native_edition or touch or pixels.x<768.0 or pixels.y>pixels.x
	if OS.has_feature("web") and display!=null:
		display.useGameTouch(mobile)
	var scale_at:=maxf(480.0/pixels.x,(920.0 if native_edition else 840.0)/pixels.y)
	var logical:=Vector2i((pixels*scale_at).round()) if mobile else _desktop_size
	if get_window().content_scale_size!=logical:
		get_window().content_scale_size=logical
	current_world.set_mobile_view(mobile,logical.y,native_edition)
	overlay.set_mobile(mobile)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F11:
		if OS.has_feature("web"):
			var display := JavaScriptBridge.get_interface("pantheonDisplay")
			if display!=null:
				display.toggleFullscreen()
		else:
			var mode := DisplayServer.window_get_mode()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode==DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()

