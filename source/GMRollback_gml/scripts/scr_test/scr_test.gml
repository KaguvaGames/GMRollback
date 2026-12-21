// The self-test: its frame, and a made-up network. The tests themselves are in scr_test_cases. Most of them run several sessions inside
// this one program, with a made-up clock and network, so they are quick and every run does the same. The log ends with RESULT=PASS or
// RESULT=FAIL. For two real programs: scr_net_test.

function test_create()
{
	global.T = { passed: 0, failed: 0, lines: "", ended: false, index: -1, name: "", quit_at: 0, wait: undefined, wait_until: 0, udp: undefined, started: current_time, cases: test_cases() };
	// a mistake in a test must end the run with a log, not wait at an error box
	exception_unhandled_handler(function(_e)
	{
		t_log("CRASH in " + global.T.name + ": " + t_text_of(_e));
		global.T.failed++;
		t_end();
		return 0;
	});
	t_log("GMRollback " + ROLLNET_VERSION + ", runtime " + GM_runtime_version + (code_is_compiled() ? " YYC" : " VM") + ", os " + string(os_type) + (os_browser != browser_not_a_browser ? " browser" : ""));
}

function t_text_of(_e) { return is_struct(_e) ? string(_e[$ "longMessage"] ?? _e[$ "message"] ?? _e) : string(_e); }

function test_step()
{
	var _T = global.T;
	if (_T.ended) { if (current_time > _T.quit_at && os_browser == browser_not_a_browser) game_end(_T.failed > 0 ? 1 : 0); return; }
	if (_T.wait != undefined)
	{
		var _done = false;
		if (current_time > _T.wait_until) { t_ok(false, "took too long" + (variable_global_exists("t_udp_said") ? ": " + global.t_udp_said : "")); _done = true; }
		else _done = _T.wait();
		if (_done) _T.wait = undefined;
		return;
	}
	_T.index++;
	if (_T.index >= array_length(_T.cases)) { t_end(); return; }
	_T.name = _T.cases[_T.index][0];
	var _f = _T.cases[_T.index][1], _before = _T.failed, _t = get_timer();
	try { _f(); } catch (_e) { t_ok(false, "exception: " + t_text_of(_e)); }
	t_log((_T.failed == _before ? "ok   " : "FAILED ") + _T.name + " (" + string(round((get_timer() - _t) / 1000)) + " ms)");
}

function test_async() { if (global.T.udp != undefined) { rollnet_udp_async(global.T.udp[0]); rollnet_udp_async(global.T.udp[1]); } }

function test_draw()
{
	var _T = global.T;
	ui_begin(#10202E);
	ui_text(20, 20, "GMRollback self-test: " + _T.name, 24, c_white);
	ui_text(20, 60, string(_T.passed) + " right, " + string(_T.failed) + " wrong" + (_T.ended ? ". Finished" : ""), 24, _T.failed > 0 ? #FF8A80 : #A5E6C8);
	var _lines = string_split(_T.lines, "\n"), _y = 110;
	for (var i = max(0, array_length(_lines) - 22); i < array_length(_lines); i++) { ui_text(20, _y, _lines[i], 16, #C8D3DF, display_get_gui_width() - 40, fa_left, 1); _y += 22; }
}

function t_end()
{
	var _T = global.T;
	if (_T.ended) return;
	_T.ended = true;
	_T.quit_at = current_time + 1500;
	t_log("took " + string((current_time - _T.started) / 1000) + " s");
	t_log("done pass=" + string(_T.passed) + " fail=" + string(_T.failed));
	t_log("RESULT=" + (_T.failed == 0 ? "PASS" : "FAIL"));
	t_file("gmrollback_autotest_log.txt", _T.lines);
}

function t_file(_name, _text)
{
	if (os_browser != browser_not_a_browser) return;
	var _f = file_text_open_write(_name);
	file_text_write_string(_f, _text);
	file_text_close(_f);
}

function t_log(_text) { show_debug_message("[GMRollback autotest] " + _text); global.T.lines += _text + "\n"; }
function t_ok(_ok, _text)
{
	var _T = global.T;
	if (_ok) _T.passed++;
	else { _T.failed++; t_log("FAIL " + _T.name + ": " + _text); }
	return _ok;
}
function t_is(_a, _b, _text) { return t_ok(is_undefined(_a) == is_undefined(_b) && is_string(_a) == is_string(_b) && _a == _b, _text + ": " + string(_a) + " instead of " + string(_b)); }
function t_near(_a, _b, _off, _text) { return t_ok(abs(_a - _b) * 1000000 <= _off * 1000000 + 0.0001, _text + ": " + string_format(_a, 1, 14) + " instead of " + string_format(_b, 1, 14)); }
/// Must throw a text of ours
function t_throws(_f, _part, _text)
{
	try { _f(); }
	catch (_e) { var _said = is_string(_e) ? _e : t_text_of(_e); return t_ok(string_pos("rollnet:", _said) > 0 && string_pos(_part, _said) > 0, _text + ": said " + _said); }
	return t_ok(false, _text + ": nothing thrown");
}

/// Devices in one program: each has a session and its own copy of the game. A packet waits for the next tick, or in the session's own
/// simulated network.
function TNet() constructor
{
	static add = function(_name, _options, _game)
	{
		var _net = self;     // inside { } `self` is the new struct
		var _node = { name: _name, net: _net, game: _game, session: undefined, events: [], inputs: [], sums: [], keys: 0, rng: rollnet_rng(array_length(nodes) * 77 + 5), on: true, desyncs: 0, played: 0, sent_big: 0 };
		_options.save = method(_node, function(_b) { game.save(_b); sums[game.tick] = rollnet_checksum(_b, buffer_tell(_b)); });
		_options.load = method(_node, function(_b) { game.load(_b); });
		_options.step = method(_node, function(_in, _f) { played++; inputs[_f] = _in; game.step(_in, session); });
		_options.send = method(_node, function(_peer, _b, _size)
		{
			sent_big = max(sent_big, _size);
			if (struct_exists(net.blocked, string(name) + ">" + string(_peer))) return;
			var _copy = buffer_create(_size, buffer_fixed, 1);
			buffer_copy(_b, 0, _size, _copy, 0);
			array_push(net.mail, [_peer, name, _copy, _size]);
		});
		_options.on_event = method(_node, function(_e) { array_push(events, _e); if (_e.event == RollnetEvent.Desync || _e.event == RollnetEvent.SyncTestFailed) desyncs++; });
		_options.clock = method(self, function() { return now; });
		if (!struct_exists(_options, "seed")) _options.seed = 12345;
		_node.session = rollnet_create(_options);
		array_push(nodes, _node);
		return _node;
	}

	static deliver = function()
	{
		var _mail = mail;
		mail = [];
		for (var i = 0; i < array_length(_mail); i++)
		{
			for (var n = 0; n < array_length(nodes); n++)
				if (nodes[n].name == _mail[i][0]) rollnet_receive(nodes[n].session, _mail[i][1], _mail[i][2], _mail[i][3]);
			buffer_delete(_mail[i][2]);
		}
	}

	static random_keys = function(_node)
	{
		if (rollnet_rng_next(_node.rng) < 0.12) _node.keys = rollnet_rng_whole(_node.rng, 0, 31);
		return _node.keys;
	}

	/// One 60th of a second for everybody
	static tick = function(_ms = 1000 / 60)
	{
		now += _ms;
		deliver();
		for (var n = 0; n < array_length(nodes); n++)
		{
			var _node = nodes[n];
			if (!_node.on) continue;
			var _count = array_length(_node.session.__local);
			if (_count <= 1) rollnet_advance(_node.session, random_keys(_node));
			else { var _in = []; for (var k = 0; k < _count; k++) _in[k] = random_keys(_node); rollnet_advance(_node.session, _in); }
		}
	}
	static run = function(_ticks) { repeat (_ticks) tick(); }

	static close = function()
	{
		for (var n = 0; n < array_length(nodes); n++) rollnet_destroy(nodes[n].session);
		deliver();
	}

	now = 1000;
	nodes = [];
	mail = [];
	blocked = {};       // "from>to": nothing gets through
}

function t_players(_n, _me, _names) { var _p = []; for (var i = 0; i < _n; i++) _p[i] = i == _me ? ROLLNET_LOCAL : _names[i]; return _p; }

/// Counts a node's events of a kind
function t_events(_node, _kind) { var _n = 0; for (var i = 0; i < array_length(_node.events); i++) if (_node.events[i].event == _kind) _n++; return _n; }
function t_event(_node, _kind) { for (var i = 0; i < array_length(_node.events); i++) if (_node.events[i].event == _kind) return _node.events[i]; return undefined; }

function t_make(_n, _network, _more)
{
	var _net = new TNet(), _names = ["A", "B", "C", "D"], _keys = struct_get_names(_more);
	for (var i = 0; i < _n; i++)
	{
		var _o = { players: t_players(_n, i, _names), input: buffer_u8, check_every: 10 };
		for (var k = 0; k < array_length(_keys); k++) _o[$ _keys[k]] = _more[$ _keys[k]];
		if (struct_names_count(_network) > 0) _o.network = { lag: _network[$ "lag"] ?? 0, jitter: _network[$ "jitter"] ?? 0, loss: _network[$ "loss"] ?? 0, duplicate: _network[$ "duplicate"] ?? 0, seed: 100 + i };
		_net.add(_names[i], _o, new SparkGame(_n, 99));
	}
	return _net;
}

/// All the given devices must have played the same, and the same as a game that is played once with the final inputs.
/// Returns the last frame they are all sure of.
function t_agree(_nodes, _count, _text)
{
	var _f = 1000000000, i, k;
	for (i = 0; i < array_length(_nodes); i++) _f = min(_f, rollnet_confirmed_frame(_nodes[i].session));
	for (i = 0; i < array_length(_nodes); i++) if (_nodes[i].session.__spectating) _f -= _f % 10;        // a spectator only saves for the checksums
	if (!t_ok(_f > 10, _text + ": they got to frame " + string(_f))) return _f;
	var _plain = new SparkGame(_count, 99), _b = buffer_create(512, buffer_grow, 1), _who = _nodes[0], _wrong = -1, _s = _who.session;
	// a session that only answers who was there at a frame
	var _stub = { gone: _s.__gone, cut: _s.__cut, f: 0, __present: function(_p) { return !gone[_p] || f <= cut[_p]; }, __once: function() { return false; } };
	for (k = 0; k < _f; k++)
	{
		var _in = _who.inputs[k];
		for (i = 1; i < array_length(_nodes); i++) for (var p = 0; p < _count; p++) if (_nodes[i].inputs[k][p] != _in[p] && _wrong < 0) _wrong = k;
		_stub.f = k;
		_plain.step(_in, _stub);
	}
	t_ok(_wrong < 0, _text + ": the inputs are the same everywhere (not at frame " + string(_wrong) + ")");
	_plain.save(_b);
	var _sum = rollnet_checksum(_b, buffer_tell(_b));
	buffer_delete(_b);
	for (i = 0; i < array_length(_nodes); i++) t_is(_nodes[i].sums[_f], _sum, _text + ": state of " + string(_nodes[i].name) + " at frame " + string(_f));
	for (i = 0; i < array_length(_nodes); i++) t_is(_nodes[i].desyncs, 0, _text + ": no desync at " + string(_nodes[i].name));
	global.t_last_sum = _sum;
	return _f;
}

/// A whole match on a network, then the usual checks
function t_match(_name, _n, _ticks, _network, _more)
{
	var _net = t_make(_n, _network, _more);
	_net.run(_ticks);
	var _f = t_agree(_net.nodes, _n, _name), _s = rollnet_stats(_net.nodes[0].session, 1), i;
	t_log("     " + _name + ": frame " + string(_f) + " of " + string(_ticks) + ", ping " + string(round(_s.ping)) + " ms, loss " + string(round(_s.loss * 100)) + "%, rollbacks " + string(_s.rollbacks)
		+ " (deepest " + string(_s.deepest_rollback) + "), replayed " + string(_s.replayed_frames) + ", stalls " + string(_s.stalls) + ", waits " + string(_s.waits) + ", biggest packet " + string(_net.nodes[0].sent_big) + ", sum " + string(global.t_last_sum));
	for (i = 0; i < _n; i++)
	{
		t_is(t_events(_net.nodes[i], RollnetEvent.Started), 1, "started once");
		t_is(t_events(_net.nodes[i], RollnetEvent.PeerConnected), _n - 1, "connected to all others");
		t_is(rollnet_seed(_net.nodes[i].session), 12345, "the seed is shared");
		t_ok(rollnet_stats(_net.nodes[i].session).deepest_rollback <= (_more[$ "max_prediction"] ?? 8), "never back further than max_prediction");
	}
	_s.reached = _f;
	_net.close();
	return _s;
}
