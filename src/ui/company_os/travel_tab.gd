class_name TravelTab
extends CompanyOsTab
## Fast travel: every place the metro and the cabs go to from here.

const ICON_SIZE: float = 26.0

## Set by CompanyOs. Leaves with a mode id and a destination id.
var request_travel: Callable


func build(column: BoxContainer) -> void:
	var travel: TravelEngine = GameSession.current.travel
	var map: CityMapView = CityMapView.new()
	map.marker = travel.get_map_place()
	column.add_child(map)
	_add_hint(column, "You arrive at once, but the clock moves on and the fare is yours to pay.")
	for mode: Dictionary in travel.get_modes():
		var mode_id: String = mode["mode_id"]
		var heading: BoxContainer = UiFactory.box(false, 10)
		column.add_child(heading)
		heading.add_child(UiFactory.label(str(mode["label"]), UiFactory.HEADING))
		GameArt.lead(heading, GameArt.ICONS, mode_id, ICON_SIZE)
		_add_hint(column, str(mode["description"]))
		for destination: Dictionary in travel.get_destinations(mode_id):
			var blocker: String = travel.get_blocker(mode_id, destination)
			var details: String = "%d minutes, %s." % [
				travel.get_minutes(mode_id, destination), UiFactory.money(travel.get_cost(mode_id, destination))
			]
			var row: BoxContainer = _add_row_card(
				column, str(destination["label"]), details if blocker.is_empty() else blocker
			)
			var button: Button = UiFactory.button(
				"Go", request_travel.bind(mode_id, str(destination["destination_id"])), true
			)
			button.disabled = not blocker.is_empty()
			row.add_child(button)
