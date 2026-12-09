class_name GameText
extends RefCounted
## Player-facing match text built by the UI (translatable, colour-blind aware team names), plus parsers
## that turn the match's plain-text feed lines and prompts into icon rows and button glyphs.

const MODE_NAMES := {"tdm": "Team Battle", "ffa": "Free-for-all", "ctf": "Capture the Flag", "koth": "King of the Toybox", "takeover": "Toy Takeover"}
const TEAM_WORDS := [["Green", "Orange"], ["Blue", "Amber"], ["Teal", "Raspberry"]]


static func team_name(t: int) -> String:
	if t < 0:
		return TranslationServer.translate("Free-for-all")
	var words: Array = TEAM_WORDS[clampi(Settings.colorblind, 0, TEAM_WORDS.size() - 1)]
	return TranslationServer.translate(words[clampi(t, 0, 1)])


static func team_full(t: int) -> String:
	if t < 0:
		return team_name(t)
	var words: Array = TEAM_WORDS[clampi(Settings.colorblind, 0, TEAM_WORDS.size() - 1)]
	return TranslationServer.translate("%s Team" % words[clampi(t, 0, 1)])


static func team_color(t: int) -> Color:
	return Teams.color_of(t) if t >= 0 else Color(0.85, 0.85, 0.9)


## "Green Team wins!", "Pvt. Pickles wins!", "Draw!"
static func winner(m: Match) -> String:
	if m == null or m.mode == null:
		return ""
	if m.mode.team_based:
		var t := m.mode.leading_team()
		return TranslationServer.translate("Draw!") if t < 0 else TranslationServer.translate("%s wins!") % team_full(t)
	var best := top_player(m)
	if best == null:
		return TranslationServer.translate("Draw!")
	if m.mode is ModeKOTH:
		return TranslationServer.translate("%s is King of the Toybox!") % best.name
	return TranslationServer.translate("%s wins!") % best.name


static func top_player(m: Match) -> Participant:
	var best: Participant = null
	var tie := false
	for o in m.participants:
		if best == null or o.score > best.score:
			best = o
			tie = false
		elif o.score == best.score:
			tie = true
	return null if tie else best


## Did this local player's side win? 1 win, 0 draw, -1 loss.
static func outcome_for(m: Match, p: Participant) -> int:
	if m.mode.team_based:
		var t := m.mode.leading_team()
		return 0 if t < 0 else (1 if t == p.team else -1)
	var best := top_player(m)
	return 0 if best == null else (1 if best == p else -1)


## Splits a match feed line into parts for an icon row:
## {"icon": kind, "a": name, "a_col": Color, "b": name, "b_col": Color, "text": middle text}
static func parse_feed(text: String, color: Color, m: Match) -> Dictionary:
	var out := {"icon": "", "a": "", "a_col": color, "b": "", "b_col": Color.WHITE, "text": text}
	var sep := "  ✖  "
	if text.contains(sep):
		var parts := text.split(sep, true, 1)
		out.icon = "ko"
		out.a = parts[0]
		out.b = parts[1]
		out.b_col = _color_of(parts[1], m)
		out.text = ""
		return out
	var rules := [
		[" got knocked over", "skull", "got knocked over"],
		[" wrecked ", "wreck", ""],
		[" grabbed the ", "flag", "grabbed the flag!"],
		[" CAPTURED the flag!", "flag", "CAPTURED the flag!"],
		[" returned the flag", "flag", "returned the flag"],
		[" dropped the ", "flag", "dropped the flag!"],
		[" joined the battle!", "join", "joined the battle!"],
	]
	for r in rules:
		var i := text.find(r[0])
		if i > 0:
			out.icon = r[1]
			out.a = text.substr(0, i)
			out.a_col = _color_of(out.a, m) if m else color
			if r[1] == "wreck":
				var rest := text.substr(i + r[0].length())
				out.b = rest
				out.b_col = Color(0.95, 0.85, 0.7)
				out.text = ""
			else:
				out.text = TranslationServer.translate(r[2])
			if r[1] == "flag":
				var team := 0 if text.contains("Green") else (1 if text.contains("Orange") else -1)
				out["flag_col"] = team_color(team) if team >= 0 else color
				if team < 0 and m:
					var p := _participant(out.a, m)
					out["flag_col"] = team_color(1 - p.team) if p and p.team >= 0 and not text.contains("returned") else color
			return out
	if text.ends_with(" left"):
		out.icon = "leave"
		out.a = text.trim_suffix(" left")
		out.a_col = Color(0.8, 0.8, 0.85)
		out.text = TranslationServer.translate("left")
	return out


static func _participant(n: String, m: Match) -> Participant:
	if m == null:
		return null
	for p in m.participants:
		if p.name == n:
			return p
	return null


static func _color_of(n: String, m: Match) -> Color:
	var p := _participant(n, m)
	return p.color if p else Color(0.9, 0.9, 0.9)


## "[E] Take over the RC Tank" -> {"action": "possess", "text": "Take over the RC Tank"} (translated)
static func parse_prompt(s: String) -> Dictionary:
	if s == "":
		return {}
	var action := ""
	var text := s
	if s.begins_with("["):
		var close := s.find("]")
		if close > 0:
			var key := s.substr(1, close - 1)
			text = s.substr(close + 1).strip_edges()
			action = "jump" if key in ["Space", "A"] else "possess"
	var tl := text
	if text.begins_with("Take over the "):
		var toy := text.trim_prefix("Take over the ")
		tl = TranslationServer.translate("Take over the %s") % TranslationServer.translate(toy)
	else:
		tl = TranslationServer.translate(text)
	return {"action": action, "text": tl}


## Binding code to show for an action and a player's device (-1 kb, >= 0 pad, -2 either: last used).
static func glyph_code(action: String, device: int) -> String:
	var pad := device >= 0 or (device == HumanController.DEVICE_ANY and Settings.last_input_pad)
	var list := Settings.binding_list(action, pad)
	return list[0] if not list.is_empty() else ""


static func fmt_time(t: float) -> String:
	var s := maxi(int(ceil(t)), 0)
	return "%d:%02d" % [s / 60, s % 60]


## Toy ability readouts ("PILLOW BAZOOKA   [Q] SLAM READY", "ROCKETS 40%   NITRO 80%"): every known
## phrase goes through tr() (longest first), numbers and key glyphs stay. Story lane: French in fr_story.py.
const HUD_PHRASES := ["PILLOW BAZOOKA", "SLAM READY", "ROCKETS READY", "BOMB READY", "CANNON READY", "ROAR READY",
	"DASH READY", "HIGH-KICK READY", "GUARD BROKEN!", "OVERHEATED!", "RE-CORKING...", "RELOADING", "CORK PISTOL",
	"GLAM BLASTER", "x2 JUMP", "RE-CORK", "HIGH-KICK", "HANDBAG", "CUTLASS", "CYMBALS", "ROCKETS", "CANNON", "SHIELD",
	"SWORD", "STARS", "CORKS", "BOOST", "HOVER", "LASER", "NITRO", "BOMB", "SLAM", "DASH", "BITE", "ROAR"]


static func hud_phrases(s: String) -> String:
	if s == "" or TranslationServer.get_locale().begins_with("en"):
		return s
	var out := s
	var marks := {}
	for i in HUD_PHRASES.size():
		var ph: String = HUD_PHRASES[i]
		if out.contains(ph):
			var tok := "{%d}" % i
			out = out.replace(ph, tok)
			marks[tok] = TranslationServer.translate(ph)
	for tok in marks:
		out = out.replace(tok, marks[tok])
	return out
