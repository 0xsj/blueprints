extends RefCounted
## How an automatic run of this project is played, for `make balance`: the
## pilot plays until it is overrun or the time is out. See
## addons/testing/run_balance.gd.

const TITLE := "Arena survivor, played by the pilot"
const NOTES := (
	"Played by the pilot, which backs away from whatever is near, drifts to gems when "
	+ "nothing is, and takes weapons before anything else. A person sees the whole screen "
	+ "and plans a way through; the pilot only reacts. How often it lasts the time out says "
	+ "how much a run has to spare for someone who merely keeps moving."
)
const DATA_PATH := "res://data/survivor.json"


static func play(seed_value: int) -> Dictionary:
	var loaded := SurvivorDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var content: SurvivorDefinitions = loaded.value()
	var run := SurvivorRun.create(content, seed_value)
	SurvivorPilot.new().play(run, SurvivorRun.TICKS_PER_SECOND * 1200)
	var held := 0
	for id in content.weapon_ids:
		held += 1 if run.weapon_level(id) > 0 else 0
	return {
		"lasted the time out": run.is_won,
		"seconds": int(run.seconds()),
		"level": run.level,
		"stopped": run.kills,
		"health left": int(run.health),
		"weapons held": held,
	}
