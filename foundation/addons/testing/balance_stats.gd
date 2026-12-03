class_name BalanceStats
extends RefCounted
## Turns the results of many automatic games into a table: for each thing
## measured, the least, the middle, the average and the most, or for
## something that is true or false, how often it was true. The contract is
## contracts/behavior/testing.md.


## One row for each measure, in the order each first appears. Each sample is
## what one game gave: names to whole numbers, numbers or true and false.
## Anything else is left out. A row has name, runs, and either share (for
## true and false) or least, median, mean and most.
static func summarise(samples: Array) -> Array[Dictionary]:
	var order: Array[String] = []
	var values := {}
	var flags := {}
	for sample: Variant in samples:
		if not sample is Dictionary:
			continue
		for key: Variant in sample:
			var name := str(key)
			var value: Variant = sample[key]
			if not (value is bool or value is int or value is float):
				continue
			if value is float and (is_nan(value) or is_inf(value)):
				continue
			if not values.has(name):
				order.append(name)
				values[name] = []
				flags[name] = true
			if not value is bool:
				flags[name] = false
			(values[name] as Array).append(float(value))
	var rows: Array[Dictionary] = []
	for name in order:
		var held: Array = values[name]
		held.sort()
		var total := 0.0
		for value: float in held:
			total += value
		var row := {"name": name, "runs": held.size()}
		if flags[name]:
			row["share"] = total / held.size()
		else:
			row["least"] = held[0]
			row["median"] = _middle(held)
			row["mean"] = total / held.size()
			row["most"] = held[-1]
		rows.append(row)
	return rows


## The rows as a table in Markdown, under a heading.
static func table(title: String, rows: Array[Dictionary]) -> String:
	var lines := PackedStringArray(["## %s" % title, ""])
	lines.append("| Measure | Runs | Least | Middle | Average | Most |")
	lines.append("| --- | ---: | ---: | ---: | ---: | ---: |")
	for row in rows:
		if row.has("share"):
			var often := "%d%% of runs" % roundi(row["share"] * 100.0)
			lines.append("| %s | %d | | %s | | |" % [row["name"], row["runs"], often])
			continue
		lines.append(
			(
				"| %s | %d | %s | %s | %s | %s |"
				% [
					row["name"],
					row["runs"],
					_shown(row["least"]),
					_shown(row["median"]),
					_shown(row["mean"]),
					_shown(row["most"])
				]
			)
		)
	return "\n".join(lines) + "\n"


static func _middle(sorted: Array) -> float:
	var count := sorted.size()
	if count % 2 == 1:
		return sorted[count / 2]
	return (sorted[count / 2 - 1] + sorted[count / 2]) * 0.5


## A whole number as it is, anything else to one decimal place.
static func _shown(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.1f" % value
