class_name ReleasesTab
extends CompanyOsTab
## Release calendar of the industry, and the state of The Pixel Awards.


func build(column: BoxContainer) -> void:
	var operations: CompanyOperations = _get_operations()
	_build_awards(column, operations.awards)
	column.add_child(UiFactory.label("Announced Launches", UiFactory.HEADING))
	_add_hint(column, "Launching in the same month as a rival in your market costs attention.")
	for entry: Dictionary in GameState.rivals.upcoming_launches:
		_add_entry(column, entry, "Expected month %d, %d" % [int(entry["month"]), int(entry["year"])])
	if GameState.rivals.upcoming_launches.is_empty():
		_add_hint(column, "Suspiciously quiet.")
	column.add_child(UiFactory.label("Recently Released", UiFactory.HEADING))
	var released: Array[Dictionary] = GameState.rivals.launched_rival_products
	for index: int in range(released.size() - 1, maxi(released.size() - 9, -1), -1):
		_add_entry(column, released[index], "Critics %d" % roundi(released[index]["score"]))


func _build_awards(column: BoxContainer, awards: AwardsEngine) -> void:
	column.add_child(UiFactory.label(awards.get_display_name(), UiFactory.HEADING))
	if awards.nominations.is_empty():
		_add_hint(column, "Ceremony on day %d of month %d at Pixel Hall. Nominees are announced shortly before." % [awards.get_day(), awards.get_month()])
		return
	for category: Dictionary in awards.get_categories():
		var names: PackedStringArray = []
		if awards.winners.has(category["category_id"]):
			var winner: Dictionary = awards.winners[category["category_id"]]
			names.append("Winner %d: %s by %s" % [awards.year, winner["name"], winner["studio"]])
		else:
			for nominee: Dictionary in awards.nominations[category["category_id"]]:
				names.append(str(nominee["name"]))
			names.sort()
			if names.is_empty():
				names.append("Nobody qualified this year.")
		var row: BoxContainer = _add_row_card(column, str(category["label"]), ", ".join(names))
		GameArt.lead(row, GameArt.TROPHIES, str(category["winner_rewards"]["trophy_item_id"]))


func _add_entry(column: BoxContainer, entry: Dictionary, status: String) -> void:
	var vertical: Dictionary = DataLoader.find_entry("verticals", "verticals", "vertical_id", str(entry["vertical"]))
	var row: BoxContainer = _add_row_card(column, str(entry["name"]), "%s, %s" % [entry["studio"], vertical["display_name"]])
	GameArt.lead(row, GameArt.VERTICALS, str(entry["vertical"]))
	row.add_child(UiFactory.label(status))
