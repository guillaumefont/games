extends RefCounted
## In-mission story lines: a trigger, event or goal says {"line": "i_1_07"} and gets the speaker, the words and the
## Kokoro voice of that line of aurite-front/story/*.md (scripts/story_data.gd). Preload it (no class_name: packs).
const StoryData := preload("res://scripts/story_data.gd")

## Story speaker -> radio portrait (D.SPEAKERS).
const WHO := {"HARROW": "harrow", "DACE": "dace", "VEY": "vey", "BRANN": "brann", "ROE": "roe", "QUILL": "quill",
	"CANTOR": "cantor", "PRISONER": "prisoner", "DRILLER": "driller", "OLD WOMAN": "old_woman"}

static var _by_key := {}

## {"who": portrait id, "say": words, "key": voice key}, or {} for an unknown key.
static func line(key: String) -> Dictionary:
	if _by_key.is_empty():
		for c in StoryData.SCRIPT.get("camps", []):
			for ep in c.eps:
				for sg in ep.segs:
					for l in sg.lines:
						_by_key[l.key] = {"who": WHO.get(l.who, "van_hq"), "say": l.say, "key": l.key, "ep": ep.id, "seg": sg.kind}
	return _by_key.get(key, {})

## Every line of an episode's segment kind ("act", "twist", ...): [{who, say, key}], in script order.
static func of(ep_id: String, kind := "") -> Array:
	line("")
	var r: Array = []
	for k in _by_key:
		var l: Dictionary = _by_key[k]
		if l.ep == ep_id and (kind == "" or l.seg == kind): r.append(l)
	return r
