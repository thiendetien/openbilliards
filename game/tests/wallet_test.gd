# Copyright (c) 2026 Bida Sim fork authors.
#
# godot --headless --path game --script res://tests/wallet_test.gd
extends SceneTree
func r(p, w := -1, f := []): return {"potted": p, "winner": w, "fouls": f}
func fresh(): Wallet.path = "user://wallet_test_w.cfg"; Cup.path = "user://wallet_test_c.cfg"; Stats.path = "user://wallet_test_s.cfg"; Wallet._cfg = ConfigFile.new(); Cup._cfg = ConfigFile.new(); Stats._cfg = ConfigFile.new(); GameSettings.write("table/cue", "ebony")
var bad := 0
func ok(n, c): print("ok   " if c else "FAIL ", n); bad += 0 if c else 1
func _init():
	fresh()
	ok("gift", Wallet.coins() == 100)
	ok("azure locked, ebony not", not CueParts.owned("azure") and CueParts.owned("ebony") and not CueParts.owned("carved") and not CueParts.owned("dragon"))
	ok("cannot afford", not Wallet.buy("cue", "azure") and Wallet.coins() == 100)
	Wallet.aim_for("azure")
	ok("target", Wallet.target() == "azure"); Wallet._add(250)
	ok("buy", Wallet.buy("cue", "azure") and Wallet.coins() == 50 and Wallet.target() == "" and CueParts.owned("azure") and not Wallet.buy("cue", "azure"))
	ok("special and prize cannot be bought", not Wallet.buy("cue", "carved") and not Wallet.buy("cue", "dragon"))
	ok("day cap", Wallet.earn_playing(150) == 150 and Wallet.earn_playing(150) == 50 and Wallet.earn_playing(5) == 0)
	var net := 0
	for i in 8: net += Wallet.earn_online()
	ok("net cap", net == 200); Wallet._cfg.set_value("today", "date", "2000-01-01")
	ok("next day", Wallet.earn_playing(10) == 10)
	var g: Array = Goals.open()
	ok("three kinds", g.size() == 3 and g[0].kind != g[1].kind and g[1].kind != g[2].kind and g[0].kind != g[2].kind)
	var c := Wallet.coins(); Wallet._cfg.set_value("goals", "open", [{"kind": "run", "goal": 3, "coins": 20, "have": 0, "arg": null}, {"kind": "level", "goal": 1, "coins": 40, "have": 0, "arg": 3}, {"kind": "cue", "goal": 3, "coins": 30, "have": 0, "arg": "azure"}])
	Goals.step("run", 1, true); Goals.step("run", 2, true)
	ok("a run is not added up", Goals.open()[0].have == 2)
	ok("weaker level does not count", Goals.step("level", 1, false, 2).is_empty())
	ok("stronger does", Goals.step("level", 1, false, 4).size() == 1)
	ok("other cue does not count", Goals.step("cue", 1, false, "ebony").is_empty() and Goals.open()[2].have == 0)
	ok("reached and replaced", Goals.step("run", 3, true).size() == 1 and Goals.open()[0].kind != "run" and Wallet.coins() == c + 60)
	Wallet.save(); Wallet._cfg = null
	ok("kept on disk", Wallet.coins() == c + 60 and CueParts.owned("azure"))
	for i in 10: CueLog.rack_won("azure")
	CueLog.run("azure", 5); CueLog.title("azure", 0)
	ok("log: " + CueLog.words("azure"), CueLog.bands("azure") == 1)
	print("bad ", bad)
	quit(1 if bad else 0)
