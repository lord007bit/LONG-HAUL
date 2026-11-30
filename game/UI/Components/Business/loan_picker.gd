class_name LoanPicker
extends PanelContainer
## Bank loan picker (Stage 6): amount on a slider with step buttons, snapped
## to the loan's clean step between the minimum and the bank's current limit,
## presets (25 % / 50 % / Max), a term from the offered list, and a live quote
## (principal, APR, EMI, total interest, total repayment) before confirming.
## Quotes come from the pure BusinessLoans rules, so what is shown is exactly
## what TakeLoan books. The picker never edits Sim state: it emits
## `confirmed` and the screen sends the command through SimHost.
## Scene: loan_picker.tscn (layout, captions); term buttons are runtime content.

signal confirmed(kind: StringName, amount: int, tenure: int, depot_id: StringName)
signal cancelled

const SCENE: String = "res://UI/Components/Business/loan_picker.tscn"

@export var title_label: LocLabel
@export var limit_label: LocLabel
@export var minus_button: LocButton
@export var slider: HSlider
@export var plus_button: LocButton
@export var amount_label: LocLabel
@export var p25_button: LocButton
@export var p50_button: LocButton
@export var max_button: LocButton
@export var terms_box: HFlowContainer
@export var principal_value: LocLabel
@export var apr_value: LocLabel
@export var emi_value: LocLabel
@export var interest_value: LocLabel
@export var total_value: LocLabel
@export var error_label: LocLabel
@export var confirm_button: LocButton
@export var cancel_button: LocButton

var kind: StringName = &"working_capital"
var depot_id: StringName = &""
var amount: int = 0
var tenure: int = 0
var quote: Dictionary = {}
var _world: SimWorld = null
var _limit: int = 0
var _step: int = 1
var _min: int = 0
var _term_buttons: Dictionary = {}   # int months -> LocButton
var _group: ButtonGroup = ButtonGroup.new()
var _syncing: bool = false


static func create() -> LoanPicker:
	return Kit.instantiate(SCENE) as LoanPicker


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		slider.value_changed.connect(_on_slider_changed)


## Opens the picker for `p_kind` against `world`'s current limit. Starts at
## half the limit (snapped) over the middle term.
func open(world: SimWorld, p_kind: StringName, p_depot: StringName = &"") -> void:
	_world = world
	kind = p_kind
	depot_id = p_depot
	_step = BusinessLoans.step_paise(kind)
	_min = BusinessLoans.min_paise(kind)
	_limit = BusinessLoans.limit(world, kind, depot_id)
	var name_key: StringName = StringName(BusinessLoans.spec(kind).get("name_key", ""))
	title_label.set_key(&"BIZ_LOAN_PICKER_TITLE", {"kind": {"key": String(name_key)}})
	_build_terms()
	var terms: Array[int] = BusinessLoans.tenures(kind)
	tenure = terms[terms.size() / 2] if not terms.is_empty() else 0
	if _term_buttons.has(tenure):
		(_term_buttons[tenure] as LocButton).button_pressed = true
	_syncing = true
	slider.min_value = float(_min / _step)
	slider.max_value = float(maxi(_limit, _min) / _step)
	_syncing = false
	var has_offer: bool = _limit > 0
	for c: Control in [slider, minus_button, plus_button, p25_button, p50_button, max_button, confirm_button]:
		if c is BaseButton:
			(c as BaseButton).disabled = not has_offer
	slider.editable = has_offer
	set_amount(BusinessLoans.snap(world, kind, _limit / 2, depot_id) if has_offer else 0)
	visible = true


func _build_terms() -> void:
	for b: Variant in _term_buttons.values():
		(b as LocButton).queue_free()
		terms_box.remove_child(b as LocButton)
	_term_buttons.clear()
	for m: int in BusinessLoans.tenures(kind):
		var b: LocButton = LocButton.create_toggle(&"BIZ_LOAN_TERM_MONTHS", &"ButtonGhost",
			{"months": {"int": m}, "apr": {"decimal": _apr_pct(m), "places": 2}})
		b.button_group = _group
		b.pressed.connect(set_tenure.bind(m))
		terms_box.add_child(b)
		_term_buttons[m] = b


func _apr_pct(m: int) -> float:
	return float(BusinessLoans.apr_bp(_world, kind, m)) / 100.0


## Sets the amount (paise), snapped to the step inside [min, limit].
func set_amount(paise: int) -> void:
	amount = BusinessLoans.snap(_world, kind, paise, depot_id) if _limit > 0 else 0
	_syncing = true
	slider.value = float(amount / _step) if amount > 0 else slider.min_value
	_syncing = false
	_requote()


func set_tenure(months: int) -> void:
	tenure = months
	_requote()


## Preset share of the limit (0.25, 0.5, 1.0).
func preset(frac: float) -> void:
	set_amount(int(float(_limit) * frac))


func _requote() -> void:
	if _world == null:
		return
	quote = BusinessLoans.quote(_world, kind, amount, tenure, depot_id)
	amount_label.set_key(&"FMT_MONEY_VALUE", {"amount": {"money": amount}})
	if _limit > 0:
		limit_label.set_key(&"BIZ_LOAN_LIMIT_DEBT_CAP" if BusinessLoans.capped_by_debt(_world, kind, depot_id) else &"BIZ_LOAN_LIMIT_LINE",
			{"limit": {"money": _limit}, "min": {"money": _min}, "step": {"money": _step}})
	else:
		limit_label.set_key(&"BIZ_LOAN_NO_OFFER")
	principal_value.set_key(&"FMT_MONEY_VALUE", {"amount": {"money": int(quote["principal"])}})
	apr_value.set_key(&"UI_COMMON_PERCENT_VALUE", {"value": {"decimal": float(quote["apr_bp"]) / 100.0, "places": 2}})
	emi_value.set_key(&"BIZ_LOAN_EMI_VALUE", {"amount": {"money": int(quote["emi"])}, "months": {"int": tenure}})
	interest_value.set_key(&"FMT_MONEY_VALUE", {"amount": {"money": int(quote["total_interest"])}})
	total_value.set_key(&"FMT_MONEY_VALUE", {"amount": {"money": int(quote["total_repayment"])}})
	var ok: bool = bool(quote["ok"])
	error_label.visible = not ok and _limit > 0
	if error_label.visible:
		error_label.set_key(StringName(quote["error_key"]), quote["error_args"])
	confirm_button.disabled = not ok
	minus_button.disabled = _limit <= 0 or amount <= _min
	plus_button.disabled = _limit <= 0 or amount >= _limit


func _on_slider_changed(v: float) -> void:
	if _syncing:
		return
	set_amount(int(v) * _step)


func _on_minus_pressed() -> void:
	set_amount(amount - _step)


func _on_plus_pressed() -> void:
	set_amount(amount + _step)


func _on_p25_pressed() -> void:
	preset(0.25)


func _on_p50_pressed() -> void:
	preset(0.5)


func _on_max_pressed() -> void:
	preset(1.0)


func _on_confirm_pressed() -> void:
	if bool(quote.get("ok", false)):
		confirmed.emit(kind, amount, tenure, depot_id)
		visible = false


func _on_cancel_pressed() -> void:
	visible = false
	cancelled.emit()
