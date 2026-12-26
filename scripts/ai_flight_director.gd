class_name AIFlightDirector
extends Node
## Frontier AI Flight Director & Clohessy-Wiltshire Guidance Co-Pilot.
## Supports live Gemini API guidance when GEMINI_API_KEY env var is present,
## with instant deterministic physics-grounded callouts when offline or under tight frame latency.

signal guidance_ready(callout: String, burn_vector: String, risk_level: String)

var _http: HTTPRequest
var _busy: bool = false
var _last_ai_time: float = -99.0


func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_http_completed)


func analyze_telemetry(tel: Dictionary, rec: Dictionary, now_s: float) -> Dictionary:
	var tvec: Vector3 = rec.get("thrust", Vector3.ZERO)
	var lat: float = float(tel.get("lat_err_m", 0.0))
	var z_m: float = float(tel.get("z_m", 0.0))
	var closing: float = float(tel.get("closing_ms", 0.0))
	var ang: float = float(tel.get("ang_err_deg", 0.0))
	var fuel_pct: float = float(tel.get("fuel_pct", 100.0))

	var burn_str := "RCS [X:%+.2f  Y:%+.2f  Z:%+.2f]" % [tvec.x, tvec.y, tvec.z]
	var risk := "NOMINAL"
	var msg := "Corridor nominal — hold steady closing rate on V-bar."

	if bool(tel.get("docked", false)):
		risk = "CAPTURED"
		msg = "Hard capture confirmed! %s (%d/100)." % [str(tel.get("dock_grade", "DOCKED")), int(tel.get("dock_score", 90))]
	elif fuel_pct < 15.0:
		risk = "CRITICAL"
		msg = "Propellant low (%.0f%%) — use minimal pulse bursts, let Hill drift coast." % fuel_pct
	elif not bool(tel.get("speed_ok", true)):
		risk = "WARNING"
		msg = "Closing too fast (%.2f m/s at %.1f m) — fire +Z braking thruster NOW!" % [closing, z_m]
	elif not bool(tel.get("att_ok", true)):
		risk = "CAUTION"
		msg = "Attitude skew %.1f deg — engage SAS or null pitch/yaw before 10 m gate." % ang
	elif not bool(tel.get("corridor_ok", true)):
		risk = "CAUTION"
		msg = "Lateral offset %.2f m — translate X/Y back inside the cyan laser rings." % lat
	elif z_m < 6.0:
		risk = "FINAL GATE"
		msg = "Inside 6 m soft-capture gate — maintain 0.18 m/s closing to contact."

	# Optional live Gemini Frontier Model telemetry advisor (throttled to >= 12s)
	var api_key: String = OS.get_environment("GEMINI_API_KEY")
	if api_key != "" and not _busy and (now_s - _last_ai_time) >= 12.0 and not bool(tel.get("docked", false)):
		_request_gemini_advisory(api_key, tel, burn_str, now_s)

	return {"callout": msg, "burn": burn_str, "risk": risk}


func _request_gemini_advisory(api_key: String, tel: Dictionary, burn_str: String, now_s: float) -> void:
	_busy = true
	_last_ai_time = now_s
	var url := "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=%s" % api_key
	var prompt := (
		"You are CAPCOM Flight Director for SOLARIS DOCK on PICO Spatial XR. "
		+ "Telemetry: range=%.1fm, lat_err=%.2fm, closing=%.2fm/s, att_err=%.1fdeg, fuel=%.0f%%, recommended=%s. "
		+ "Reply in ONE crisp NASA mission-control sentence under 18 words."
	) % [
		float(tel.get("z_m", 0.0)),
		float(tel.get("lat_err_m", 0.0)),
		float(tel.get("closing_ms", 0.0)),
		float(tel.get("ang_err_deg", 0.0)),
		float(tel.get("fuel_pct", 100.0)),
		burn_str,
	]
	var payload := JSON.stringify({
		"contents": [{"parts": [{"text": prompt}]}],
		"generationConfig": {"maxOutputTokens": 48, "temperature": 0.2}
	})
	var err := _http.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload)
	if err != OK:
		_busy = false


func _on_http_completed(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	if code != 200:
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("candidates"):
		var cands: Array = parsed["candidates"]
		if cands.size() > 0:
			var txt: String = str(cands[0].get("content", {}).get("parts", [{}])[0].get("text", "")).strip_edges()
			if txt != "":
				guidance_ready.emit("AI CAPCOM: " + txt, "", "AI LIVE")
