extends Node

signal scores_changed(data: Dictionary)

const SAVE_PATH := "user://scores.cfg"
const SECTION_SCORES := "scores"
const KEY_RECENT := "recent_10"
const KEY_TOP := "top_3"
const MAX_RECENT := 10
const MAX_TOP := 3

var recent_scores: Array[int] = []
var top_scores: Array[int] = []

func _ready() -> void:
	load_scores()

func save_game_score(final_score: int) -> Dictionary:
	var clean_score := maxi(final_score, 0)

	recent_scores.push_front(clean_score)
	if recent_scores.size() > MAX_RECENT:
		recent_scores.resize(MAX_RECENT)

	top_scores.append(clean_score)
	top_scores.sort()
	top_scores.reverse()
	if top_scores.size() > MAX_TOP:
		top_scores.resize(MAX_TOP)

	_write_to_disk()
	var data := get_scores_dict()
	scores_changed.emit(data)
	return data

func load_scores() -> Dictionary:
	recent_scores.clear()
	top_scores.clear()

	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	if err == OK:
		var raw_recent: Variant = cfg.get_value(SECTION_SCORES, KEY_RECENT, [])
		if raw_recent is Array:
			for item in raw_recent:
				if recent_scores.size() >= MAX_RECENT:
					break
				recent_scores.append(maxi(int(item), 0))

		var raw_top: Variant = cfg.get_value(SECTION_SCORES, KEY_TOP, [])
		if raw_top is Array:
			for item in raw_top:
				top_scores.append(maxi(int(item), 0))

	top_scores.sort()
	top_scores.reverse()
	if top_scores.size() > MAX_TOP:
		top_scores.resize(MAX_TOP)

	return get_scores_dict()

func reset_scores() -> Dictionary:
	recent_scores.clear()
	top_scores.clear()
	_write_to_disk()
	var data := get_scores_dict()
	scores_changed.emit(data)
	return data

func get_scores_dict() -> Dictionary:
	return {
		"recent_scores": recent_scores.duplicate(),
		"top_scores": top_scores.duplicate()
	}

func _write_to_disk() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION_SCORES, KEY_RECENT, recent_scores)
	cfg.set_value(SECTION_SCORES, KEY_TOP, top_scores)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("ScoreSave: failed to save '%s' (error %d)" % [SAVE_PATH, err])
