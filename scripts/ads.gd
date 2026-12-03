extends Node
## Rewarded ads, the only ads in sahur: watched on purpose, from the main menu, for coins.
## Never in a match. Only the Google Play build carries the ad plugin (SahurAds, see
## tools/play/ads); everywhere else available() is false and the menu hides the offer.
## "fakeads" on the command line pretends (desktop tests).

signal reward_done(purpose)       # the ad was watched to the end: pay `purpose`
signal ad_closed(purpose, rewarded)
signal status_changed

const Cfg = preload("res://scripts/ads_config.gd")

var _ads = null
var _fake = false
var _purpose = ""
var _rewarded = false
var loaded = false
var showing = false
var last_error = ""


func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	Game.trace("ads")
	_fake = OS.is_debug_build() and ("fakeads" in OS.get_cmdline_args() or "--fakeads" in OS.get_cmdline_args())
	if _fake:
		loaded = true
		return
	if Engine.has_singleton("SahurAds"):
		_ads = Engine.get_singleton("SahurAds")
		_ads.connect("loaded", self, "_on_loaded")
		_ads.connect("failed_to_load", self, "_on_failed")
		_ads.connect("rewarded", self, "_on_rewarded")
		_ads.connect("closed", self, "_on_closed")
		_ads.connect("show_failed", self, "_on_show_failed")
		# consent first (UMP: the EU / UK form when the law asks for it), then the first ad
		call_deferred("_start")


func _start() -> void:
	if _ads:
		_ads.init(Cfg.REWARDED_ID, OS.is_debug_build())


## The plugin is here (the Play build). Whether an ad is ready right now: `loaded`.
func available() -> bool:
	return _fake or _ads != null


## Show a rewarded ad; reward_done(purpose) fires if it was watched to the end.
func show_rewarded(purpose: String) -> bool:
	if showing or not loaded:
		if _ads and not loaded:
			_ads.load_ad()
		return false
	_purpose = purpose
	_rewarded = false
	showing = true
	emit_signal("status_changed")
	if _fake:
		get_tree().create_timer(1.0).connect("timeout", self, "_fake_done")
		return true
	_ads.show_ad()
	return true


## The privacy options form (the menu shows the button when the consent form applies).
func privacy_required() -> bool:
	return _ads != null and _ads.privacy_required()


func show_privacy() -> void:
	if _ads:
		_ads.show_privacy()


func _fake_done() -> void:
	_on_rewarded("coins", 1)
	_on_closed()


func _on_loaded() -> void:
	loaded = true
	last_error = ""
	emit_signal("status_changed")


func _on_failed(err: String) -> void:
	loaded = false
	last_error = err
	emit_signal("status_changed")


func _on_rewarded(_type: String, _amount: int) -> void:
	_rewarded = true


func _on_closed() -> void:
	showing = false
	if _rewarded:
		emit_signal("reward_done", _purpose)
	emit_signal("ad_closed", _purpose, _rewarded)
	if not _fake:
		loaded = false
		if _ads:
			_ads.load_ad()           # the next one, ready for later
	emit_signal("status_changed")


func _on_show_failed(err: String) -> void:
	showing = false
	loaded = false
	last_error = err
	if _ads:
		_ads.load_ad()
	emit_signal("status_changed")
