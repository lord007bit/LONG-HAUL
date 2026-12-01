class_name WorldMapView
extends Control
## Pannable, zoomable road map drawn from the Sim road network (read-only):
## roads by class, the active route, MapPin children for cities and roadside
## POIs, and the player's LocationMarker. Emits `place_selected` when a city
## pin is pressed. No business logic: routing is done by the owner.

signal place_selected(place_id: StringName)

## Scene: world_map_view.tscn (draw-only root; pins are runtime content).
const SCENE: String = "res://UI/Components/Map/world_map_view.tscn"
const ZOOM_MIN: float = 0.008
const ZOOM_MAX: float = 0.25
## POI pins appear once zoomed in this far (pixels per game metre).
const POI_ZOOM: float = 0.03
const CLASS_WIDTH: Dictionary = {&"expressway": 3.0, &"nh6": 3.0, &"nh4": 2.5, &"nh2": 2.0, &"sh2": 1.5, &"urban4": 1.5, &"village": 1.0}
## Active-route dash length on screen (pixels): dash, gap.
const ROUTE_DASH: Vector2 = Vector2(10.0, 8.0)
const STORY_RING_GAPS: int = 8
const CLASS_COLOR: Dictionary = {&"expressway": &"accent", &"nh6": &"warn", &"nh4": &"warn", &"nh2": &"text", &"sh2": &"text_muted", &"urban4": &"text_muted", &"village": &"text_muted"}
const POI_PIN: Dictionary = {&"fuel": MapPin.PinType.FUEL, &"dhaba": MapPin.PinType.DHABA, &"toll": MapPin.PinType.TOLL,
	&"workshop": MapPin.PinType.WORKSHOP, &"depot": MapPin.PinType.DEPOT, &"vishram_ghar": MapPin.PinType.DHABA,
	&"dealership": MapPin.PinType.WORKSHOP, &"weighbridge": MapPin.PinType.TOLL, &"freight_site": MapPin.PinType.DEPOT,
	&"transport_nagar": MapPin.PinType.DEPOT, &"landmark": MapPin.PinType.DHABA}
## Tooltip line naming the POI kind where the pin glyph is shared.
const POI_KIND_KEY: Dictionary = {&"vishram_ghar": &"MAP_PIN_REST", &"dealership": &"MAP_PIN_DEALER",
	&"weighbridge": &"MAP_PIN_WEIGHBRIDGE", &"freight_site": &"MAP_PIN_FREIGHT", &"transport_nagar": &"MAP_PIN_TRANSPORT_NAGAR"}

var network: RoadNetwork
var world_data: WorldData
var center: Vector2 = Vector2.ZERO
var zoom: float = 0.03
var player_pos: Vector2 = Vector2.ZERO
var player_heading: float = 0.0
var route_segments: PackedInt32Array = []
var city_pins: Dictionary = {}  # place id -> MapPin
var poi_pins: Array[MapPin] = []
## Highlighted POI (e.g. the nearest workshop after a breakdown): drawn with a
## ring at every zoom level; -1 = none.
var highlight_poi_id: int = -1
var _highlight_pin: MapPin = null
var marker: LocationMarker
## Towns the story points to: place id -> true for a main quest (accent ring),
## false for side stories only (info ring). Set by set_story_targets.
var story_places: Dictionary = {}
var _dragging: bool = false
var _polylines: Array = []  # [PackedVector2Array game pts, class, seg id]


static func create() -> WorldMapView:
	return Kit.instantiate(SCENE) as WorldMapView


func setup(p_network: RoadNetwork, p_data: WorldData) -> void:
	network = p_network
	world_data = p_data
	clip_contents = true
	_polylines.clear()
	for s: RoadSegment in network.segments:
		var pts: PackedVector2Array = []
		var stride: int = maxi(1, s.points.size() / 24)
		for i: int in range(0, s.points.size(), stride):
			pts.append(s.points[i])
		pts.append(s.points[s.points.size() - 1])
		_polylines.append([pts, s.cls, s.id])
	for id: StringName in world_data.place_order:
		var place: Dictionary = world_data.places[id]
		var kind: String = String(place["kind"])
		if not (kind in ["metro", "city", "town", "port"]) or network.node(id) == null:
			continue
		var pin: MapPin = MapPin.create(id, MapPin.PinType.CITY, StringName(place["name_key"]))
		pin.pin_selected.connect(func(pid: StringName, _t: MapPin.PinType) -> void: place_selected.emit(pid))
		add_child(pin)
		city_pins[id] = pin
	for poi: RoadPoi in network.pois:
		if not POI_PIN.has(poi.kind):
			continue
		var p2: MapPin = MapPin.create(StringName("poi_%d" % poi.id), POI_PIN[poi.kind], poi.name_key if poi.name_key != &"" else MapPin.TYPE_KEY[POI_PIN[poi.kind]])
		if POI_KIND_KEY.has(poi.kind):
			var lines: Array[Dictionary] = [{"key": POI_KIND_KEY[poi.kind]}]
			p2.configure(p2.pin_id, p2.pin_type, p2.name_key, lines)
		p2.set_meta(&"game_pos", poi.pos)
		p2.set_meta(&"poi_id", poi.id)
		add_child(p2)
		poi_pins.append(p2)
	marker = LocationMarker.create(LocationMarker.Kind.PLAYER)
	add_child(marker)
	_layout()


func to_screen(game: Vector2) -> Vector2:
	return (game - center) * zoom + size * 0.5


func to_game(screen: Vector2) -> Vector2:
	return (screen - size * 0.5) / zoom + center


func focus_on(game: Vector2) -> void:
	center = game
	_layout()


func set_player(game: Vector2, heading_rad: float) -> void:
	player_pos = game
	player_heading = heading_rad
	_layout()


## Highlights one roadside POI (ring + always visible) or clears with -1.
func highlight_poi(poi_id: int) -> void:
	highlight_poi_id = poi_id
	_highlight_pin = null
	for p: MapPin in poi_pins:
		if int(p.get_meta(&"poi_id", -1)) == poi_id:
			_highlight_pin = p
	_layout()


## Story rings on city pins and a quest line per target in their tooltips.
## targets: StoryViews.map_targets rows {place, main, lines}.
func set_story_targets(targets: Array[Dictionary]) -> void:
	story_places.clear()
	for id: StringName in city_pins:
		var pin: MapPin = city_pins[id]
		pin.configure(pin.pin_id, pin.pin_type, pin.name_key, [])
	for tg: Dictionary in targets:
		var place: StringName = StringName(tg["place"])
		if not city_pins.has(place):
			continue
		story_places[place] = bool(tg["main"])
		var pin2: MapPin = city_pins[place]
		var lines: Array[Dictionary] = []
		lines.assign(tg["lines"])
		pin2.configure(pin2.pin_id, pin2.pin_type, pin2.name_key, lines)
	queue_redraw()


func set_route(segments: PackedInt32Array) -> void:
	route_segments = segments
	queue_redraw()


func _layout() -> void:
	for id: StringName in city_pins:
		var pin: MapPin = city_pins[id]
		pin.position = to_screen(world_data.places[id]["pos"]) - pin.size * 0.5
	var show_poi: bool = zoom >= POI_ZOOM
	for p: MapPin in poi_pins:
		p.visible = show_poi or p == _highlight_pin
		if p.visible:
			p.position = to_screen(p.get_meta(&"game_pos")) - p.size * 0.5
	if marker != null:
		marker.position = to_screen(player_pos) - marker.size * 0.5
		marker.set_heading(player_heading)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				var before: Vector2 = to_game(mb.position)
				zoom = clampf(zoom * (1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2), ZOOM_MIN, ZOOM_MAX)
				center += before - to_game(mb.position)
				_layout()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		center -= (event as InputEventMouseMotion).relative / zoom
		_layout()
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ThemeFactory.color(self, &"surface"))
	var vis: Rect2 = Rect2(to_game(Vector2.ZERO), size / zoom)
	var on_route: Dictionary = {}
	for sid: int in route_segments:
		on_route[sid] = true
	for e: Array in _polylines:
		var cls: StringName = e[1]
		if cls == &"village" and zoom < POI_ZOOM:
			continue
		var pts: PackedVector2Array = e[0]
		var bb: Rect2 = Rect2(pts[0], Vector2.ZERO)
		for q: Vector2 in pts:
			bb = bb.expand(q)
		if not vis.grow(200.0).intersects(bb):
			continue
		var scr: PackedVector2Array = []
		for q2: Vector2 in pts:
			scr.append(to_screen(q2))
		var col: Color = ThemeFactory.color(self, CLASS_COLOR.get(cls, &"text_muted"))
		var w: float = float(CLASS_WIDTH.get(cls, 1.0))
		var routed: bool = on_route.has(int(e[2]))
		if routed:
			draw_polyline(scr, ThemeFactory.color(self, &"info"), w + 4.0, true)
		draw_polyline(scr, col, w, true)
		# Patterns as well as colours (GDD §7, colour-blind safe): expressways
		# are a double line, the active route carries dashes.
		if cls == &"expressway":
			draw_polyline(scr, ThemeFactory.color(self, &"surface"), maxf(1.0, w - 2.0), true)
		if routed:
			_draw_dashes(scr, ThemeFactory.color(self, &"text"), 2.0, ROUTE_DASH)
	for place: StringName in story_places:
		var sc: Vector2 = to_screen(world_data.places[place]["pos"])
		var main: bool = bool(story_places[place])
		var col2: Color = ThemeFactory.color(self, &"accent" if main else &"info")
		if main:
			draw_arc(sc, 16.0, 0.0, TAU, 32, col2, 2.5, true)
		else:
			# Side stories: a broken ring, so main and side differ by shape too.
			for i: int in STORY_RING_GAPS:
				var a0: float = TAU * float(i) / float(STORY_RING_GAPS)
				draw_arc(sc, 16.0, a0, a0 + TAU / float(STORY_RING_GAPS) * 0.6, 6, col2, 2.5, true)
	if _highlight_pin != null:
		var c: Vector2 = to_screen(_highlight_pin.get_meta(&"game_pos"))
		draw_arc(c, 18.0, 0.0, TAU, 32, ThemeFactory.color(self, &"accent"), 3.0, true)
		draw_arc(c, 26.0, 0.0, TAU, 32, ThemeFactory.color(self, &"accent"), 1.5, true)


## Dashes along a screen-space polyline (the pattern continues across vertices).
func _draw_dashes(pts: PackedVector2Array, col: Color, width: float, dash: Vector2) -> void:
	var period: float = dash.x + dash.y
	var phase: float = 0.0
	for i: int in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var seg: float = a.distance_to(b)
		var t: float = 0.0
		while t < seg:
			var in_dash: bool = phase < dash.x
			var step: float = minf(seg - t, (dash.x - phase) if in_dash else (period - phase))
			if in_dash and step > 0.0:
				draw_line(a.lerp(b, t / seg), a.lerp(b, (t + step) / seg), col, width, true)
			t += step
			phase = fmod(phase + step, period)
