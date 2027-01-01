// The demo: "Spin island" on two devices (scr_island), "Robot boxing" on two screens with and without rollback (scr_boxing), and "Spark Keeper" (scr_game) on one screen, against yourself with a bad network, in the sync test, and online.
//
// A match here is a struct { game, session, udp, relay, ... } made by demo_match. Look at that function first: it is all a game has to do.

#macro DEMO_PORT 7788
#macro DEMO_COLORS [ #FFB347, #5BC8FF, #FF7FA8, #9BE27A ]

function demo_create()
{
	global.D = { page: "menu", matches: [], lines: [], lag: 60, jitter: 20, loss: 0.05, bug: 0, dialog: -1, dialog_for: "", address: "", taps: [], sounds: 0, flash: 0, shots: -1, stick: undefined, lab: undefined, rollback: true, film: undefined };
	randomise();
	var _film = os_browser == browser_not_a_browser ? environment_get_variable("GMROLLBACK_SHOW") : "";
	if (_film == "1") { global.D.film = new BoxingFilm(); return; }
	if (_film != "") { global.D.film = new IslandFilm(_film); return; }
	if (ui_has_switch("shots") || game_setting("shots") == "1") global.D.shots = 0;
	if (game_setting("page") != "") demo_open(game_setting("page"));
}

/// One player's side of a match.
/// @param {array} players   as for rollnet_create
/// @param {function} send   a transport's sender (undefined when everybody plays here)
/// @param {struct} [more]   other options
function demo_match(_players, _send, _more = {})
{
	var _m = { game: new SparkGame(array_length(_players), 1), session: undefined, udp: undefined, relay: undefined, desyncs: 0, bots: [], started: false };
	_m.options = {
		players: _players, send: _send, input: buffer_u8, input_delay: 2, max_prediction: 8, game_version: "spark 1",
		save: method(_m, function(_buffer) { game.save(_buffer); }),
		load: method(_m, function(_buffer) { game.load(_buffer); }),
		step: method(_m, function(_inputs) { game.step(_inputs, session); }),
		on_event: method(_m, function(_event) { demo_event(self, _event); })
	};
	var _names = struct_get_names(_more);
	for (var i = 0; i < array_length(_names); i++) _m.options[$ _names[i]] = _more[$ _names[i]];
	_m.session = rollnet_create(_m.options);
	array_push(global.D.matches, _m);
	return _m;
}

function demo_event(_m, _e)
{
	var _who = "Player " + string((_e[$ "player"] ?? 0) + 1);
	switch (_e.event)
	{
		case RollnetEvent.Started:
			_m.started = true;
			var _bug = _m.game.bug;
			_m.game = new SparkGame(_m.game.count, _e.seed);        // the same seed for everybody: the same game
			_m.game.bug = _bug;
			demo_say("The match starts");
			break;
		case RollnetEvent.PeerConnected: demo_say(_who + " is here"); break;
		case RollnetEvent.PeerInterrupted: demo_say(_who + " is not answering..."); break;
		case RollnetEvent.PeerResumed: demo_say(_who + " is back"); break;
		case RollnetEvent.PlayerLeft: demo_say(_who + (_e.reason == RollnetReason.Left ? " left" : " lost the connection")); break;
		case RollnetEvent.Desync: _m.desyncs++; if (_m.desyncs == 1) demo_say("The games are different since frame " + string(_e.frame)); break;
		case RollnetEvent.SyncTestFailed: _m.desyncs++; if (_m.desyncs == 1) demo_say("Frame " + string(_e.frame) + " came out differently: " + _e.text); break;
		case RollnetEvent.Refused: demo_say("Somebody with another version or match tried to join"); break;
		case RollnetEvent.Ended: demo_say("The match is over for this device"); break;
	}
}

function demo_say(_text) { array_push(global.D.lines, _text); if (array_length(global.D.lines) > 5) array_delete(global.D.lines, 0, 1); }

function demo_open(_page)
{
	var _D = global.D;
	demo_close();
	_D.page = _page;
	_D.lines = [];
	switch (_page)
	{
		case "boxing": boxing_open(); break;
		case "island": island_open(); break;
		case "one": demo_match([ROLLNET_LOCAL, ROLLNET_LOCAL], undefined, { input_delay: 0 }); break;
		case "lab":
			// two devices inside this program. Their packets go straight to the other session, through the simulated network
			var _left = demo_match([ROLLNET_LOCAL, "right"], function(_peer, _buffer, _size) { rollnet_receive(global.D.matches[1].session, "left", _buffer, _size); }, { check_every: 10 });
			var _right = demo_match(["left", ROLLNET_LOCAL], function(_peer, _buffer, _size) { rollnet_receive(global.D.matches[0].session, "right", _buffer, _size); }, { check_every: 10 });
			_right.bots = [1];
			if (_D.shots >= 0) _left.bots = [0];
			demo_network();
			break;
		case "test":
			var _t = demo_match([ROLLNET_LOCAL, ROLLNET_LOCAL], undefined, { input_delay: 0, sync_test: 7 });
			_t.game.bug = _D.bug;
			_t.bots = [0, 1];
			// states written as values: slower, but then a failure has a name
			_t.session.__fn_save = method(_t, function(_buffer) { rollnet_write_value(_buffer, game.as_value()); });
			_t.session.__fn_load = method(_t, function(_buffer) { game.from_value(rollnet_read_value(_buffer)); });
			break;
		case "host":
			var _udp = rollnet_udp_open(DEMO_PORT);
			if (_udp == undefined) { demo_say(os_browser != browser_not_a_browser ? "Browsers have no UDP: use the relay" : "Port " + string(DEMO_PORT) + " is taken"); break; }
			var _h = demo_match([ROLLNET_LOCAL, ROLLNET_ANYONE], rollnet_udp_sender(_udp));
			_h.udp = _udp;
			rollnet_udp_attach(_udp, _h.session);
			demo_say("Waiting for a player on UDP port " + string(DEMO_PORT));
			break;
		case "join":
			var _u = rollnet_udp_open();
			if (_u == undefined) { demo_say("Browsers have no UDP: use the relay"); break; }
			var _j = demo_match([rollnet_udp_address(_D.address, DEMO_PORT), ROLLNET_LOCAL], rollnet_udp_sender(_u));
			_j.udp = _u;
			rollnet_udp_attach(_u, _j.session);
			demo_say("Calling " + _D.address);
			break;
		case "relay":
			_D.relay = rollnet_relay_open(_D.address, 7790, "spark", 2, function(_place)
			{
				var _r = global.D.relay, _m = demo_match(rollnet_relay_players(_r), rollnet_relay_sender(_r));
				_m.relay = _r;
				rollnet_relay_attach(_r, _m.session);
			}, function() { demo_say("The relay is gone"); });
			demo_say("Waiting in the room at " + _D.address);
			break;
	}
}

function demo_close()
{
	var _D = global.D;
	for (var i = 0; i < array_length(_D.matches); i++)
	{
		rollnet_destroy(_D.matches[i].session);
		if (_D.matches[i].udp != undefined) rollnet_udp_close(_D.matches[i].udp);
	}
	if (_D[$ "relay"] != undefined) { rollnet_relay_close(_D.relay); _D.relay = undefined; }
	_D.matches = [];
	if (_D.lab != undefined) { _D.lab.destroy(); _D.lab = undefined; }
	island_close();
}

function demo_network()
{
	var _D = global.D;
	for (var i = 0; i < array_length(_D.matches); i++) rollnet_simulate_network(_D.matches[i].session, { lag: _D.lag, jitter: _D.jitter, loss: _D.loss });
}

/// The keys (or touches) of this device's _n-th player
function demo_keys(_n, _alone)
{
	var _k = 0;
	if (_n == 0)
	{
		if (keyboard_check(ord("A")) || (_alone && keyboard_check(vk_left))) _k += Key.Left;
		if (keyboard_check(ord("D")) || (_alone && keyboard_check(vk_right))) _k += Key.Right;
		if (keyboard_check(ord("W")) || (_alone && keyboard_check(vk_up))) _k += Key.Up;
		if (keyboard_check(ord("S")) || (_alone && keyboard_check(vk_down))) _k += Key.Down;
		if (keyboard_check(vk_space)) _k += Key.Dash;
		if (_k == 0 && _alone) _k = demo_touch();
	}
	else
	{
		if (keyboard_check(vk_left)) _k += Key.Left;
		if (keyboard_check(vk_right)) _k += Key.Right;
		if (keyboard_check(vk_up)) _k += Key.Up;
		if (keyboard_check(vk_down)) _k += Key.Down;
		if (keyboard_check(vk_enter) || keyboard_check(vk_control)) _k += Key.Dash;
	}
	return _k;
}

/// Touch: drag on the left half to move, touch the right half to dash
function demo_touch()
{
	var _k = 0, _D = global.D, _half = display_get_gui_width() / 2, _held = false;
	for (var i = 0; i < 4; i++)
	{
		if (!device_mouse_check_button(i, mb_left)) continue;
		var _x = device_mouse_x_to_gui(i), _y = device_mouse_y_to_gui(i);
		if (_x > _half) { _k += (_k & Key.Dash) ? 0 : Key.Dash; continue; }
		_held = true;
		if (_D.stick == undefined) _D.stick = [_x, _y];
		if (_x < _D.stick[0] - 14) _k += Key.Left;
		if (_x > _D.stick[0] + 14) _k += Key.Right;
		if (_y < _D.stick[1] - 14) _k += Key.Up;
		if (_y > _D.stick[1] + 14) _k += Key.Down;
		break;
	}
	if (!_held) _D.stick = undefined;
	return real(_k);
}

function demo_step()
{
	var _D = global.D;
	if (_D.film != undefined) return;
	if (_D.lab != undefined) { if (_D.page == "island") island_step(); else boxing_step(); }
	for (var i = 0; i < array_length(_D.matches); i++)
	{
		var _m = _D.matches[i];
		global.demo_match_now = _m;
		rollnet_update(_m.session, function()
		{
			var _m = global.demo_match_now, _local = _m.session.__local, _n = array_length(_local), _in = array_create(_n, 0);
			for (var i = 0; i < _n; i++) _in[i] = array_contains(_m.bots, _local[i]) ? _m.game.bot(_local[i]) : demo_keys(i, _n == 1);
			return _n == 1 ? _in[0] : _in;
		});
	}
	if (global.game_sounds != _D.sounds) { _D.sounds = global.game_sounds; _D.flash = 8; }
	if (_D.flash > 0) _D.flash--;
	if (keyboard_check_pressed(vk_escape)) { demo_close(); _D.page = "menu"; }
	if (_D.shots >= 0) demo_shots();
}

/// Presses its own buttons and saves pictures (the switch -shots)
function demo_shots()
{
	var _D = global.D;
	_D.shots++;
	if (_D.shots == 30) screen_save("gmrollback_shot_menu.png");
	if (_D.shots == 40) demo_open("lab");
	if (_D.shots == 900) screen_save("gmrollback_shot_lab.png");
	if (_D.shots == 902) demo_open("boxing");
	if (_D.shots == 1500) { screen_save("gmrollback_shot_boxing.png"); show_debug_message("boxing: pictures " + string(boxing_width()) + " wide"); }
	if (_D.shots == 1502) { _D.rollback = false; demo_open("boxing"); }
	if (_D.shots == 1800) screen_save("gmrollback_shot_boxing_off.png");
	if (_D.shots == 1810) { _D.bug = 1; demo_open("test"); }
	if (_D.shots == 2000) screen_save("gmrollback_shot_test.png");
	if (_D.shots == 2010) { _D.rollback = true; demo_open("island"); }
	if (_D.shots == 2500) screen_save("gmrollback_shot_island.png");
	if (_D.shots == 2510) { demo_close(); show_debug_message("shots done"); game_end(); }
}

function demo_async()
{
	var _D = global.D;
	for (var i = 0; i < array_length(_D.matches); i++) if (_D.matches[i].udp != undefined) rollnet_udp_async(_D.matches[i].udp);
	if (_D[$ "relay"] != undefined) rollnet_relay_async(_D.relay);
}

function demo_ask(_for, _question, _default) { global.D.dialog = get_string_async(_question, _default); global.D.dialog_for = _for; }
function demo_dialog()
{
	var _D = global.D;
	if (async_load[? "id"] != _D.dialog) return;
	_D.dialog = -1;
	var _text = string_trim(string(async_load[? "result"] ?? ""));
	if (!async_load[? "status"] || _text == "") return;
	_D.address = _text;
	demo_open(_D.dialog_for);
}

// ---------------------------------------------------------------------------------------------------------------- drawing

function game_draw(_g, _x, _y, _s, _me)
{
	var _colors = DEMO_COLORS;
	draw_set_color(#1B3346); draw_roundrect_ext(_x, _y, _x + GAME_W * _s, _y + GAME_H * _s, 18 * _s, 18 * _s, false);
	draw_set_color(#24445C); draw_circle(_x + GAME_W / 2 * _s, _y + GAME_H / 2 * _s, 62 * _s, true);
	for (var i = 0; i < array_length(_g.pillars); i++)
	{
		var _p = _g.pillars[i];
		draw_set_color(#0D1C28); draw_circle(_x + _p[0] * _s, _y + _p[1] * _s, _p[2] * _s, false);
		draw_set_color(#3A647F); draw_circle(_x + _p[0] * _s, _y + _p[1] * _s, _p[2] * _s, true);
	}
	for (var i = 0; i < _g.count; i++)
	{
		var _p = _g.players[i], _px = _x + _p.px * _s, _py = _y + _p.py * _s, _r = GAME_R * _s, _c = _colors[i];
		if (_p.hot > 0) { draw_set_alpha(0.3); draw_set_color(_c); draw_circle(_px - _p.vx * 3 * _s, _py - _p.vy * 3 * _s, _r, false); draw_circle(_px - _p.vx * 1.5 * _s, _py - _p.vy * 1.5 * _s, _r, false); draw_set_alpha(1); }
		draw_set_color(_p.stun > 0 ? merge_color(_c, c_gray, 0.6) : _c);
		draw_circle(_px, _py, _r, false);
		draw_set_color(#10202E);
		draw_circle(_px + _p.fx * _r * 0.45, _py + _p.fy * _r * 0.45, _r * 0.3, false);
		if (i == _me) { draw_set_color(c_white); draw_circle(_px, _py, _r + 4 * _s, true); }
		ui_text(_x + (20 + i * 150) * _s, _y + 8 * _s, string(_p.points), 30 * _s, _c);
		for (var k = 0; k < min(5, _p.rounds); k++) { draw_set_color(_c); draw_circle(_x + (74 + i * 150 + k * 12) * _s, _y + 28 * _s, 4 * _s, false); }
	}
	var _sx = _x + _g.spark_x * _s, _sy = _y + (_g.spark_y - (_g.holder >= 0 ? 24 : 0)) * _s, _w = (9 + 2 * dsin(_g.tick * 9)) * _s;
	draw_set_color(#FFF3B0);
	draw_triangle(_sx - _w, _sy, _sx + _w, _sy, _sx, _sy - _w * 1.6, false);
	draw_triangle(_sx - _w, _sy, _sx + _w, _sy, _sx, _sy + _w * 1.6, false);
	if (_g.winner >= 0) ui_text(_x + GAME_W / 2 * _s, _y + GAME_H * 0.36 * _s, "Player " + string(_g.winner + 1) + " keeps the spark!", 34 * _s, _colors[_g.winner], -1, fa_center);
	else if (_g.pause > 0) ui_text(_x + GAME_W / 2 * _s, _y + GAME_H * 0.22 * _s, "Ready...", 34 * _s, c_white, -1, fa_center);
}

function demo_draw()
{
	if (global.D.film != undefined) { global.D.film.draw(); return; }
	var _colors = DEMO_COLORS, _D = global.D, _ui = ui_begin(_D.flash > 0 ? #1A2E40 : #10202E), _u = _ui.u, _w = _ui.w, _h = _ui.h;
	if (_D.page == "menu") { demo_draw_menu(_ui); return; }

	if (ui_button(_u * 0.6, _u * 0.5, _u * 5, _u * 1.9, "Back", #35506A)) { demo_close(); _D.page = "menu"; return; }
	if (_D.page == "boxing") { boxing_draw(_ui); return; }
	if (_D.page == "island") { island_draw(_ui); return; }
	var _n = array_length(_D.matches), _top = _u * 3, _side = _w > _h;
	if (_D.page == "lab" && _n == 2)
	{
		var _s = _side ? min((_w - _u * 1.8) / 2 / GAME_W, (_h * 0.62) / GAME_H) : min((_w - _u * 1.2) / GAME_W, (_h * 0.3) / GAME_H);
		var _x2 = _side ? _w - _u * 0.6 - GAME_W * _s : _u * 0.6, _y2 = _side ? _top + _u * 1.3 : _top + _u * 2.6 + GAME_H * _s;
		ui_text(_u * 6.4, _u * 0.8, "Lag lab: two devices, one bad network", _u, c_white, _w - _u * 7, fa_left, 1);
		ui_text(_u * 0.6, _top, "Your device", _u * 0.85, _colors[0]);
		ui_text(_x2, _y2 - _u * 1.3, "The computer player's device", _u * 0.85, _colors[1]);
		game_draw(_D.matches[0].game, _u * 0.6, _top + _u * 1.3, _s, 0);
		game_draw(_D.matches[1].game, _x2, _y2, _s, 1);
		var _y = _y2 + GAME_H * _s + _u * 0.6, _bw = min(_u * 8, (_w - _u * 2.4) / 3);
		if (ui_button(_u * 0.6, _y, _bw, _u * 1.9, "Lag " + string(_D.lag) + " ms", #35506A)) { _D.lag = _D.lag >= 150 ? 0 : _D.lag + 30; demo_network(); }
		if (ui_button(_u * 1.2 + _bw, _y, _bw, _u * 1.9, "Jitter " + string(_D.jitter) + " ms", #35506A)) { _D.jitter = _D.jitter >= 80 ? 0 : _D.jitter + 20; demo_network(); }
		if (ui_button(_u * 1.8 + _bw * 2, _y, _bw, _u * 1.9, "Loss " + string(round(_D.loss * 100)) + "%", #35506A)) { _D.loss = _D.loss >= 0.3 ? 0 : _D.loss + 0.05; demo_network(); }
		var _st = rollnet_stats(_D.matches[0].session, 1);
		var _line = "Ping " + string(round(_st.ping)) + " ms   guessed frames " + string(_st.guessed) + "   rollbacks " + string(_st.rollbacks) + " (deepest " + string(_st.deepest_rollback) + ")   waits " + string(_st.waits) + "   stalls " + string(_st.stalls);
		_y += _u * 2.4 + ui_text(_u * 0.6, _y + _u * 2.3, _line, _u * 0.8, #C8D3DF, _w - _u * 1.2);
		ui_text(_u * 0.6, _y, _st.desyncs + _D.matches[1].desyncs == 0 ? "Checksums are the same on both, up to frame " + string(_st.confirmed) : "The games are different!", _u * 0.8, _st.desyncs == 0 ? #A5E6C8 : #FF8A80, _w - _u * 1.2);
		return;
	}
	var _size = min((_w - _u * 1.2) / GAME_W, (_h - _top - _u * 6.5) / GAME_H), _titles = { one: "Two players here", test: "Sync test: every frame is played 8 times", host: "Online: host", join: "Online: join", relay: "Online: relay" };
	ui_text(_u * 6.4, _u * 0.8, _titles[$ _D.page], _u, c_white, _w - _u * 7, fa_left, 1);
	var _below = _top;
	if (_n > 0)
	{
		var _m = _D.matches[0], _me = array_length(_m.session.__local) == 1 ? _m.session.__local[0] : -1;
		game_draw(_m.game, (_w - GAME_W * _size) / 2, _top, _size, _me);
		_below = _top + GAME_H * _size + _u * 0.5;
		if (_D.page == "test")
		{
			var _bugs = ["No mistake in the game", "Mistake: a value that isn't saved", "Mistake: random() in the game"];
			if (ui_button(_u * 0.6, _below, min(_u * 16, _w - _u * 1.2), _u * 1.9, _bugs[_D.bug], _D.bug == 0 ? #2E7D5B : #A04848)) { _D.bug = (_D.bug + 1) % 3; demo_open("test"); return; }
			_below += _u * 2.3;
			if (_m.desyncs == 0) ui_text(_u * 0.6, _below, "Every replay gave the same result, " + string(rollnet_frame(_m.session)) + " frames so far", _u * 0.8, #A5E6C8, _w - _u * 1.2);
		}
		else if (_D.page != "one" && _m.started)
		{
			var _q = rollnet_stats(_m.session, 1 - _me);
			ui_text(_u * 0.6, _below, "Ping " + string(round(_q.ping)) + " ms   loss " + string(round(_q.loss * 100)) + "%   rollbacks " + string(_q.rollbacks) + "   waits " + string(_q.waits), _u * 0.8, #C8D3DF);
			_below += _u * 1.3;
		}
		else if (_D.page == "one") { ui_text(_u * 0.6, _below, "Orange: W A S D and SPACE.   Blue: arrows and ENTER.", _u * 0.8, #C8D3DF, _w - _u * 1.2); return; }
	}
	for (var i = 0; i < array_length(_D.lines); i++) _below += ui_text(_u * 0.6, _below, _D.lines[i], _u * 0.8, #FFD79A, _w - _u * 1.2, fa_left, 2);
}

function demo_draw_menu(_ui)
{
	var _u = _ui.u, _w = _ui.w, _h = _ui.h, _bw = min(_w - _u * 2, _u * 22), _x = (_w - _bw) / 2, _y = _u * 1.2;
	ui_text(_w / 2, _y, "Spark Keeper", _u * 2.2, #FFF3B0, -1, fa_center);
	_y += _u * 3.2;
	_y += ui_text(_x, _y, "Carry the spark for points. Dash into the carrier to shake it loose. The demo of GMRollback.", _u * 0.9, #C8D3DF, _bw) + _u * 0.6;
	var _rows = [["island", "Spin island: two devices, one game", #1F8F55], ["boxing", "Robot boxing: rollback on and off", #C77B30], ["lab", "Lag lab: play with a bad network", #35506A], ["one", "Two players on this keyboard", #35506A], ["test", "Sync test: find mistakes", #35506A], ["host", "Online: host on this device", #2E6A8E], ["join", "Online: join an address", #2E6A8E], ["relay", "Online: through a relay (browsers too)", #2E6A8E]];
	var _bh = min(_u * 2.3, (_h - _y - _u * 2.5) / 8 - _u * 0.4);
	for (var i = 0; i < 8; i++)
	{
		if (ui_button(_x, _y, _bw, _bh, _rows[i][1], _rows[i][2]))
		{
			if (_rows[i][0] == "join") demo_ask("join", "The host's address (its IP):", "127.0.0.1");
			else if (_rows[i][0] == "relay") demo_ask("relay", "The relay's address:", "ws://127.0.0.1");
			else demo_open(_rows[i][0]);
			return;
		}
		_y += _bh + _u * 0.4;
	}
	ui_text(_x, _y, "Move: W A S D or arrows, dash: SPACE. On a phone: drag on the left, touch the right.", _u * 0.75, #8FA3B5, _bw);
}
