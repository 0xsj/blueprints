extends TestCase

# A rate of 16 gives a 0.0625 s tick, which binary floats represent exactly.
const RATE := 16
const TICK := 0.0625


func test_whole_tick_steps_once() -> void:
	var clock := SimClock.new(RATE)
	check_eq(clock.advance(TICK), 1)
	check_eq(clock.tick, 1)
	check_near(clock.interpolation(), 0.0)


func test_partial_ticks_accumulate() -> void:
	var clock := SimClock.new(RATE)
	check_eq(clock.advance(TICK / 2.0), 0)
	check_near(clock.interpolation(), 0.5)
	check_eq(clock.advance(TICK / 2.0), 1)
	check_eq(clock.tick, 1)


func test_invalid_elapsed_does_nothing() -> void:
	var clock := SimClock.new(RATE)
	check_eq(clock.advance(0.0), 0)
	check_eq(clock.advance(-1.0), 0)
	check_eq(clock.advance(NAN), 0)
	check_eq(clock.advance(INF), 0)
	check_eq(clock.tick, 0)
	check_near(clock.interpolation(), 0.0)


func test_paused_does_nothing() -> void:
	var clock := SimClock.new(RATE)
	clock.paused = true
	check_eq(clock.advance(TICK), 0)
	clock.paused = false
	check_eq(clock.advance(TICK), 1)


func test_long_frames_are_capped() -> void:
	var clock := SimClock.new(RATE)
	# 5 s is admitted as 0.1 s: one tick and 0.0375 s left over.
	check_eq(clock.advance(5.0), 1)
	check_near(clock.interpolation(), 0.6, 1e-6)


func test_speed_multiplies_ticks() -> void:
	var clock := SimClock.new(RATE)
	clock.speed = 2.0
	check_eq(clock.advance(TICK), 2)
	clock.speed = 0.0
	check_eq(clock.advance(TICK), 0)


func test_speed_is_admitted() -> void:
	var clock := SimClock.new(RATE)
	clock.speed = 100.0
	check_near(clock.speed, SimClock.MAX_SPEED)
	clock.speed = -2.0
	check_near(clock.speed, 0.0)
	clock.speed = NAN
	check_near(clock.speed, 1.0)


func test_step_limit_drops_excess() -> void:
	var clock := SimClock.new(RATE, 1)
	clock.speed = 8.0
	# Eight ticks are owed; one runs and the other seven are dropped.
	check_eq(clock.advance(TICK), 1)
	check_near(clock.interpolation(), 0.0)
	check_eq(clock.advance(TICK / 8.0), 1)
	check_eq(clock.tick, 2)


func test_reset_baseline_forgets_partial_tick() -> void:
	var clock := SimClock.new(RATE)
	clock.advance(TICK / 2.0)
	clock.reset_baseline()
	check_eq(clock.advance(TICK / 2.0), 0)


func test_invalid_configuration_uses_defaults() -> void:
	check_eq(SimClock.new(0).tick_rate, SimClock.DEFAULT_TICK_RATE)
	check_eq(SimClock.new(100000).tick_rate, SimClock.DEFAULT_TICK_RATE)
	var clock := SimClock.new(RATE, 0)
	clock.speed = 8.0
	check_eq(clock.advance(TICK), 1)
