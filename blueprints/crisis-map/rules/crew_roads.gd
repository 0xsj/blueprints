class_name CrewRoads
extends RefCounted
## The crews that are on the road in a dispatch season: on their way to a
## fire, or on their way back to the station. A crew on the road fights
## nothing and cannot be sent anywhere. The contract is
## contracts/behavior/crisis-map.md.

const MAX_TICKS := 2000

## Each trip is { "to": region or HexMap.NONE for the station, "from": the
## region left when returning (else HexMap.NONE), "left": ticks to go,
## "total": ticks the whole trip takes }.
var _trips: Array[Dictionary] = []


## Puts a crew on the road to a region, to arrive after [param ticks].
func send(region: int, ticks: int) -> void:
	_add(region, HexMap.NONE, ticks)


## Puts a crew on the road home from a region.
func send_home(from_region: int, ticks: int) -> void:
	_add(HexMap.NONE, from_region, ticks)


## Moves every crew on by one tick. Returns the regions crews have reached,
## one entry for each crew; crews that reached the station are free again.
func advance() -> PackedInt32Array:
	var arrived := PackedInt32Array()
	var still: Array[Dictionary] = []
	for trip in _trips:
		trip["left"] -= 1
		if trip["left"] > 0:
			still.append(trip)
		elif trip["to"] != HexMap.NONE:
			arrived.append(trip["to"])
	_trips = still
	return arrived


## How many crews are on the road, either way.
func away() -> int:
	return _trips.size()


## How many crews are on their way to a region.
func coming_to(region: int) -> int:
	var count := 0
	for trip in _trips:
		if trip["to"] == region:
			count += 1
	return count


## The ticks until the first crew on its way to a region gets there, or 0
## when none is coming.
func next_arrival(region: int) -> int:
	var soonest := 0
	for trip in _trips:
		if trip["to"] == region and (soonest == 0 or trip["left"] < soonest):
			soonest = trip["left"]
	return soonest


## A copy of every trip, for whoever draws them.
func trips() -> Array[Dictionary]:
	var copies: Array[Dictionary] = []
	for trip in _trips:
		copies.append(trip.duplicate())
	return copies


func to_array() -> Array:
	var saved := []
	for trip in _trips:
		saved.append([trip["to"], trip["from"], trip["left"], trip["total"]])
	return saved


## Takes trips back from [method to_array] output. False, with nothing
## taken, when any entry is not a trip between regions the map has.
func restore(saved: Array, region_count: int) -> bool:
	var read: Array[Dictionary] = []
	for entry: Variant in saved:
		if not (entry is Array and entry.size() == 4):
			return false
		for value: Variant in entry:
			if not (
				(value is int or value is float) and is_finite(value) and value == floorf(value)
			):
				return false
		var to := int(entry[0])
		var from := int(entry[1])
		var left := int(entry[2])
		var total := int(entry[3])
		var places_fit := (
			to >= HexMap.NONE
			and to < region_count
			and from >= HexMap.NONE
			and from < region_count
			and (to == HexMap.NONE) != (from == HexMap.NONE)
		)
		if not places_fit or left < 1 or left > total or total > MAX_TICKS:
			return false
		read.append({"to": to, "from": from, "left": left, "total": total})
	_trips = read
	return true


func _add(to: int, from: int, ticks: int) -> void:
	var whole := clampi(ticks, 1, MAX_TICKS)
	_trips.append({"to": to, "from": from, "left": whole, "total": whole})
