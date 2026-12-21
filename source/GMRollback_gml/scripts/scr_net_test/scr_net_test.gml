// The test with two (or more) real programs, on one computer or on several. Each plays the demo's game with a computer player for a number
// of frames and writes down the checksum of the state at the last one: the line NET must be the same everywhere.
//
//   game "net=udp" "player=0" "port=7801" "frames=1800" "lag=40" "jitter=30" "loss=0.1"            (waits for the other)
//   game "net=udp" "player=1" "peer=192.0.2.10:7801" "frames=1800"
// "tag=x" goes into the name of the result file, for several matches at once: gmrollback_net_<tag><player>.txt
//   game "net=relay" "relay=ws://192.0.2.10" "port=7790" "room=test"                                 (in a browser: ?net=relay&relay=...)

/// A setting from the command line, the page's address, or an environment variable GMROLLBACK_<NAME>
function game_setting(_name, _default = "")
{
	for (var i = 0; i <= parameter_count(); i++)
	{
		var _p = string(parameter_string(i));
		if (string_char_at(_p, 1) == "?") _p = string_delete(_p, 1, 1);
		if (string_pos(_name + "=", _p) == 1) return string_delete(_p, 1, string_length(_name) + 1);
	}
	if (os_browser == browser_not_a_browser)
	{
		var _e = environment_get_variable("GMROLLBACK_" + string_upper(_name));
		if (is_string(_e) && _e != "") return _e;
	}
	return _default;
}
function game_setting_number(_name, _default)
{
	var _t = game_setting(_name, "");
	if (_t == "") return _default;
	try { return real(_t); } catch (_e) { return _default; }
}

function net_test_create()
{
	global.N = {
		kind: game_setting("net"), me: game_setting_number("player", 0), frames: game_setting_number("frames", 1800), game: undefined, session: undefined, udp: undefined, relay: undefined,
		sum: -1, desyncs: 0, ended: false, end_at: 0, quit_at: 0, until: current_time + 1000 * game_setting_number("seconds", 180), biggest: 0, effects: 0
	};
	var _N = global.N;
	if (_N.kind == "udp")
	{
		_N.udp = rollnet_udp_open(game_setting_number("port", 0));
		if (_N.udp == undefined) { net_test_end("no UDP port"); return; }
		var _peer = game_setting("peer", "");
		_N.players = _N.me == 0 ? [ROLLNET_LOCAL, _peer == "" ? ROLLNET_ANYONE : _peer] : [_peer, ROLLNET_LOCAL];
		net_test_session(rollnet_udp_sender(_N.udp));
		rollnet_udp_attach(_N.udp, _N.session);
	}
	else
	{
		_N.relay = rollnet_relay_open(game_setting("relay", "ws://127.0.0.1"), game_setting_number("port", 7790), game_setting("room", "test"), 2, function(_place)
		{
			var _N = global.N;
			_N.me = _place;
			_N.players = rollnet_relay_players(_N.relay);
			net_test_session(rollnet_relay_sender(_N.relay));
			rollnet_relay_attach(_N.relay, _N.session);
		}, function() { if (!global.N.ended) net_test_end("the relay is gone"); });
	}
}

function net_test_session(_send)
{
	var _N = global.N, _lag = game_setting_number("lag", 0), _jitter = game_setting_number("jitter", 0), _loss = game_setting_number("loss", 0);
	_N.game = new SparkGame(2, 1);
	_N.session = rollnet_create({
		players: _N.players, match_id: "net test", game_version: "1", check_every: 30, send: _send, input_delay: game_setting_number("delay", 2),
		network: (_lag + _jitter + _loss > 0) ? { lag: _lag, jitter: _jitter, loss: _loss, duplicate: _loss / 2 } : undefined,
		save: function(_b) { global.N.game.save(_b); if (global.N.game.tick == global.N.frames) global.N.sum = rollnet_checksum(_b, buffer_tell(_b)); },
		load: function(_b) { global.N.game.load(_b); },
		step: function(_in) { global.N.game.step(_in, global.N.session); },
		on_event: function(_e)
		{
			show_debug_message("[GMRollback net] event " + string(_e));
			if (_e.event == RollnetEvent.Started) global.N.game = new SparkGame(2, _e.seed);
			if (_e.event == RollnetEvent.Desync) global.N.desyncs++;
			if (_e.event == RollnetEvent.PlayerLeft && global.N.end_at == 0) net_test_end("the other left");
			if (_e.event == RollnetEvent.Ended) net_test_end("out");
		}
	});
}

function net_test_step()
{
	var _N = global.N;
	if (_N.ended) { if (current_time > _N.quit_at && os_browser == browser_not_a_browser) game_end(); return; }
	if (current_time > _N.until) { net_test_end("took too long"); return; }
	if (_N.session == undefined) return;
	rollnet_update(_N.session, function() { return global.N.game.bot(global.N.me); });
	// the last frame is certain: stay a little, so that the other gets our inputs too
	if (_N.end_at == 0 && rollnet_confirmed_frame(_N.session) >= _N.frames) _N.end_at = current_time + 2000;
	if (!_N.ended && _N.end_at > 0 && current_time > _N.end_at) net_test_end("");
}

function net_test_async()
{
	var _N = global.N;
	if (_N.udp != undefined) rollnet_udp_async(_N.udp);
	if (_N.relay != undefined) rollnet_relay_async(_N.relay);
}

function net_test_end(_problem)
{
	var _N = global.N, _text;
	if (_N.ended) return;
	_N.ended = true;
	_N.quit_at = current_time + 500;
	if (_N.session == undefined) _text = "RESULT=FAIL " + _problem;
	else
	{
		var _s = rollnet_stats(_N.session, 1 - _N.me), _g = _N.game;
		_text = "NET frame " + string(_N.frames) + " checksum " + string(_N.sum) + " desyncs " + string(_N.desyncs) + "\n"
			+ "player " + string(_N.me) + ": ping " + string(round(_s.ping)) + " ms, jitter " + string(round(_s.jitter)) + " ms, loss " + string(round(_s.loss * 100)) + "%, rollbacks " + string(_s.rollbacks) + " (deepest " + string(_s.deepest_rollback)
			+ "), replayed " + string(_s.replayed_frames) + ", stalls " + string(_s.stalls) + ", waits " + string(_s.waits) + ", ahead " + string(_s.ahead) + ", " + string(round(_s.bytes_out / max(1, _s.packets_out))) + " bytes a packet, points " + string(_g.players[0].points) + ":" + string(_g.players[1].points) + "\n"
			+ "RESULT=" + ((_problem == "" && _N.desyncs == 0 && _N.sum >= 0) ? "PASS" : "FAIL " + _problem);
		rollnet_destroy(_N.session);
	}
	_N.text = _text;
	var _lines = string_split(_text, "\n");
	for (var i = 0; i < array_length(_lines); i++) show_debug_message("[GMRollback net] " + _lines[i]);
	if (os_browser == browser_not_a_browser)
	{
		var _f = file_text_open_write("gmrollback_net_" + game_setting("tag") + string(_N.me) + ".txt");
		file_text_write_string(_f, _text);
		file_text_close(_f);
	}
	if (_N.udp != undefined) rollnet_udp_close(_N.udp);
	if (_N.relay != undefined) rollnet_relay_close(_N.relay);
}

function net_test_draw()
{
	var _N = global.N, _ui = ui_begin(#10202E);
	if (_N.game != undefined) game_draw(_N.game, 10, 50, min((_ui.w - 20) / GAME_W, (_ui.h - 60) / GAME_H), _N.me);
	ui_text(12, 10, _N.ended ? (_N[$ "text"] ?? "") : (_N.session == undefined ? "connecting" : "frame " + string(rollnet_frame(_N.session)) + " of " + string(_N.frames)), 20, c_white);
}
