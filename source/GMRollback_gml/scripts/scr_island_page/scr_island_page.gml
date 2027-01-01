// The page "Spin island" of the demo, and the films of the demo without text.

#macro ISLE_BLUE [0.06, 0.34, 1.0]
#macro ISLE_ORANGE [1.0, 0.38, 0.04]
#macro ISLE_GREEN [0.05, 0.72, 0.22]
#macro ISLE_RED [0.95, 0.05, 0.05]

function island_open()
{
	var _D = global.D;
	_D.isle = _D[$ "isle"] ?? { balls: 40, close: false, picture: undefined };
	_D.isle.views = [new IslandView(), new IslandView()];
	_D.isle.picture = new IslandPicture();
	_D.isle.time = 0;
	_D.lab = new IslandLab([_D.rollback], { lag: _D.lag, jitter: _D.jitter, loss: _D.loss }, _D.isle.balls, 1 + irandom(1000));
}

function island_step()
{
	var _l = global.D.lab;
	if (!_l.human && island_keys() != 0) _l.human = true;
	_l.update(min(delta_time / 1000, 100));
	global.D.isle.time += delta_time / 1000000;
}

function island_draw(_ui)
{
	var _D = global.D, _I = _D.isle, _l = _D.lab, _u = _ui.u, _w = _ui.w, _h = _ui.h, _top = _u * 2.9, _n = _w > _h ? 5 : 3, _dh = _h - _top - _u * (_n == 5 ? 7.2 : 9.6);
	for (var _i = 0; _i < 2; _i++) _I.views[_i].look(_l.devices[_i].game);
	var _cam = _I.close ? { eye: [-8.6, 6.4, -11.5], look: [-8.6, 0.2, 0], lens: 48 } : { eye: [0, 13.5, -48], look: [0, 1.4, 0], lens: clamp(2 * darctan(0.325 / ((_w - _u * 1.2) / _dh)), 16, 50) };
	var _pw = min(1600, round(_w - _u * 1.2));
	_I.picture.draw(_pw, max(8, round(_pw * _dh / (_w - _u * 1.2))), _cam, [
		{ view: _I.views[0], x: -8.6, tint: ISLE_BLUE, part: 1, lamp: _l.cut ? 0 : 1.2 }, { view: _I.views[1], x: 8.6, tint: ISLE_ORANGE, part: 1, lamp: _l.cut ? 0 : 1.2 }],
		{ seconds: _I.time, sparks: island_sparks(_l, 0, -8.6, 8.6, _l.now) });
	draw_surface_stretched(_I.picture.canvas, _u * 0.6, _top, _w - _u * 1.2, _dh);
	ui_text(_u * 6.4, _u * 0.8, _l.human ? "Spin island: you are the blue robot on the left" : "Spin island: press a key to take over the blue robot", _u, c_white, _w - _u * 7, fa_left, 1);
	var _y = _top + _dh + _u * 0.5, _bw = (_w - _u * 1.2 - _u * 0.4 * (_n - 1)) / _n;
	var _place = method({ u: _u, y: _y, n: _n, bw: _bw }, function(_i, _text, _color) { return ui_button(u * 0.6 + (_i mod n) * (bw + u * 0.4), y + (_i div n) * u * 2.3, bw, u * 1.9, _text, _color); });
	var _again = false;
	if (_place(0, "Rollback: " + (_D.rollback ? "ON" : "OFF"), _D.rollback ? #1F8F55 : #A83A34)) { _D.rollback = !_D.rollback; _again = true; }
	if (_place(1, "Lag " + string(_D.lag) + " ms", #35506A)) { _D.lag = _D.lag >= 150 ? 0 : _D.lag + 30; _again = true; }
	if (_place(2, "Balls " + string(_I.balls), #35506A)) { _I.balls = _I.balls >= 120 ? 0 : _I.balls + 40; _again = true; }
	if (_place(3, _l.cut ? "Plug the cable in" : "Pull the cable out", _l.cut ? #A83A34 : #35506A)) _l.cut = !_l.cut;
	if (_place(4, _I.close ? "See both devices" : "See your island", #35506A)) _I.close = !_I.close;
	_y += _u * (_n == 5 ? 2.3 : 4.6);
	var _d = _l.devices[0], _st = rollnet_stats(_d.session, 2);
	_y += ui_text(_u * 0.6, _y, "Two devices, one game. Corrected guesses " + string(_st.rollbacks) + "   frozen " + boxing_seconds(_d.frozen) + (_d.desyncs == 0 ? "   both games are the same up to frame " + string(_st.confirmed) : "   the games are different!"), _u * 0.8, #C8D3DF, _w - _u * 1.2);
	ui_text(_u * 0.6, _y, "Move: W A S D or arrows. Jump over the bar: SPACE, or touch the right half. Push: F.", _u * 0.75, #8FA3B5, _w - _u * 1.2);
	if (_again) demo_open("island");
}

function island_close()
{
	var _I = global.D[$ "isle"];
	if (_I != undefined && _I.picture != undefined) { _I.picture.destroy(); _I.picture = undefined; }
}

// ---------------------------------------------------------------------------------------------------------------- films

/// GMROLLBACK_SHOW=<take>: every picture of a take as raw RGBA, 1920 x 1080, 60 a second, into the folder gmrollback_show of the save folder, and
/// what was measured while it ran in gmrollback_take.txt. No text, no numbers in the picture. Time is counted in pictures.
/// GMROLLBACK_STILLS=<second,second,...>: only these, as PNG. GMROLLBACK_FINE: how many times larger the pictures are drawn before they are made smaller
function island_takes()
{
	return {
		// the same game on the same connection: left without rollback, right with it
		race: { pairs: [false, true], balls: 0, seed: 5, ahead: 190, length: 10, network: { lag: 100, jitter: 40, loss: 0.1 }, draw: function(_f, _t)
		{
			var _k = 0.5 - 0.5 * cos(pi * clamp(_t / 10, 0, 1)), _cam = { eye: [lerp(-3.4, 3.4, _k), 4.3, -10.6], look: [0, 1.15, 0], lens: 52 };
			_f.half(0, [_f.isle(0, 0, ISLE_RED, 0.8)], _cam);
			_f.half(1, [_f.isle(2, 0, ISLE_GREEN, 0.8)], _cam);
		} },
		// two devices and the packets between them, four times slower
		packets: { pairs: [true], balls: 24, seed: 7, ahead: 300, length: 9, slow: 4, network: { lag: 100, jitter: 40, loss: 0.1 }, draw: function(_f, _t)
		{
			var _k = 0.5 - 0.5 * cos(pi * clamp(_t / 9, 0, 1));
			_f.both({ eye: [lerp(-11, 9, _k), lerp(8.2, 11.5, _k), -44], look: [lerp(-1.0, 0.4, _k), 2.5, 1], lens: lerp(21.5, 24, _k) });
		} },
		// 120 balls on both
		balls: { pairs: [true], balls: 120, seed: 3, ahead: 40, length: 10, network: { lag: 60, jitter: 20, loss: 0.05 }, draw: function(_f, _t)
		{
			var _k = 0.5 - 0.5 * cos(pi * clamp(_t / 10, 0, 1));
			var _cam = { eye: [lerp(-5.5, 5.5, _k), lerp(7.2, 5.0, _k), lerp(-9.8, -11.2, _k)], look: [0, 1.0, 0], lens: 54 };
			_f.half(0, [_f.isle(0, 0, ISLE_BLUE, 1)], _cam);
			_f.half(1, [_f.isle(1, 0, ISLE_ORANGE, 1)], _cam);
		} },
		// the cable is pulled out for a second and a half
		cable: { pairs: [true], balls: 40, seed: 9, ahead: 240, length: 9, network: { lag: 50, jitter: 10, loss: 0.02 }, draw: function(_f, _t)
		{
			_f.lab.cut = _t > 2.6 && _t < 4.6;
			var _k = 0.5 - 0.5 * cos(pi * clamp(_t / 9, 0, 1));
			_f.both({ eye: [lerp(9, -8, _k), lerp(9.5, 12, _k), -44], look: [0, 2.3, 0.5], lens: 23.5 });
		} },
		// one device close: the others' robots are guesses, and they look right
		arena: { pairs: [true], balls: 30, seed: 12, ahead: 1300, length: 10, network: { lag: 100, jitter: 40, loss: 0.1 }, draw: function(_f, _t)
		{
			var _a = -70 + 9.5 * _t;
			_f.whole([_f.isle(0, 0, ISLE_BLUE, 1)], { eye: [9.0 * dsin(_a), 3.1 + 1.3 * dsin(_t * 20), -9.0 * dcos(_a)], look: [0, 1.0, 0], lens: 50 });
		} },
		// Robot boxing: left without rollback, right with it
		boxing: { box: [false, true], length: 10, from: 11, draw: function(_f, _t) { _f.ring(0, 0, 0.5, 0); _f.ring(2, 0.5, 0.5, 0); } },
		// the end of the fight, with rollback, one picture
		knockout: { box: [true], length: 8, from: 4.6, draw: function(_f, _t) { _f.ring(0, 0, 1, 24 * cos(pi * _t / 8)); } }
	};
}

function IslandFilm(_name) constructor
{
	static WIDE = 1920;
	static HIGH = 1080;
	name = _name;
	take = struct_get(island_takes(), _name);
	if (take == undefined) { show_debug_message("film: no take " + _name); game_end(); return; }
	var _fine = environment_get_variable("GMROLLBACK_FINE"), _text = environment_get_variable("GMROLLBACK_STILLS");
	fine = _fine == "" ? 1.5 : real(_fine);
	stills = [];
	if (_text != "") { var _list = string_split(_text, ","); for (var _i = 0; _i < array_length(_list); _i++) array_push(stills, real(_list[_i])); }
	box = take[$ "box"];
	slow = take[$ "slow"] ?? 1;
	views = [];
	pictures = [new IslandPicture(), new IslandPicture()];
	frame = 0;
	part = 1;
	now = 0;
	total = round(take.length * 60);
	sheet = -1;
	bytes = buffer_create(WIDE * HIGH * 4, buffer_fixed, 1);
	if (directory_exists("gmrollback_show")) directory_destroy("gmrollback_show");
	directory_create("gmrollback_show");
	if (box == undefined)
	{
		lab = new IslandLab(take.pairs, take.network, take.balls, take.seed);
		for (var _i = 0; _i < array_length(lab.devices); _i++) array_push(views, new IslandView());
		repeat (take.ahead + 60) tick();
	}
	else
	{
		// the same fight as in the other film: a late knock-out that both could have won
		var _script = undefined, _best = 1000;
		for (var _i = 1; _i <= 120; _i++) { var _s = boxing_script(_i, 2400); if (_s.over >= 1100 && _s.over <= 1900 && _s.left < _best) { _best = _s.left; _script = _s; } }
		random_set_seed(5);
		lab = new BoxingLab(box, { lag: 100, jitter: 40, loss: 0.1 }, _script);
		repeat (max(1, _script.over - round(take.from * 60))) tick();
	}
	for (var _i = 0; _i < array_length(lab.devices); _i++) { lab.devices[_i].frozen = 0; if (box == undefined) lab.devices[_i].longest = 0; }
	falls = [];
	if (box == undefined) for (var _i = 0; _i < array_length(lab.devices); _i++) array_push(falls, fallen(_i));
	static fallen = function(_i) { var _n = 0; for (var _k = 0; _k < 4; _k++) _n += lab.devices[_i].game.who[_k].falls; return _n; };
	static tick = function()
	{
		lab.update(1000 / 60);
		for (var _i = 0; _i < array_length(lab.devices); _i++) if (box == undefined) views[_i].look(lab.devices[_i].game); else lab.devices[_i].view.follow(lab.devices[_i].game);
	};
	static isle = function(_i, _x, _tint, _lamp) { return { view: views[_i], x: _x, tint: _tint, part: part, lamp: _lamp }; };
	static put = function(_canvas, _x, _y, _w, _h)
	{
		surface_set_target(sheet);
		gpu_set_blendenable(false);
		gpu_set_tex_filter(true);
		draw_surface_stretched(_canvas, _x, _y, _w, _h);
		gpu_set_tex_filter(false);
		gpu_set_blendenable(true);
		surface_reset_target();
	};
	static whole = function(_isles, _cam, _sparks = []) { put(pictures[0].draw(round(WIDE * fine), round(HIGH * fine), _cam, _isles, { seconds: frame / 60 / slow, sparks: _sparks }), 0, 0, WIDE, HIGH); };
	static half = function(_side, _isles, _cam)
	{
		var _w = WIDE / 2 - 3;
		put(pictures[_side].draw(round(_w * fine), round(HIGH * fine), _cam, _isles, { seconds: frame / 60, sparks: [] }), _side * (_w + 6), 0, _w, HIGH);
	};
	static both = function(_cam)
	{
		var _lamp = lab.cut ? 0 : 1.2;
		whole([isle(0, -8.6, ISLE_BLUE, _lamp), isle(1, 8.6, ISLE_ORANGE, _lamp)], _cam, island_sparks(lab, 0, -8.6, 8.6, now));
	};
	static ring = function(_i, _x, _w, _turn)
	{
		var _d = lab.devices[_i], _pw = WIDE * _w - (_w < 1 ? 3 : 0);
		_d.view.turned = _turn;
		_d.view.close = _w < 1 ? 0.72 : 0.9;
		_d.view.draw(_d.game, -10000, 0, _pw, HIGH, round(_pw * fine), 6);
		put(_d.view.canvas, _x == 0 ? 0 : WIDE - _pw, 0, _pw, HIGH);
	};
	static draw = function()
	{
		draw_clear(c_black);
		if (take == undefined) return;
		var _until = get_timer() + 200000;
		while (get_timer() < _until)
		{
			if (frame >= total) { finish(); return; }
			if (frame % slow == 0) tick();
			part = slow == 1 ? 1 : (frame % slow + 1) / slow;
			now = lab.now - 1000 / 60 * (1 - part);
			var _want = array_length(stills) == 0;
			for (var _i = 0; _i < array_length(stills); _i++) if (round(stills[_i] * 60) == frame) _want = true;
			if (_want)
			{
				if (!surface_exists(sheet)) sheet = surface_create(WIDE, HIGH);
				surface_set_target(sheet); draw_clear(c_black); surface_reset_target();
				take.draw(self, frame / 60);
				var _n = string_replace_all(string_format(frame, 4, 0), " ", "0");
				if (array_length(stills) > 0) surface_save(sheet, "gmrollback_show/" + name + "_" + _n + ".png");
				else { buffer_get_surface(bytes, sheet, 0); buffer_save(bytes, "gmrollback_show/" + _n + ".raw"); }
				frame++;
				break;
			}
			else take_cable(frame / 60);
			frame++;
		}
		if (surface_exists(sheet)) draw_surface_stretched(sheet, 0, 0, display_get_gui_width(), display_get_gui_height());
	};
	/// Stills skip the drawing, where the take "cable" pulls the cable
	static take_cable = function(_t) { if (name == "cable") lab.cut = _t > 2.6 && _t < 4.6; };
	static finish = function()
	{
		var _f = file_text_open_write("gmrollback_take.txt");
		file_text_write_string(_f, "take " + name + ", " + string(total) + " pictures, shown " + string(slow) + " times slower\nlag " + string(lab.lag) + " ms each way + up to " + string(lab.jitter) + " ms, loss " + string(lab.loss * 100) + "%\n");
		for (var _i = 0; _i < array_length(lab.devices); _i++)
		{
			var _d = lab.devices[_i], _st = rollnet_stats(_d.session, box == undefined ? 2 - 2 * _d.me : 1 - _d.me), _line = "device " + string(_i) + (_d.rollback ? " with rollback" : " without") + ": input delay " + string(_st.input_delay) + " frames, frame " + string(rollnet_frame(_d.session)) + ", confirmed " + string(_st.confirmed) + ", rollbacks " + string(_st.rollbacks) + ", deepest " + string(_st.deepest_rollback) + ", desyncs " + string(_d.desyncs) + ", frozen in the film " + string(round(_d.frozen)) + " ms";
			if (box == undefined) _line += ", longest " + string(round(_d.longest)) + " ms, robots thrown in the film " + string(fallen(_i) - falls[_i]) + ", ping " + string(round(_st.ping)) + " ms";
			else _line += ", a press counts after " + string(round(_d.late)) + " ms";
			show_debug_message("film: " + _line);
			file_text_write_string(_f, _line + "\n");
		}
		file_text_close(_f);
		show_debug_message("film: " + name + " " + string(total) + " pictures");
		take = undefined;
		game_end();
	};
}
