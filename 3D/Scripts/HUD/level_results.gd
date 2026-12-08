extends Control
const Motion = preload("res://3D/Scripts/UI/popup_motion.gd")

@export_file("*.tscn") var main_menu_scene := "res://3D/Scenes/Menu/main_menu.tscn"
@onready var stats: GridContainer = $Center/Panel/Margin/Column/Stats
@onready var penalty: Label = $Center/Panel/Margin/Column/Penalty
@onready var next_button: Button = $Center/Panel/Margin/Column/Actions/Next
@onready var menu_button: Button = $Center/Panel/Margin/Column/Actions/Menu
var _next_level: String
var _campaign_final := false

func _ready() -> void:
	hide()

func show_results(results: Dictionary, next_level: String) -> void:
	_next_level = next_level
	_campaign_final = results.get("chapter_number", 0) == 5
	if _campaign_final: results = GameSession.campaign_summary()
	get_node("Center/Panel/Margin/Column/Title").text = "CAMPAIGN COMPLETE" if _campaign_final else "ROUTE COMPLETE"
	get_node("Center/Panel/Margin/Column/Subtitle").text = ("%d chapters | %d passengers delivered" % [results.chapters, results.delivered]) if _campaign_final else ("Chapter %d - %s" % [results.get("chapter_number", 0), results.get("chapter_title", "Map test")])
	stats.get_node("StartingValue").text = GameSession.money(results.starting_cash)
	stats.get_node("EarningsValue").text = GameSession.money(results.earnings)
	stats.get_node("FuelValue").text = GameSession.money(results.fuel_spending)
	stats.get_node("FinesValue").text = GameSession.money(results.fines)
	stats.get_node("NetValue").text = GameSession.money(results.net_income)
	stats.get_node("CashValue").text = GameSession.money(results.cash)
	stats.get_node("PointsValue").text = "%d  (+%d this level)" % [results.violation_points, results.level_points]
	stats.get_node("StopsValue").text = "%d tickets  /  %d evasions" % [results.tickets, results.evasions]
	if results.fuel_penalty:
		penalty.text = "%s in unpaid fines. Next level starts with 75%% fuel.\nThe shortfall is cleared by this fuel penalty." % GameSession.money(results.unpaid_fines)
	else:
		penalty.text = "All fines settled. Violation points carry into the next level."
	next_button.text = "Next level" if not _next_level.is_empty() else "Drive again"
	menu_button.visible = not _campaign_final
	next_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if _campaign_final else Control.SIZE_EXPAND_FILL
	if _campaign_final:
		next_button.text = "Main menu"
		penalty.text = "Fines paid: %s | Fuel-penalty shortfalls: %s\nRemaining cash: %s. Thank you for driving." % [GameSession.money(results.paid_fines), GameSession.money(results.unpaid_fines), GameSession.money(results.cash)]
	show()
	Motion.reveal($Center/Panel)
	Motion.reveal($Backdrop)
	next_button.grab_focus()

func _on_next_pressed() -> void:
	if _campaign_final:
		_on_menu_pressed()
		return
	DialogueManager.cancel_dialogue()
	if SceneTransitions.busy: return
	if _next_level.is_empty():
		GameSession.reset_campaign()
		SceneTransitions.reload_scene()
	else:
		SceneTransitions.change_scene(_next_level)

func _on_menu_pressed() -> void:
	DialogueManager.cancel_dialogue()
	SceneTransitions.change_scene(main_menu_scene, false)
