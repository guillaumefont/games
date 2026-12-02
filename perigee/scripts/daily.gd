class_name Daily
extends RefCounted
## Daily drift (plan, "Two modes": one seeded endless run per day, the same for everyone, one scored
## attempt plus practice). Guillaume picked "Voyage sectors + Drift + Daily" on 2026-11-16.
##
## - The day is the UTC date, so every player gets the same run at the same moment, wherever they are
##   (online daily boards can come later without changing it). A new daily starts at 00:00 UTC.
## - The seed and the recipe come only from the date (seed_of, recipe_of): a stable hash, not
##   String.hash(), so they never change with the Godot version or the platform.
## - Each day features one kind of moon (twin, retro or pulsar) mixed in with plain moons, and runs the
##   Drift lap clock (speed stars).
## - The first run of the day is the scored one. It counts as used the moment it starts, so quitting or
##   closing the app can't buy a second try. Every run after it, on the same layout, is practice: it never
##   changes the day's score and pays no sparks. Practice only comes after the scored run, so the score
##   is never about having learned the layout first.
## - Daily never touches Drift's best score, medals or boards. Nothing bought ever changes a daily score.
##
## Saved in save.data.daily: {"YYYY-MM-DD": entry}, the entry as Leaderboards.entry_of() plus
## "done" (false while the scored run is unfinished) and "practice" (best practice score that day).
## Only the last HISTORY_DAYS days are kept. save.data.daily_best_streak keeps the longest streak.

const HISTORY_DAYS := 60
const PLAY_SPARKS := 2 ## bonus sparks for finishing the day's scored run (a guess, like the other spark numbers)
const FEATURED: Array[String] = ["twin", "retro", "pulsar"]
const KIND_NAMES := {"twin": "Twin moons", "retro": "Retrograde moons", "pulsar": "Pulsars"}
const MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const WEEKDAYS: Array[String] = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
const DAY := 86400


## The UTC date of a Unix time, "YYYY-MM-DD".
static func day_of(unix: int) -> String:
	return Time.get_date_string_from_unix_time(unix)


## Unix time of a day's 00:00 UTC.
static func start_of(day: String) -> int:
	return Time.get_unix_time_from_datetime_string(day + "T00:00:00")


## The day before `day`.
static func prev_day(day: String) -> String:
	return day_of(start_of(day) - DAY)


## The day's seed: FNV-1a (32 bit) of "perigee-daily-YYYY-MM-DD".
static func seed_of(day: String) -> int:
	var h := 2166136261
	for b in ("perigee-daily-" + day).to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h


## The day's featured kind of moon.
static func featured(day: String) -> String:
	return FEATURED[(seed_of(day) >> 8) % FEATURED.size()]


## The day's recipe for Sim: plain moons with the featured kind mixed in, and the lap clock on.
static func recipe_of(day: String) -> Dictionary:
	return {"mix": {"moon": 3.0, featured(day): 1.0}, "rush": true}


## "Wed 2 Dec"
static func label(day: String) -> String:
	var d := Time.get_datetime_dict_from_unix_time(start_of(day))
	return "%s %d %s" % [WEEKDAYS[int(d.weekday)], int(d.day), MONTHS[int(d.month) - 1]]


## Seconds from `unix` until the next daily (00:00 UTC).
static func seconds_left(unix: int) -> int:
	return start_of(day_of(unix)) + DAY - unix


## "5 h 12 min", "12 min"
static func countdown_text(seconds: int) -> String:
	var m := maxi(1, ceili(seconds / 60.0))
	return ("%d h %d min" % [m / 60, m % 60]) if m >= 60 else ("%d min" % m)


## The day's scored run has been started (it may be unfinished).
static func played(days: Dictionary, day: String) -> bool:
	return days.get(day) is Dictionary


## Days in a row with a scored run, up to `today`. A streak still alive from yesterday counts until
## today's run is played or the day ends.
static func streak(days: Dictionary, today: String) -> int:
	var d := today if played(days, today) else prev_day(today)
	var n := 0
	while played(days, d):
		n += 1
		d = prev_day(d)
	return n


## Marks the day's scored run as started (score 0, unfinished) so it can't be retried.
static func begin(days: Dictionary, day: String) -> void:
	days[day] = {"moons": 0, "score": 0, "stars": 0, "perigees": 0, "leaps": 0, "time": 0.0, "date": start_of(day),
		"done": false, "practice": 0}
	trim(days)


## Records the scored run's result.
static func finish(days: Dictionary, day: String, entry: Dictionary) -> void:
	var e := entry.duplicate()
	e["done"] = true
	e["practice"] = int(days.get(day, {}).get("practice", 0))
	days[day] = e


## Keeps the best practice score of the day (never the scored one).
static func practice(days: Dictionary, day: String, score: int) -> void:
	if played(days, day):
		days[day]["practice"] = maxi(int(days[day].get("practice", 0)), score)


## Drops days older than HISTORY_DAYS.
static func trim(days: Dictionary) -> void:
	var keys := days.keys()
	keys.sort()
	while keys.size() > HISTORY_DAYS:
		days.erase(keys.pop_front())


## The last `n` days up to `today`, oldest first: [{day, label, score (-1: not played), done}].
static func recent(days: Dictionary, today: String, n := 7) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := today
	for i in n:
		var e: Variant = days.get(d)
		out.push_front({
			"day": d,
			"weekday": WEEKDAYS[int(Time.get_datetime_dict_from_unix_time(start_of(d)).weekday)],
			"score": int(e.get("score", 0)) if e is Dictionary else -1,
			"done": bool(e.get("done", false)) if e is Dictionary else false,
		})
		d = prev_day(d)
	return out
