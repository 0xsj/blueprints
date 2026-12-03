extends TestCase


func test_each_measure_gets_its_least_middle_average_and_most() -> void:
	var rows := BalanceStats.summarise([{"score": 10}, {"score": 40}, {"score": 20}, {"score": 30}])
	check_eq(rows.size(), 1)
	var row := rows[0]
	check_eq([row["name"], row["runs"]], ["score", 4])
	check_near(row["least"], 10.0, 1e-6)
	check_near(row["median"], 25.0, 1e-6, "between the middle two of an even number")
	check_near(row["mean"], 25.0, 1e-6)
	check_near(row["most"], 40.0, 1e-6)
	var odd := BalanceStats.summarise([{"n": 9}, {"n": 1}, {"n": 2}])[0]
	check_near(odd["median"], 2.0, 1e-6, "the middle one of an odd number")


func test_true_and_false_become_how_often() -> void:
	var rows := BalanceStats.summarise(
		[{"won": true}, {"won": false}, {"won": true}, {"won": true}]
	)
	check_near(rows[0]["share"], 0.75, 1e-6)
	check(not rows[0].has("mean"))
	var mixed := BalanceStats.summarise([{"x": true}, {"x": 3}])[0]
	check(mixed.has("mean"), "a measure that is ever a number is treated as one")


func test_measures_keep_their_order_and_gaps_are_allowed() -> void:
	var rows := BalanceStats.summarise(
		[{"score": 5, "won": true}, {"score": 7}, {"time": 1.5, "note": "x"}, "nonsense", {}]
	)
	var names: Array = rows.map(func(row: Dictionary) -> String: return row["name"])
	check_eq(names, ["score", "won", "time"], "text is left out")
	check_eq([rows[0]["runs"], rows[1]["runs"], rows[2]["runs"]], [2, 1, 1])
	check(BalanceStats.summarise([]).is_empty())
	check(BalanceStats.summarise([{"bad": NAN, "worse": INF}]).is_empty())


func test_the_table_reads_as_markdown() -> void:
	var rows := BalanceStats.summarise([{"score": 10, "won": true}, {"score": 15, "won": false}])
	var text := BalanceStats.table("Island", rows)
	check(text.begins_with("## Island\n"))
	check(text.contains("| score | 2 | 10 | 12.5 | 12.5 | 15 |"), text)
	check(text.contains("| won | 2 | | 50% of runs | | |"), text)
