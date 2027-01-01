// The self-test's cases, in the order they run. The tools for them are in scr_test.

#macro T_SUM_NUMBERS 3958545468      // checksums that must be the same on every platform
#macro T_SUM_RNG 3667118780

function test_cases()
{
	return [
		["numbers", t_numbers], ["random numbers", t_rng], ["checksums", t_checksums], ["values", t_values], ["differences", t_differences], ["fields", t_fields], ["world", t_world],
		["wrong options", t_options], ["inputs", t_inputs], ["one device", t_alone],
		["two players, good network", function() { t_match("clean", 2, 600, {}, {}); }],
		["two players, slow network", function()
		{
			var _s = t_match("slow", 2, 900, { lag: 50, jitter: 20 }, {});
			t_ok(_s.reached > 850, "a slow network does not slow the game: frame " + string(_s.reached));
			t_near(_s.ping, 140, 45, "ping");
		}],
		["two players, bad network", function() { t_match("bad", 2, 900, { lag: 60, jitter: 60, loss: 0.15, duplicate: 0.1 }, {}); }],
		["two players, terrible network", function() { t_match("terrible", 2, 600, { lag: 120, jitter: 120, loss: 0.4, duplicate: 0.3 }, {}); }],
		["three players", function() { t_match("three", 3, 600, { lag: 40, jitter: 30, loss: 0.1 }, {}); }],
		["four players", function() { t_match("four", 4, 500, { lag: 30, jitter: 30, loss: 0.1, duplicate: 0.05 }, {}); }],
		["no guessing", function() { t_is(t_match("lockstep", 2, 300, { lag: 30, jitter: 10, loss: 0.05 }, { max_prediction: 0, input_delay: 3 }).rollbacks, 0, "nothing to play again"); }],
		["no guessing, no delay", function() { t_match("lockstep 0", 2, 300, { lag: 20 }, { max_prediction: 0, input_delay: 0 }); }],
		["no input delay", function() { t_match("delay 0", 2, 400, { lag: 40, jitter: 10 }, { input_delay: 0 }); }],
		["changing the delay", t_delay], ["analog inputs", t_analog], ["two players on one device", t_couch], ["time sync", t_time_sync], ["different screens", t_update],
		["a player leaves", t_leave], ["taking a player out", t_remove], ["leaving with four, bad network", t_leave_four], ["cable pulled", t_timeout], ["one link breaks", t_one_link], ["game stands still", t_freeze],
		["spectators", t_spectators], ["too many spectators", t_spectators_full], ["spectated player leaves", t_spectate_leave],
		["desync found", t_desync], ["sync test, good game", t_sync_good], ["sync test, forgotten value", t_sync_forgotten], ["sync test, random()", t_sync_random],
		["other version", t_versions], ["restarted player", t_restart], ["anyone", t_anyone], ["number peers", t_number_peers], ["broken packets", t_garbage], ["effects once", t_once], ["wrong order of calls", t_order],
		["robot boxing", t_boxing], ["spin island", t_island], ["speed", t_speed], ["real UDP", t_udp]
	];
}

/// The demo's fight, with rollback and without it, on a bad network: it must be the fight that was played alone
function t_boxing()
{
	var _script = boxing_script(3, 1500), _lab = new BoxingLab([false, true], { lag: 100, jitter: 40, loss: 0.1 }, _script), _plain = new BoxingGame(), i;
	repeat (1300) _lab.update(1000 / 60);
	var _seen = _lab.devices, _pushes = 0;
	for (i = 0; i < 1300; i++) if (_script.keys[i][0] & (Key.Dash | BOX_BIG)) _pushes++;
	t_ok(_pushes > 20 && _script.over > 0, "a real fight: " + string(_pushes) + " punches, knock-out at " + string(_script.over));
	for (i = 0; i < 4; i++)
	{
		var _d = _seen[i], _n = rollnet_frame(_d.session), _what = (_d.rollback ? "rollback " : "waiting ") + string(i);
		t_is(_d.desyncs, 0, _what + ": no desync");
		t_ok(_n > (_d.rollback ? 1150 : 700), _what + ": got to frame " + string(_n));
	}
	// both have played on to another frame, so compare the blows and the energy at the frame both are sure of: play alone up to there
	for (i = 1; i < 4; i += 2)
	{
		var _s = _seen[i].session, _to = rollnet_confirmed_frame(_s) + 1, _again = new BoxingGame(), _delay = rollnet_stats(_s).input_delay;
		for (var _f = 0; _f < _to; _f++) _again.step(_f < _delay ? [0, 0] : _script.keys[_f]);
		for (; _f < rollnet_frame(_s); _f++) _again.step([_s.__used[0][_f % 256], _s.__used[1][_f % 256]]);        // the guesses since then
		t_is(string([_again.tick, _again.who[0].px, _again.who[1].px, _again.who[0].energy, _again.who[1].energy, _again.who[0].won]), string([_seen[i].game.tick, _seen[i].game.who[0].px, _seen[i].game.who[1].px, _seen[i].game.who[0].energy, _seen[i].game.who[1].energy, _seen[i].game.who[0].won]), "the same fight");
	}
	t_ok(_seen[2].late < 60 && _seen[0].late > 100, "a press counts after " + string(_seen[2].late) + " ms with rollback, " + string(_seen[0].late) + " ms without");
	t_ok(_seen[2].frozen + _seen[3].frozen < _seen[0].frozen + _seen[1].frozen, "frozen: " + string(_seen[2].frozen) + " ms with rollback, " + string(_seen[0].frozen) + " ms without");
	t_log("     boxing: press " + string(round(_seen[2].late)) + " / " + string(round(_seen[0].late)) + " ms, frozen " + string(round(_seen[2].frozen)) + " / " + string(round(_seen[0].frozen)) + " ms, rollbacks " + string(rollnet_stats(_seen[2].session, 1).rollbacks));
	_lab.destroy();
}

/// The island with four robots and 40 balls on two devices: the same game, also after the cable was out for a while, and played by the same buttons alone
function t_island()
{
	var _lab = new IslandLab([false, true], { lag: 100, jitter: 40, loss: 0.1 }, 40), _d = _lab.devices, _sure = [[], [], [], []], i;
	// plays on and writes down the buttons that can't change any more
	var _play = method({ lab: _lab, d: _d, sure: _sure }, function(_times)
	{
		repeat (_times)
		{
			lab.update(1000 / 60);
			for (var i = 0; i < 4; i++) for (var _f = array_length(sure[i]); _f <= rollnet_confirmed_frame(d[i].session); _f++) array_push(sure[i], island_inputs(d[i].session, _f));
		}
	});
	_play(700);
	for (i = 0; i < 4; i++)
	{
		t_is(_d[i].desyncs, 0, "island " + string(i) + ": no desync");
		t_ok(rollnet_frame(_d[i].session) > (_d[i].rollback ? 600 : 350), "island " + string(i) + ": got to frame " + string(rollnet_frame(_d[i].session)));
	}
	var _falls = [0, 0];
	for (i = 0; i < 4; i++) { _falls[0] += _d[0].game.who[i].falls; _falls[1] += _d[2].game.who[i].falls; }
	t_ok(_d[2].frozen < _d[0].frozen, "frozen: " + string(round(_d[2].frozen)) + " ms with rollback, " + string(round(_d[0].frozen)) + " ms without");
	t_log("     island: robots thrown off: " + string(_falls[1]) + " with rollback, " + string(_falls[0]) + " without; frozen " + string(round(_d[2].frozen)) + " / " + string(round(_d[0].frozen)) + " ms");
	// the cable is out for a while
	var _before = rollnet_frame(_d[2].session);
	_lab.cut = true;
	_play(100);
	var _stuck = rollnet_frame(_d[2].session);
	t_ok(_stuck - _before <= 24, "without the cable it plays on for " + string(_stuck - _before) + " frames and waits");
	_lab.cut = false;
	_play(200);
	t_ok(rollnet_frame(_d[2].session) > _stuck + 120, "and goes on when it is back: " + string(rollnet_frame(_d[2].session) - _stuck) + " frames");
	// each device against a game that is played once from start to end, without going back
	for (i = 0; i < 4; i++)
	{
		t_is(_d[i].desyncs, 0, "island " + string(i) + ": still no desync");
		var _s = _d[i].session, _again = new IslandGame(_lab.seed, 40), _n = array_length(_sure[i]), _one = buffer_create(4096, buffer_grow, 1), _two = buffer_create(4096, buffer_grow, 1), _f;
		for (_f = 0; _f < _n; _f++) _again.step(_sure[i][_f]);
		for (; _f < rollnet_frame(_s); _f++) _again.step(island_inputs(_s, _f));         // the guesses since then
		_again.save(_one);
		_d[i].game.save(_two);
		t_ok(buffer_tell(_one) > 1900 && buffer_tell(_one) == buffer_tell(_two) && rollnet_checksum(_one, buffer_tell(_one)) == rollnet_checksum(_two, buffer_tell(_two)), "island " + string(i) + ": the same " + string(buffer_tell(_two)) + " bytes as a game without rollback, frame " + string(_f));
		buffer_delete(_one);
		buffer_delete(_two);
	}
	_lab.destroy();
}
function island_inputs(_s, _f) { return [_s.__used[0][_f % 256], _s.__used[1][_f % 256], _s.__used[2][_f % 256], _s.__used[3][_f % 256]]; }

function t_numbers()
{
	var _worst = 0;
	for (var i = -800; i <= 800; i++)
	{
		var _d = i * 0.73;
		_worst = max(_worst, abs(rollnet_dsin(_d) - dsin(_d)), abs(rollnet_dcos(_d) - dcos(_d)));
		var _a = rollnet_darctan2(rollnet_dsin(_d), rollnet_dcos(_d)), _w = _d - floor(_d / 360) * 360, _e = abs(_a - _w);
		_worst = max(_worst, min(_e, 360 - _e) / 57);
	}
	t_ok(_worst * 1000000000 < (os_browser == browser_not_a_browser ? 0.01 : 100), "sin, cos, arctan2 are off by " + string_format(_worst, 1, 18));
	t_is(rollnet_dsin(0), 0, "sin 0"); t_is(rollnet_dsin(90), 1, "sin 90"); t_is(rollnet_dcos(180), -1, "cos 180"); t_is(rollnet_dsin(180), 0, "sin 180");
	t_is(rollnet_darctan2(0, 0), 0, "arctan of nothing"); t_is(rollnet_darctan2(1, 0), 90, "up"); t_is(rollnet_darctan2(0, -1), 180, "left"); t_is(rollnet_darctan2(-1, 0), 270, "down");
	t_near(rollnet_point_direction(10, 10, 40, -20), 45, 0.0000001, "direction"); t_near(rollnet_lengthdir_y(10, 30), -5, 0.0000001, "lengthdir_y");
	// the bits, not only about the value: the same checksum on every platform
	var _b = buffer_create(65536, buffer_grow, 1);
	for (var i = 0; i < 3000; i++) { var _v = rollnet_dsin(i * 1.37) * 3 + rollnet_dcos(i * 0.11); buffer_write(_b, buffer_f64, _v); buffer_write(_b, buffer_f64, rollnet_darctan2(_v, i - 1500)); buffer_write(_b, buffer_f64, sqrt(i * 1.7)); }
	t_is(rollnet_checksum(_b, buffer_tell(_b)), T_SUM_NUMBERS, "checksum of 9000 numbers");
	// GameMaker's own: only written down, to show why the safe ones exist
	buffer_seek(_b, buffer_seek_start, 0);
	for (var i = 0; i < 3000; i++) { buffer_write(_b, buffer_f64, dsin(i * 1.37)); buffer_write(_b, buffer_f64, point_direction(0, 0, i - 1500, i * 0.7)); }
	t_log("     GameMaker's own dsin and point_direction here: " + string(rollnet_checksum(_b, buffer_tell(_b))));
	buffer_delete(_b);
}

function t_rng()
{
	var _r = rollnet_rng(1), _b = buffer_create(1024, buffer_grow, 1), _low = 1, _high = 0, _sum = 0, _faces = array_create(6, 0);
	repeat (6000) { var _v = rollnet_rng_next(_r), _k = floor(_v * 6); _low = min(_low, _v); _high = max(_high, _v); _sum += _v; _faces[_k] += 1; buffer_write(_b, buffer_f64, _v); }
	t_is(rollnet_checksum(_b, buffer_tell(_b)), T_SUM_RNG, "checksum of 6000 random numbers");
	buffer_delete(_b);
	t_ok(_low >= 0 && _high < 1, "0 to 1"); t_near(_sum / 6000, 0.5, 0.02, "average");
	for (var i = 0; i < 6; i++) t_near(_faces[i], 1000, 130, "side " + string(i));
	var _a = { a: _r.a, b: _r.b }, _x = rollnet_rng_whole(_r, 1, 1000000);
	t_is(rollnet_rng_whole(_a, 1, 1000000), _x, "goes on from a saved state");
	t_ok(rollnet_rng_next(rollnet_rng(5)) != rollnet_rng_next(rollnet_rng(6)), "other seeds, other numbers");
	var _w = rollnet_rng_range(_r, 5, 6); t_ok(_w >= 5 && _w < 6, "range");
	rollnet_rng(4294967295); rollnet_rng(0);
}

function t_checksums()
{
	var _b = buffer_create(16, buffer_fixed, 1);
	buffer_write(_b, buffer_text, "123456789");
	t_is(rollnet_checksum(_b, 9), 873187033, "CRC32 of 123456789 (GameMaker leaves out the last inversion)");
	t_is(rollnet_checksum(_b, 0), 0, "nothing");
	buffer_delete(_b);
}

function t_values()
{
	var _b = buffer_create(16, buffer_grow, 1);
	var _v = { b: 1, a: [1.5, "héllo", undefined, true, false, { deep: -0.1 }], c: "", n: 0, call: function() { return 7; } };
	rollnet_write_value(_b, _v);
	var _size = buffer_tell(_b);
	buffer_seek(_b, buffer_seek_start, 0);
	var _r = rollnet_read_value(_b);
	t_is(buffer_tell(_b), _size, "read all of it");
	t_is(_r.a[1], "héllo", "text"); t_is(_r.a[5].deep, -0.1, "deep"); t_ok(is_undefined(_r.a[2]) && _r.a[3] == true && _r.a[4] == false, "undefined and bools"); t_is(_r.b, 1, "number"); t_ok(!struct_exists(_r, "call"), "functions stay out");
	// into the same struct: references and functions stay
	var _deep = _v.a[5], _list = _v.a;
	_v.b = 9; _deep.deep = 3; array_push(_v.a, 4); _v.later = 1;
	buffer_seek(_b, buffer_seek_start, 0);
	rollnet_read_value(_b, _v);
	t_is(_v.b, 1, "back"); t_is(_deep.deep, -0.1, "the same inner struct"); t_is(array_length(_list), 6, "the same array, shorter again"); t_ok(!struct_exists(_v, "later"), "a new field goes away"); t_is(_v.call(), 7, "functions stay");
	// the order of the fields does not matter
	var _c = buffer_create(16, buffer_grow, 1);
	buffer_seek(_b, buffer_seek_start, 0);
	rollnet_write_value(_b, { x1: 1, a_b: 2, aB: 3 }); rollnet_write_value(_c, { aB: 3, x1: 1, a_b: 2 });
	t_is(rollnet_checksum(_b, buffer_tell(_b)), rollnet_checksum(_c, buffer_tell(_c)), "field order");
	buffer_seek(_c, buffer_seek_start, 0); buffer_write(_c, buffer_u8, 77); buffer_seek(_c, buffer_seek_start, 0);
	global.t_buffer = _c;
	t_throws(function() { rollnet_read_value(global.t_buffer); }, "something else", "not a value");
	buffer_delete(_b); buffer_delete(_c);
}

function t_say(_a, _b, _v, _w)
{
	buffer_seek(_a, buffer_seek_start, 0); buffer_seek(_b, buffer_seek_start, 0);
	rollnet_write_value(_a, _v); rollnet_write_value(_b, _w);
	return rollnet_describe_difference(_a, buffer_tell(_a), _b, buffer_tell(_b));
}
function t_differences()
{
	var _a = buffer_create(16, buffer_grow, 1), _b = buffer_create(16, buffer_grow, 1);
	t_is(t_say(_a, _b, { ball: { x1: 1 }, l: [1, 2] }, { ball: { x1: 1 }, l: [1, 2] }), "no difference", "the same");
	t_is(t_say(_a, _b, { ball: { x1: 1.5 }, l: [1, 2] }, { ball: { x1: 2.5 }, l: [1, 2] }), "ball.x1: 1.500000000000, then 2.500000000000", "a field");
	t_is(t_say(_a, _b, { l: [1, { q: 2 }] }, { l: [1, { q: 3 }] }), "l[1].q: 2, then 3", "in an array");
	t_is(t_say(_a, _b, { l: [1] }, { l: [1, 3] }), "l: 1 items, then 2", "longer");
	t_is(t_say(_a, _b, { l: 1 }, { l: 1, m: 1 }), "m: new the second time", "new");
	t_is(t_say(_a, _b, { l: 1, m: 1 }, { l: 1 }), "m: gone the second time", "gone");
	buffer_seek(_a, buffer_seek_start, 0); buffer_seek(_b, buffer_seek_start, 0); buffer_write(_a, buffer_u32, 5); buffer_write(_b, buffer_u32, 261);
	t_is(rollnet_describe_difference(_a, 4, _b, 4), "byte 1 (sizes 4 and 4)", "hand-written states");
	buffer_delete(_a); buffer_delete(_b);
}

function t_fields()
{
	var _f = rollnet_fields(["px", "py", "speed_now"]), _b = buffer_create(16, buffer_grow, 1), _s = { px: 1.25, py: -3, speed_now: 0.1, other: 5 };
	rollnet_write_fields(_b, _s, _f);
	t_is(buffer_tell(_b), 24, "8 bytes each");
	_s.px = 0; _s.py = 0; _s.speed_now = 0;
	buffer_seek(_b, buffer_seek_start, 0); rollnet_read_fields(_b, _s, _f);
	t_ok(_s.px == 1.25 && _s.py == -3 && _s.speed_now == 0.1, "struct: " + string(_s));
	var _i = instance_create_depth(0, 0, 0, obj_test_bullet);
	_i.px = 7; _i.py = 8; _i.speed_now = 9.5;
	buffer_seek(_b, buffer_seek_start, 0); rollnet_write_fields(_b, _i, _f);
	_i.px = 0; _i.py = 0; _i.speed_now = 0;
	buffer_seek(_b, buffer_seek_start, 0); rollnet_read_fields(_b, _i, _f);
	t_ok(_i.px == 7 && _i.py == 8 && _i.speed_now == 9.5, "instance");
	instance_destroy(_i); buffer_delete(_b);
}

function t_world()
{
	var _w = rollnet_world_create([[obj_test_bullet, ["vx", "life"]]], "Instances"), _b = buffer_create(16, buffer_grow, 1);
	var _one = rollnet_world_add(_w, obj_test_bullet, 10, 20, { vx: 1, life: 3 });
	var _two = rollnet_world_add(_w, obj_test_bullet, 30, 40, { vx: 2 });
	var _three = rollnet_world_add(_w, obj_test_bullet, 50, 60);
	t_is(_two.life, 0, "a field that was not given");
	rollnet_world_write(_w, _b);
	var _sum = rollnet_checksum(_b, buffer_tell(_b));
	rollnet_world_remove(_w, _two); rollnet_world_add(_w, obj_test_bullet, 1, 1, { vx: 9 }); _one.x = 99; _one.life = 1;
	t_ok(!instance_exists(_two), "removed"); t_is(rollnet_world_count(_w), 3, "three again");
	buffer_seek(_b, buffer_seek_start, 0); rollnet_world_read(_w, _b);
	t_is(instance_number(obj_test_bullet), 3, "back to the three"); t_ok(instance_exists(_one) && _one.x == 10 && _one.life == 3, "the first one is the same instance"); t_ok(instance_exists(_three), "the third too");
	global.t_order = [];
	rollnet_world_each(_w, obj_test_bullet, function(_i) { array_push(global.t_order, _i.x); });
	t_is(string(global.t_order), string([10, 30, 50]), "in the old order");
	buffer_seek(_b, buffer_seek_start, 0); rollnet_world_write(_w, _b);
	t_is(rollnet_checksum(_b, buffer_tell(_b)), _sum, "the same bytes");
	t_throws(function() { rollnet_world_add(rollnet_world_create([], "Instances"), obj_test_bullet, 0, 0); }, "kinds", "an unknown object");
	rollnet_world_clear(_w); t_is(instance_number(obj_test_bullet), 0, "cleared"); buffer_delete(_b);
}

function t_plain_options(_more)
{
	var _o = { players: [ROLLNET_LOCAL, "B"], save: function(_b) { buffer_write(_b, buffer_u8, 1); }, load: function() {}, step: function() {}, send: function() {} }, _k = struct_get_names(_more);
	for (var i = 0; i < array_length(_k); i++) _o[$ _k[i]] = _more[$ _k[i]];
	return _o;
}

function t_options()
{
	t_throws(function() { rollnet_create(5); }, "struct", "no struct");
	var _bad = [
		[{ players: 2 }, "players"], [{ players: [] }, "players"], [{ players: ["A", "B"] }, "ROLLNET_LOCAL"], [{ players: [ROLLNET_LOCAL, undefined] }, "undefined"],
		[{ save: undefined }, "save"], [{ step: "x" }, "step"], [{ send: undefined }, "send"], [{ input: buffer_f32 }, "input"], [{ input: [] }, "input"], [{ input_delay: 31 }, "input_delay"],
		[{ input_delay: 1.5 }, "input_delay"], [{ max_prediction: -1 }, "max_prediction"], [{ fps: 0 }, "fps"], [{ sync_test: 2 }, "sync test"], [{ info: string_repeat("x", 201) }, "info"], [{ seed: -1 }, "seed"]
	];
	for (var i = 0; i < array_length(_bad); i++)
	{
		global.t_options = t_plain_options(_bad[i][0]);
		t_throws(function() { rollnet_create(global.t_options); }, _bad[i][1], "option " + string(i));
	}
	var _s = rollnet_create(t_plain_options({}));
	t_is(rollnet_state(_s), RollnetState.Connecting, "waits"); t_is(rollnet_frame(_s), 0, "frame 0"); t_is(rollnet_confirmed_frame(_s), -1, "nothing certain");
	t_ok(!rollnet_advance(_s, 0), "no frame before the others are there");
	rollnet_destroy(_s); rollnet_destroy(_s);
	t_ok(!rollnet_advance(_s, 0), "nothing after the end");
}

/// Inputs outside of their type are made to fit, the same here as at the others
function t_inputs()
{
	var _o = t_plain_options({ players: [ROLLNET_LOCAL], input: [buffer_u8, buffer_s8, buffer_u16, buffer_s16, buffer_u32, buffer_s32], input_delay: 0 });
	global.t_seen = undefined;
	_o.step = function(_in) { global.t_seen = _in[0]; };
	var _s = rollnet_create(_o);
	rollnet_advance(_s, [300, -300, 70000, 1.6, 5000000000, "x"]);
	var _want = [255, -128, 65535, 2, 4294967295, 0];
	for (var i = 0; i < 6; i++) t_ok(global.t_seen[i] == _want[i], "made to fit: " + string(global.t_seen));
	rollnet_advance(_s, [1]); t_is(string(global.t_seen), string([1, 0, 0, 0, 0, 0]), "too short");
	rollnet_advance(_s, undefined); t_is(string(global.t_seen), string([0, 0, 0, 0, 0, 0]), "nothing");
	rollnet_destroy(_s);
}

function t_alone()
{
	var _net = new TNet(), _node = _net.add("A", { players: [ROLLNET_LOCAL, ROLLNET_LOCAL], input_delay: 0 }, new SparkGame(2, 99));
	_net.run(300);
	t_is(rollnet_frame(_node.session), 300, "a frame per call"); t_is(rollnet_confirmed_frame(_node.session), 299, "all certain at once"); t_is(rollnet_stats(_node.session).rollbacks, 0, "no rollbacks");
	t_agree([_node], 2, "alone");
	_net.close();
}

function t_delay()
{
	var _net = t_make(2, { lag: 40, jitter: 20, loss: 0.1 }, {});
	_net.run(100); rollnet_set_input_delay(_net.nodes[0].session, 7);
	_net.run(100); rollnet_set_input_delay(_net.nodes[0].session, 0); rollnet_set_input_delay(_net.nodes[1].session, 3);
	_net.run(150);
	t_ok(t_agree(_net.nodes, 2, "other delays") > 300, "far enough"); t_is(rollnet_stats(_net.nodes[1].session).input_delay, 3, "the new delay");
	_net.close();
}

function t_analog()
{
	var _net = new TNet(), _names = ["A", "B"];
	for (var i = 0; i < 2; i++)
	{
		var _node = _net.add(_names[i], { players: t_players(2, i, _names), input: [buffer_u8, buffer_s16], check_every: 10, network: { lag: 40, jitter: 40, loss: 0.2, seed: i } }, new SparkGame(2, 99));
		_node.session.__fn_step = method(_node, function(_in, _f) { game.players[0].vx += _in[0][1] / 30000; game.players[1].vy += _in[1][1] / 30000; game.step([_in[0][0], _in[1][0]], session); });
	}
	repeat (600)
	{
		_net.now += 1000 / 60; _net.deliver();
		for (var i = 0; i < 2; i++) { var _k = _net.random_keys(_net.nodes[i]), _stick = rollnet_rng_whole(_net.nodes[i].rng, -32768, 32767); rollnet_advance(_net.nodes[i].session, [_k, _stick]); }
	}
	var _f = min(rollnet_confirmed_frame(_net.nodes[0].session), rollnet_confirmed_frame(_net.nodes[1].session));
	t_ok(_f > 400, "got to frame " + string(_f)); t_is(_net.nodes[0].sums[_f], _net.nodes[1].sums[_f], "the same state"); t_is(_net.nodes[0].desyncs + _net.nodes[1].desyncs, 0, "no desync");
	_net.close();
}

function t_couch()
{
	var _net = new TNet(), _network = { lag: 40, jitter: 20, loss: 0.1 };
	_net.add("A", { players: [ROLLNET_LOCAL, "B", ROLLNET_LOCAL, "B"], check_every: 10, network: _network }, new SparkGame(4, 99));
	_net.add("B", { players: ["A", ROLLNET_LOCAL, "A", ROLLNET_LOCAL], check_every: 10, network: _network }, new SparkGame(4, 99));
	_net.run(500);
	t_ok(t_agree(_net.nodes, 4, "two and two") > 400, "far enough"); t_is(t_events(_net.nodes[0], RollnetEvent.PeerConnected), 1, "one device");
	rollnet_leave(_net.nodes[1].session); _net.nodes[1].on = false; _net.run(30);
	t_is(t_events(_net.nodes[0], RollnetEvent.PlayerLeft), 2, "both of its players left");
	_net.close();
}

function t_time_sync()
{
	// B stands still for a moment and its clock runs 2% slower: A has to wait now and then, B hardly ever
	var _net = t_make(2, { lag: 50, jitter: 10 }, {}), _a = _net.nodes[0], _b = _net.nodes[1], _acc = 0, _gap = 0, _count = 0;
	_net.run(30);
	_b.on = false; _net.run(6); _b.on = true;
	repeat (1200)
	{
		_acc += 0.98;
		_b.on = _acc >= 1;
		if (_b.on) _acc -= 1;
		_net.tick();
		if (_net.now > 8000) { _gap += rollnet_frame(_a.session) - rollnet_frame(_b.session); _count++; }
	}
	_b.on = true;
	t_near(_gap / _count, 0, 1.6, "frames A is ahead on average");
	var _sa = rollnet_stats(_a.session, 1), _sb = rollnet_stats(_b.session, 0);
	t_ok(_sa.waits > 10 && _sb.waits <= 3, "waits: " + string(_sa.waits) + " and " + string(_sb.waits)); t_ok(_sa.deepest_rollback <= 8, "deepest " + string(_sa.deepest_rollback));
	_net.run(30); t_agree(_net.nodes, 2, "time sync");
	_net.close();
}

function t_update()
{
	// one screen at 144 Hz, one at 30: rollnet_update plays the same speed on both
	var _net = t_make(2, { lag: 20 }, {}), _next = [0, 0], _dt = [1000 / 144, 1000 / 30], _start = _net.now;
	while (_net.now < _start + 8000)
	{
		_net.now += 1; _net.deliver();
		for (var i = 0; i < 2; i++) if (_net.now >= _start + _next[i])
		{
			_next[i] += _dt[i];
			global.t_node = _net.nodes[i]; global.t_net = _net;
			rollnet_update(_net.nodes[i].session, function() { return global.t_net.random_keys(global.t_node); });
		}
	}
	t_near(rollnet_frame(_net.nodes[0].session), 470, 14, "144 Hz: frames in 8 s"); t_near(rollnet_frame(_net.nodes[1].session), 470, 14, "30 Hz: frames in 8 s");
	t_agree(_net.nodes, 2, "different screens");
	_net.close();
}

function t_leave()
{
	var _net = t_make(2, { lag: 50, loss: 0.05 }, {}), _a = _net.nodes[0], _b = _net.nodes[1];
	_net.run(200);
	rollnet_leave(_b.session); _b.on = false;
	t_is(rollnet_state(_b.session), RollnetState.Ended, "B is out"); t_ok(!rollnet_advance(_b.session, 0), "and plays no more");
	_net.run(100);
	var _e = t_event(_a, RollnetEvent.PlayerLeft);
	if (t_ok(_e != undefined, "A hears it")) { t_is(_e.player, 1, "who"); t_is(_e.reason, RollnetReason.Left, "why"); }
	t_is(rollnet_state(_a.session), RollnetState.Running, "A may go on"); t_ok(!rollnet_player_present(_a.session, 1) && rollnet_player_present(_a.session, 0), "who is there");
	t_ok(rollnet_confirmed_frame(_a.session) >= 280, "all certain now: " + string(rollnet_confirmed_frame(_a.session)));
	t_is(_a.inputs[280][1], 0, "blank input"); t_agree([_a], 2, "after leaving");
	_net.close();
}

/// A says that C is out: B follows, C hears it
function t_remove()
{
	var _net = t_make(3, { lag: 40, jitter: 20, loss: 0.05 }, {}), _a = _net.nodes[0], _b = _net.nodes[1], _c = _net.nodes[2];
	_net.run(150);
	t_ok(!rollnet_remove_player(_a.session, 0) && !rollnet_remove_player(_a.session, 9), "not oneself, not nobody");
	t_ok(rollnet_remove_player(_a.session, 2), "out"); t_ok(!rollnet_remove_player(_a.session, 2), "only once");
	_net.run(150);
	t_is(t_events(_a, RollnetEvent.PlayerLeft), 1, "A knows"); t_is(t_events(_b, RollnetEvent.PlayerLeft), 1, "B knows"); t_is(rollnet_state(_c.session), RollnetState.Ended, "C is out");
	t_is(_a.session.__cut[2], _b.session.__cut[2], "the same last input");
	t_ok(t_agree([_a, _b], 3, "without C") > 250, "they go on");
	_net.close();
}

/// Three stay and must agree on the last input of the one that left, although each had heard another part of it
function t_leave_four()
{
	for (var _seed = 0; _seed < 6; _seed++)
	{
		var _net = new TNet(), _names = ["A", "B", "C", "D"];
		for (var i = 0; i < 4; i++) _net.add(_names[i], { players: t_players(4, i, _names), check_every: 5, timeout_ms: 600, interrupt_ms: 300, network: { lag: 30, jitter: 50, loss: 0.25, seed: _seed * 10 + i } }, new SparkGame(4, 99));
		_net.run(120);
		var _d = _net.nodes[3];
		if (_seed % 2 == 0) rollnet_leave(_d.session);
		_d.on = false;
		_net.run(200);
		var _three = [_net.nodes[0], _net.nodes[1], _net.nodes[2]], _f = t_agree(_three, 4, "try " + string(_seed));
		t_ok(_f > 180, "they go on: frame " + string(_f));
		t_is(_three[0].session.__cut[3], _three[1].session.__cut[3], "the same last input"); t_is(_three[0].session.__cut[3], _three[2].session.__cut[3], "for C too");
		_net.close();
	}
}

function t_timeout()
{
	var _net = t_make(2, { lag: 30 }, { timeout_ms: 1000, interrupt_ms: 300 }), _a = _net.nodes[0], _b = _net.nodes[1];
	_net.run(100);
	_net.blocked[$ "A>B"] = 1; _net.blocked[$ "B>A"] = 1;
	_net.run(30);
	t_is(t_events(_a, RollnetEvent.PeerInterrupted), 1, "interrupted"); t_is(t_events(_a, RollnetEvent.PlayerLeft), 0, "not gone yet");
	var _f = rollnet_frame(_a.session); _net.run(5); t_is(rollnet_frame(_a.session), _f, "stands still at the limit");
	struct_remove(_net.blocked, "A>B"); struct_remove(_net.blocked, "B>A");
	_net.run(40);
	t_is(t_events(_a, RollnetEvent.PeerResumed), 1, "resumed"); t_ok(rollnet_frame(_a.session) > _f + 20, "goes on"); t_agree(_net.nodes, 2, "after a short break");
	_net.blocked[$ "A>B"] = 1; _net.blocked[$ "B>A"] = 1;
	_net.run(90);
	var _e = t_event(_a, RollnetEvent.PlayerLeft);
	if (t_ok(_e != undefined, "gone")) t_is(_e.reason, RollnetReason.Timeout, "timeout");
	t_is(rollnet_state(_b.session), RollnetState.Running, "B thinks the same of A");
	_net.close();
}

/// Only the link between B and C breaks. One of them has to go, and the two that stay must agree
function t_one_link()
{
	var _net = t_make(3, { lag: 20, jitter: 10 }, { timeout_ms: 500, interrupt_ms: 200 });
	_net.run(100);
	_net.blocked[$ "B>C"] = 1; _net.blocked[$ "C>B"] = 1;
	_net.run(150);
	var _in = [];
	for (var i = 0; i < 3; i++) if (rollnet_state(_net.nodes[i].session) == RollnetState.Running) array_push(_in, _net.nodes[i]);
	t_is(array_length(_in), 2, "two stay");
	if (array_length(_in) == 2) { t_is(_in[0].name, "A", "A is one of them"); t_ok(t_agree(_in, 3, "the two") > 180, "they go on"); }
	for (var i = 1; i < 3; i++) if (rollnet_state(_net.nodes[i].session) == RollnetState.Ended) { var _e = t_event(_net.nodes[i], RollnetEvent.Ended); t_ok(_e != undefined && _e.reason == RollnetReason.Removed, "the third knows why"); }
	_net.close();
}

/// Nothing is called for 8 s (a dragged window, a breakpoint): the packets that wait are read first, nobody is thrown out by this side
function t_freeze()
{
	var _net = t_make(2, {}, { timeout_ms: 20000 }), _a = _net.nodes[0], _mail = [];
	_a.session.__timeout_ms = 3000;
	_net.run(60);
	repeat (480)
	{
		_net.now += 1000 / 60;
		rollnet_advance(_net.nodes[1].session, 0);
		for (var i = 0; i < array_length(_net.mail); i++) array_push(_mail, _net.mail[i]);
		_net.mail = [];
	}
	rollnet_advance(_a.session, 0);         // the game's Step comes before the packets
	_net.mail = _mail;
	_net.run(60);
	t_is(t_events(_a, RollnetEvent.PlayerLeft), 0, "nobody thrown out"); t_ok(t_agree(_net.nodes, 2, "after standing still") > 100, "goes on");
	_net.close();
}

function t_spectators()
{
	var _net = new TNet(), _bad = { lag: 40, jitter: 40, loss: 0.15 };
	_net.add("A", { players: [ROLLNET_LOCAL, "B"], check_every: 10, spectators: 4, network: _bad }, new SparkGame(2, 99));
	_net.add("B", { players: ["A", ROLLNET_LOCAL], check_every: 10, network: _bad }, new SparkGame(2, 99));
	var _s = _net.add("S", { players: 2, spectate: "A", check_every: 10, info: "Sam", network: _bad }, new SparkGame(2, 99));
	_net.run(400);
	var _e = t_event(_net.nodes[0], RollnetEvent.SpectatorJoined);
	if (t_ok(_e != undefined, "joined")) t_is(_e.info, "Sam", "name");
	t_is(rollnet_seed(_s.session), 12345, "seed"); t_ok(rollnet_frame(_s.session) > 340, "close behind: " + string(rollnet_frame(_s.session))); t_is(rollnet_stats(_s.session).rollbacks, 0, "a spectator never goes back");
	// one that comes late plays from the start, faster
	var _late = _net.add("L", { players: 2, spectate: "A", check_every: 10, network: _bad }, new SparkGame(2, 99));
	_net.run(150);
	t_ok(rollnet_frame(_late.session) > 480, "caught up: " + string(rollnet_frame(_late.session)));
	t_ok(t_agree(_net.nodes, 2, "with spectators") > 480, "far enough");
	rollnet_leave(_s.session); _s.on = false; _net.run(20);
	t_is(t_events(_net.nodes[0], RollnetEvent.SpectatorLeft), 1, "a spectator left"); t_is(t_events(_net.nodes[0], RollnetEvent.PlayerLeft), 0, "no player did");
	rollnet_leave(_net.nodes[0].session); _net.nodes[0].on = false; _net.run(20);
	t_is(rollnet_state(_late.session), RollnetState.Ended, "over when the watched one goes");
	_net.close();
}

function t_spectators_full()
{
	var _net = new TNet();
	_net.add("A", { players: [ROLLNET_LOCAL, "B"], spectators: 1 }, new SparkGame(2, 99));
	_net.add("B", { players: ["A", ROLLNET_LOCAL] }, new SparkGame(2, 99));
	_net.add("S", { players: 2, spectate: "A" }, new SparkGame(2, 99));
	_net.run(20);
	var _t = _net.add("T", { players: 2, spectate: "A" }, new SparkGame(2, 99)), _u = _net.add("U", { players: 2, spectate: "B" }, new SparkGame(2, 99));
	_net.run(30);
	var _e = t_event(_t, RollnetEvent.Ended);
	t_ok(_e != undefined && _e.reason == RollnetReason.Full, "the second one is told that it is full"); t_is(rollnet_state(_u.session), RollnetState.Connecting, "B takes none");
	_net.close();
}

function t_spectate_leave()
{
	var _net = new TNet(), _names = ["A", "B", "C"];
	for (var i = 0; i < 3; i++) _net.add(_names[i], { players: t_players(3, i, _names), check_every: 10, spectators: 2, network: { lag: 30, jitter: 30, loss: 0.2, seed: i } }, new SparkGame(3, 99));
	var _s = _net.add("S", { players: 3, spectate: "B", check_every: 10 }, new SparkGame(3, 99));
	_net.run(150);
	rollnet_leave(_net.nodes[2].session); _net.nodes[2].on = false;
	_net.run(200);
	t_is(t_events(_s, RollnetEvent.PlayerLeft), 1, "the spectator hears it");
	t_ok(t_agree([_net.nodes[0], _net.nodes[1], _s], 3, "with a spectator") > 250, "far enough");
	_net.close();
}

function t_desync()
{
	var _net = t_make(2, { lag: 30 }, {});
	_net.run(120);
	// the change must also be in the states that are already saved, or a rollback would undo it: a game that is really different
	_net.nodes[1].session.__fn_step = method(_net.nodes[1], function(_in, _f) { game.step(_in, session); if (_f == 125) game.players[0].px += 0.001; });
	_net.run(60);
	var _e = t_event(_net.nodes[0], RollnetEvent.Desync), _g = t_event(_net.nodes[1], RollnetEvent.Desync);
	if (t_ok(_e != undefined && _g != undefined, "both hear it")) { t_is(_e.frame, _g.frame, "the same frame"); t_is(_e.frame, 130, "the next check"); t_ok(_e.checksum_here == _g.checksum_there && _e.checksum_here != _e.checksum_there, "the checksums"); }
	_net.close();
}

function t_sync_game(_bug, _named)
{
	var _net = new TNet(), _game = new SparkGame(2, 99), _node = _net.add("A", { players: [ROLLNET_LOCAL, ROLLNET_LOCAL], sync_test: 5 }, _game);
	_game.bug = _bug;
	if (_named)
	{
		_node.session.__fn_save = method(_node, function(_b) { rollnet_write_value(_b, game.as_value()); });
		_node.session.__fn_load = method(_node, function(_b) { game.from_value(rollnet_read_value(_b)); });
	}
	_net.run(400);
	_net.close();
	return _node;
}
function t_sync_good()
{
	var _n = t_sync_game(0, false); t_is(_n.desyncs, 0, "nothing found by hand-written states"); t_ok(_n.played > 2300, "played " + string(_n.played) + " frames");
	_n = t_sync_game(0, true); t_is(_n.desyncs, 0, "nothing found by values");
}
function t_sync_forgotten()
{
	var _e = t_event(t_sync_game(1, true), RollnetEvent.SyncTestFailed);
	if (t_ok(_e != undefined, "found")) { t_ok(string_pos("players[0].", _e.text) == 1, "says where: " + _e.text); t_is(_e.frame, 39, "the first time"); }
	t_ok(t_event(t_sync_game(1, false), RollnetEvent.SyncTestFailed) != undefined, "found without names");
}
function t_sync_random()
{
	var _e = t_event(t_sync_game(2, true), RollnetEvent.SyncTestFailed);
	if (t_ok(_e != undefined, "found")) t_ok(string_pos("players[1].", _e.text) == 1, "says where: " + _e.text);
}

function t_versions()
{
	var _pairs = [[{ game_version: "1" }, { game_version: "2" }, RollnetReason.OtherVersion], [{ match_id: "x" }, { match_id: "y" }, RollnetReason.OtherMatch], [{ input: buffer_u8 }, { input: buffer_u16 }, RollnetReason.OtherVersion], [{ fps: 60 }, { fps: 30 }, RollnetReason.OtherVersion]];
	for (var i = 0; i < array_length(_pairs); i++)
	{
		var _net = new TNet(), _a = _pairs[i][0], _b = _pairs[i][1];
		_a.players = [ROLLNET_LOCAL, "B"]; _b.players = ["A", ROLLNET_LOCAL];
		_net.add("A", _a, new SparkGame(2, 99)); _net.add("B", _b, new SparkGame(2, 99));
		_net.run(60);
		for (var n = 0; n < 2; n++)
		{
			t_is(rollnet_state(_net.nodes[n].session), RollnetState.Connecting, "does not start");
			t_is(t_events(_net.nodes[n], RollnetEvent.Refused), 1, "said once");
			var _e = t_event(_net.nodes[n], RollnetEvent.Refused);
			if (_e != undefined) t_is(_e.reason, _pairs[i][2], "why");
		}
		_net.close();
	}
	// both think they are player 0
	var _both = new TNet();
	_both.add("A", { players: [ROLLNET_LOCAL, "B"] }, new SparkGame(2, 99)); _both.add("B", { players: [ROLLNET_LOCAL, "A"] }, new SparkGame(2, 99));
	_both.run(30);
	var _w = t_event(_both.nodes[0], RollnetEvent.Refused);
	t_ok(_w != undefined && _w.reason == RollnetReason.WrongPlayer, "two times player 0");
	_both.close();
}

function t_restart()
{
	var _net = t_make(2, {}, { timeout_ms: 1000 });
	_net.run(60);
	_net.nodes[1].name = "gone"; _net.nodes[1].on = false;
	var _new = _net.add("B", { players: ["A", ROLLNET_LOCAL], check_every: 10, timeout_ms: 1000 }, new SparkGame(2, 99));
	_net.run(20);
	var _e = t_event(_new, RollnetEvent.Ended);
	t_ok(_e != undefined && _e.reason == RollnetReason.AlreadyRunning, "a restarted game is told that the match runs already");
	_net.run(80);
	t_is(t_events(_net.nodes[0], RollnetEvent.PlayerLeft), 1, "and its old self times out");
	_net.close();
}

function t_anyone()
{
	var _net = new TNet();
	_net.add("A", { players: [ROLLNET_LOCAL, ROLLNET_ANYONE], check_every: 10, info: "host" }, new SparkGame(2, 99));
	_net.run(20);
	_net.add("Z", { players: ["A", ROLLNET_LOCAL], check_every: 10, info: "guest ñ" }, new SparkGame(2, 99));
	_net.add("Y", { players: ["A", ROLLNET_LOCAL] }, new SparkGame(2, 99));
	_net.run(120);
	t_is(rollnet_state(_net.nodes[0].session), RollnetState.Running, "the first one gets the place"); t_is(rollnet_state(_net.nodes[2].session), RollnetState.Connecting, "the second does not");
	t_is(rollnet_stats(_net.nodes[0].session, 1).info, "guest ñ", "its name");
	var _r = t_event(_net.nodes[0], RollnetEvent.Refused); t_ok(_r != undefined && _r.peer == "Y", "the host hears of it");
	t_agree([_net.nodes[0], _net.nodes[1]], 2, "anyone");
	_net.close();
}

/// Peers may be numbers (sockets, places in a room), 0 too
function t_number_peers()
{
	var _net = new TNet();
	for (var i = 0; i < 3; i++) _net.add(i, { players: t_players(3, i, [0, 1, 2]), check_every: 10, network: { lag: 20, loss: 0.1 } }, new SparkGame(3, 99));
	_net.run(120);
	t_ok(t_agree(_net.nodes, 3, "numbers") > 90, "far enough");
	_net.close();
}

function t_garbage()
{
	var _net = t_make(2, { lag: 20 }, {}), _a = _net.nodes[0].session, _r = rollnet_rng(3), _b = buffer_create(1500, buffer_fixed, 1), _took = 0;
	_net.run(60);
	// noise, from the other player's address
	repeat (600)
	{
		var _n = rollnet_rng_whole(_r, 0, 120);
		buffer_seek(_b, buffer_seek_start, 0);
		repeat (_n) buffer_write(_b, buffer_u8, rollnet_rng_whole(_r, 0, 255));
		if (rollnet_rng_next(_r) < 0.8) buffer_poke(_b, 0, buffer_u8, 183);
		if (rollnet_rng_next(_r) < 0.8) buffer_poke(_b, 1, buffer_u8, 16 + rollnet_rng_whole(_r, 0, 6));
		if (rollnet_receive(_a, "B", _b, _n)) _took++;
	}
	t_ok(_took > 200, "looked at them"); _net.run(60); t_agree(_net.nodes, 2, "after noise");
	// real packets, cut short: every length
	rollnet_simulate_network(_net.nodes[1].session, undefined);
	rollnet_advance(_net.nodes[1].session, 5);
	for (var i = 0; i < array_length(_net.mail); i++)
	{
		if (_net.mail[i][0] != "A") continue;
		for (var _n = 0; _n < _net.mail[i][3]; _n++)
		{
			var _short = buffer_create(max(1, _n), buffer_fixed, 1);
			if (_n > 0) buffer_copy(_net.mail[i][2], 0, _n, _short, 0);
			rollnet_receive(_a, "B", _short, _n);
			buffer_delete(_short);
		}
	}
	_net.run(60); t_agree(_net.nodes, 2, "after cut packets");
	t_ok(!rollnet_receive(_a, "B", -1, 50), "no buffer"); t_ok(!rollnet_receive(_a, undefined, _b, 0), "nothing");
	buffer_delete(_b); _net.close();
}

function t_once()
{
	// an effect in every frame: with rollnet_once it must run once per frame, although frames are played many times
	var _net = t_make(2, { lag: 60, jitter: 30 }, {}), _a = _net.nodes[0];
	_a.effects = 0; _a.again = 0;
	_a.beep = method(_a, function() { effects++; });
	_a.session.__fn_step = method(_a, function(_in, _f) { inputs[_f] = _in; if (rollnet_is_replaying(session)) again++; rollnet_once(session, "beep", beep); game.step(_in, session); });
	_net.run(300);
	t_is(_a.effects, rollnet_frame(_a.session), "once for each frame"); t_ok(_a.again > 20, "with " + string(_a.again) + " replayed frames"); t_ok(!rollnet_once(_a.session, "x", function() {}), "not outside of step");
	t_agree(_net.nodes, 2, "effects");
	_net.close();
}

function t_order()
{
	var _net = t_make(2, {}, {}), _a = _net.nodes[0];
	// leaving, advancing and destroying from inside the game's own functions
	_a.session.__fn_step = method(_a, function(_in, _f) { inputs[_f] = _in; rollnet_advance(session, 0); if (_f == 50) rollnet_leave(session); game.step(_in, session); });
	_net.run(80);
	t_is(rollnet_state(_a.session), RollnetState.Ended, "left from inside step"); t_is(rollnet_frame(_a.session), 51, "no frame after it"); t_is(t_events(_net.nodes[1], RollnetEvent.PlayerLeft), 1, "the other knows");
	_net.nodes[1].session.__fn_step = method(_net.nodes[1], function() { rollnet_destroy(session); });
	_net.run(3);
	t_ok(!rollnet_receive(_net.nodes[1].session, "A", -1, 5), "a packet after the end"); rollnet_poll(_a.session); rollnet_leave(_a.session); rollnet_simulate_network(_net.nodes[1].session, undefined);
	t_is(rollnet_update(_net.nodes[1].session, function() { return 0; }), 0, "update after the end");
	_net.close();
}

function t_time(_n, _f) { var _t = get_timer(); repeat (_n) _f(); return (get_timer() - _t) / _n; }
/// Is saving and loading quick enough? Times for the demo's state and for a big one
function t_speed()
{
	var _b = buffer_create(1024, buffer_grow, 1), _n = 400;
	global.t_game = new SparkGame(2, 99); global.t_buf = _b;
	var _step = t_time(_n, function() { global.t_game.step([5, 10]); });
	var _save = t_time(_n, function() { buffer_seek(global.t_buf, buffer_seek_start, 0); global.t_game.save(global.t_buf); }), _size = buffer_tell(_b);
	var _load = t_time(_n, function() { buffer_seek(global.t_buf, buffer_seek_start, 0); global.t_game.load(global.t_buf); });
	var _sum = t_time(_n, function() { rollnet_checksum(global.t_buf, 200); });
	t_log("     demo state, " + string(_size) + " bytes: step " + string(_step) + " us, save " + string(_save) + " us, load " + string(_load) + " us, checksum " + string(_sum) + " us");
	// 200 things with 10 numbers each
	global.t_things = [];
	for (var i = 0; i < 200; i++) array_push(global.t_things, { px: i, py: i * 2, vx: 0.5, vy: -0.5, hp: 3, kind: i % 4, timer: i, angle: 1.5, mode: 0, owner: 1 });
	global.t_fields = rollnet_fields(["px", "py", "vx", "vy", "hp", "kind", "timer", "angle", "mode", "owner"]);
	var _rows = [["by hand", t_hand_save, t_hand_load], ["fields", t_fields_save, t_fields_load], ["any value", t_value_save, t_value_load]];
	for (var i = 0; i < 3; i++)
	{
		buffer_seek(_b, buffer_seek_start, 0);
		var _w = t_time(20, _rows[i][1]), _bytes = buffer_tell(_b), _r = t_time(20, _rows[i][2]);
		t_log("     200 structs of 10 numbers, " + _rows[i][0] + ": " + string(_bytes) + " bytes, save " + string(_w) + " us, load " + string(_r) + " us");
	}
	t_is(global.t_things[7].py, 14, "still the same values");
	// a whole call, with rollbacks
	var _net = t_make(2, { lag: 80, jitter: 20 }, {});
	_net.run(120);
	var _t = get_timer(); _net.run(120); _t = (get_timer() - _t) / 240;
	t_log("     one rollnet_advance of the demo with a 180 ms ping, rollbacks included: " + string(_t) + " us");
	_net.close(); buffer_delete(_b);
	t_is(_size, 160, "the state's size");
}
function t_hand_save()
{
	var _b = global.t_buf; buffer_seek(_b, buffer_seek_start, 0);
	for (var i = 0; i < 200; i++) { var _o = global.t_things[i]; buffer_write(_b, buffer_f64, _o.px); buffer_write(_b, buffer_f64, _o.py); buffer_write(_b, buffer_f64, _o.vx); buffer_write(_b, buffer_f64, _o.vy); buffer_write(_b, buffer_f64, _o.hp); buffer_write(_b, buffer_f64, _o.kind); buffer_write(_b, buffer_f64, _o.timer); buffer_write(_b, buffer_f64, _o.angle); buffer_write(_b, buffer_f64, _o.mode); buffer_write(_b, buffer_f64, _o.owner); }
}
function t_hand_load()
{
	var _b = global.t_buf; buffer_seek(_b, buffer_seek_start, 0);
	for (var i = 0; i < 200; i++) { var _o = global.t_things[i]; _o.px = buffer_read(_b, buffer_f64); _o.py = buffer_read(_b, buffer_f64); _o.vx = buffer_read(_b, buffer_f64); _o.vy = buffer_read(_b, buffer_f64); _o.hp = buffer_read(_b, buffer_f64); _o.kind = buffer_read(_b, buffer_f64); _o.timer = buffer_read(_b, buffer_f64); _o.angle = buffer_read(_b, buffer_f64); _o.mode = buffer_read(_b, buffer_f64); _o.owner = buffer_read(_b, buffer_f64); }
}
function t_fields_save() { buffer_seek(global.t_buf, buffer_seek_start, 0); for (var i = 0; i < 200; i++) rollnet_write_fields(global.t_buf, global.t_things[i], global.t_fields); }
function t_fields_load() { buffer_seek(global.t_buf, buffer_seek_start, 0); for (var i = 0; i < 200; i++) rollnet_read_fields(global.t_buf, global.t_things[i], global.t_fields); }
function t_value_save() { buffer_seek(global.t_buf, buffer_seek_start, 0); rollnet_write_value(global.t_buf, global.t_things); }
function t_value_load() { buffer_seek(global.t_buf, buffer_seek_start, 0); rollnet_read_value(global.t_buf, global.t_things); }

/// Two sessions with real sockets inside this program
function t_udp()
{
	if (os_browser != browser_not_a_browser) { t_is(rollnet_udp_open(27791), undefined, "no UDP in a browser"); return; }
	var _a = rollnet_udp_open(27791), _b = rollnet_udp_open();
	if (!t_ok(_a != undefined && _b != undefined, "two sockets")) return;
	t_is(rollnet_udp_address("127.0.0.1", 5), "127.0.0.1:5", "an address");
	global.T.udp = [_a, _b];
	global.t_nodes = [
		{ game: new SparkGame(2, 99), udp: _a, players: [ROLLNET_LOCAL, ROLLNET_ANYONE], session: undefined, sums: [], desyncs: 0 },
		{ game: new SparkGame(2, 99), udp: _b, players: ["127.0.0.1:27791", ROLLNET_LOCAL], session: undefined, sums: [], desyncs: 0 }
	];
	for (var i = 0; i < 2; i++)
	{
		var _n = global.t_nodes[i];
		_n.session = rollnet_create({
			players: _n.players, seed: 1, check_every: 10, network: { lag: 30, jitter: 20, loss: 0.1 }, send: rollnet_udp_sender(_n.udp),
			save: method(_n, function(_b) { game.save(_b); sums[game.tick] = rollnet_checksum(_b, buffer_tell(_b)); }), load: method(_n, function(_b) { game.load(_b); }), step: method(_n, function(_in) { game.step(_in); }),
			on_event: method(_n, function(_e) { if (_e.event == RollnetEvent.Desync) desyncs++; })
		});
		rollnet_udp_attach(_n.udp, _n.session);
	}
	global.T.wait_until = current_time + 15000;
	global.T.wait = function()
	{
		var _n = global.t_nodes;
		for (var i = 0; i < 2; i++) rollnet_advance(_n[i].session, _n[i].game.bot(i));
		global.t_udp_said = string(rollnet_stats(_n[0].session, 1)) + string(rollnet_stats(_n[1].session, 0));
		var _f = min(rollnet_confirmed_frame(_n[0].session), rollnet_confirmed_frame(_n[1].session));
		if (_f < 240) return false;
		t_is(_n[0].sums[_f], _n[1].sums[_f], "the same state at frame " + string(_f)); t_is(_n[0].desyncs + _n[1].desyncs, 0, "no desync");
		var _s = rollnet_stats(_n[0].session, 1);
		t_log("     real UDP: ping " + string(round(_s.ping)) + " ms, rollbacks " + string(_s.rollbacks) + ", " + string(round(_s.bytes_out / _s.packets_out)) + " bytes a packet");
		for (var i = 0; i < 2; i++) { rollnet_destroy(_n[i].session); rollnet_udp_close(_n[i].udp); }
		global.T.udp = undefined;
		return true;
	};
}
