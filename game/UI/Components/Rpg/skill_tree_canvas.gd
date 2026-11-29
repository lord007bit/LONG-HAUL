class_name SkillTreeCanvas
extends Control
## Pannable / zoomable skill tree. Data:
##   {nodes: [{id, name_key, max_rank, pos: Vector2, state, rank}], links: [{from, to}]}
## Forwards allocate_requested from nodes; links light up when the parent is owned.

signal allocate_requested(node_id: StringName)

const ZOOM_MIN: float = 0.5
const ZOOM_MAX: float = 2.0

const SCENE: String = "res://UI/Components/Rpg/skill_tree_canvas.tscn"

@export var layer: Control
var zoom: float = 1.0
var nodes: Dictionary = {}   # id -> SkillNode
var links: Array[SkillLink] = []
var _link_pairs: Array[Array] = []
var _dragging: bool = false


## Scene: skill_tree_canvas.tscn. Nodes and links are runtime content.
static func create() -> SkillTreeCanvas:
	return Kit.instantiate(SCENE) as SkillTreeCanvas


func set_tree(data: Dictionary) -> void:
	for c: Node in layer.get_children():
		layer.remove_child(c)
		c.queue_free()
	nodes.clear()
	links.clear()
	_link_pairs.clear()
	for nd: Dictionary in data.get("nodes", []):
		var n: SkillNode = SkillNode.create(nd["id"], nd["name_key"], int(nd.get("max_rank", 1)))
		n.position = nd.get("pos", Vector2.ZERO)
		n.set_state(nd.get("state", SkillNode.State.LOCKED), int(nd.get("rank", 0)))
		n.allocate_requested.connect(func(id: StringName) -> void: allocate_requested.emit(id))
		nodes[nd["id"]] = n
	for ld: Dictionary in data.get("links", []):
		var a: SkillNode = nodes.get(ld["from"])
		var b: SkillNode = nodes.get(ld["to"])
		if a == null or b == null:
			push_warning("SkillTreeCanvas: link to unknown node")
			continue
		var l: SkillLink = SkillLink.create(a.position + a.custom_minimum_size * Vector2(1.0, 0.5), b.position + b.custom_minimum_size * Vector2(0.0, 0.5))
		layer.add_child(l)
		links.append(l)
		_link_pairs.append([ld["from"], ld["to"]])
	for n: SkillNode in nodes.values():
		layer.add_child(n)
	refresh_links()


func set_node_state(id: StringName, state: SkillNode.State, rank: int = -1) -> void:
	var n: SkillNode = nodes.get(id)
	if n != null:
		n.set_state(state, rank)
		refresh_links()


func refresh_links() -> void:
	for i: int in links.size():
		var parent: SkillNode = nodes[_link_pairs[i][0]]
		links[i].set_active(parent.state == SkillNode.State.OWNED or parent.state == SkillNode.State.MAXED)


func set_zoom(z: float, pivot: Vector2 = Vector2.ZERO) -> void:
	var nz: float = clampf(z, ZOOM_MIN, ZOOM_MAX)
	var local_before: Vector2 = (pivot - layer.position) / zoom
	zoom = nz
	layer.scale = Vector2(zoom, zoom)
	layer.position = pivot - local_before * zoom


func pan(delta: Vector2) -> void:
	layer.position += delta


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			set_zoom(zoom * 1.1, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			set_zoom(zoom / 1.1, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			accept_event()
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm != null and _dragging:
		pan(mm.relative)
		accept_event()
