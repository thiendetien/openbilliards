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
	Wallet._add(250)
	ok("buy", Wallet.buy("cue", "azure") and Wallet.coins() == 50 and CueParts.owned("azure") and not Wallet.buy("cue", "azure"))
	ok("special and prize cannot be bought", not Wallet.buy("cue", "carved") and not Wallet.buy("cue", "dragon"))
	ok("day cap", Wallet.earn(200) == 200 and Wallet.earn(150) == 100 and Wallet.earn(5) == 0 and Wallet.left_today() == 0)
	var given: Dictionary = Wallet._cfg.get_value("paid", "days")
	Wallet._cfg.set_value("paid", "days", {"2000-01-01": 300})
	ok("another day, and it forgets none", Wallet.earn(10) == 10 and Wallet._cfg.get_value("paid", "days").size() == 2)
	Wallet._cfg.set_value("paid", "days", given)
	var c := Wallet.coins()
	Wallet.telling()
	Wallet.told(500, ["cue_azure"], {Time.get_date_string_from_system(): 120})
	ok("what other devices earned counts for today", Wallet.coins() == 500 and Wallet.left_today() == 180)
	# a match: two down, then three won, the last of them clean and in one visit
	fresh(); c = Wallet.coins()
	var e := Earnings.new(); var st := Stats.new()
	var rack := func(mine: bool, fouls: Array, out: bool):
		e.start_rack(); st.start_rack()
		if not out: st.shot(true, true, false, r([], -1, fouls)); e.shot(st, true, true, r([], -1, fouls), 3); st.shot(false, false, false, r([])); e.shot(st, false, false, r([]), 3)
		st.shot(mine, out, false, r([9], 0 if mine else 1)); e.shot(st, mine, out, r([9], 0 if mine else 1), 3)
	rack.call(false, [], false); ok("lost", e.coins == 5 and e.lines.size() == 1)
	rack.call(false, [], false)
	rack.call(true, ["scratch"], false); ok("won with a foul", e.coins == 19)
	rack.call(true, [], false); ok("won clean", e.coins == 24)
	rack.call(true, [], true); e.match_over(true, 3)
	ok("run out, match, comeback", e.coins == 19 + 5 + 20 + 38 + 20 and e.lines.size() == 5)
	ok("all of it in the purse", Wallet.coins() == c + 5 + 5 + 19 + 24 + 102)
	e.net_rack(true, true, false); ok("online: the last rack mine, the match not", e.coins == 19)
	e.net_rack(true, false, false); ok("walk-over", e.walk_over() == 13)
	c = Wallet.coins()
	Wallet.save(); Wallet._cfg = null
	ok("kept on disk", Wallet.coins() == c)
	for i in 10: CueLog.rack_won("azure")
	CueLog.run("azure", 5); CueLog.title("azure", 0)
	ok("log: " + CueLog.words("azure"), CueLog.bands("azure") == 1)
	print("bad ", bad)
	quit(1 if bad else 0)
