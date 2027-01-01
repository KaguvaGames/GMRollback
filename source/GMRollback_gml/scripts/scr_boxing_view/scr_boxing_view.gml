// The picture of "Robot boxing" (the shader shd_boxing), its page in the demo, and the demo's film.

/// How a robot stands, from the game's state: four times four numbers for the shader. Only for the eyes: nothing here goes back into the game
function boxing_pose(_g, _i)
{
	var _b = _g.who[_i], _t = _b.t, _tick = _g.tick + _i * 17;
	var _bob = 0.02 * sin(_tick * 0.13);
	var _p = { lean: -0.10, x1: 0.46, y1: 1.36 + _bob, x2: 0.32, y2: 1.20 + _bob, hurt: 0, down: 0, charge: 0, head: 0, eyes: 0, low: 0.15 + _bob };
	if (_b.guard) { _p.x1 = 0.44; _p.y1 = 1.66; _p.x2 = 0.42; _p.y2 = 1.44; _p.low = 0.8; _p.lean = -0.18; }
	switch (_b.act)
	{
		case Box.Jab:
			var _o = _t <= 5 ? _t / 5 : 1 - clamp((_t - 8) / 8, 0, 1);
			_p.x1 = lerp(0.40, 1.22, _o); _p.y1 = lerp(1.36, 1.56, _o); _p.x2 = lerp(0.32, 0.12, _o); _p.lean = lerp(-0.10, -0.30, _o);
			break;
		case Box.Upper:
			if (_t < 14)
			{
				var _w = _t / 14;
				_p.x2 = lerp(0.32, -0.22, _w); _p.y2 = lerp(1.2, 0.82, _w); _p.low = lerp(0.1, 1.6, _w); _p.charge = _w; _p.lean = lerp(-0.1, -0.30, _w);
			}
			else
			{
				var _u = clamp((_t - 14) / 5, 0, 1), _r = clamp((_t - 26) / 12, 0, 1);
				_p.x2 = lerp(lerp(-0.22, 0.72, sin(_u * pi / 2)), 0.32, _r); _p.y2 = lerp(lerp(0.82, 2.05, _u), 1.2, _r);
				_p.low = lerp(1.6, 0, _u); _p.lean = lerp(lerp(-0.30, 0.22, _u), -0.1, _r); _p.charge = 1 - _r;
			}
			break;
		case Box.Hurt:
			var _k = 1 - clamp(_t / max(1, _b.pain), 0, 1);
			_p.lean = 0.42 * _k; _p.head = 0.55 * _k; _p.eyes = 1; _p.hurt = clamp(1 - _t / 7, 0, 1);
			_p.x1 = 0.32; _p.y1 = lerp(1.3, 0.95, _k); _p.x2 = 0.2; _p.y2 = lerp(1.2, 0.85, _k);
			break;
		case Box.Down:
			var _f = clamp(_t / 26, 0, 1);
			_p.down = _f * _f * (1 + 0.12 * sin(clamp((_t - 26) / 10, 0, 1) * pi)); _p.eyes = 1; _p.hurt = clamp(1 - _t / 7, 0, 1); _p.head = 0.3;
			_p.x1 = lerp(0.3, 0.55, _f); _p.y1 = lerp(1.1, 0.85, _f); _p.x2 = 0.25; _p.y2 = 0.9; _p.lean = 0;
			break;
		case Box.Glad:
			var _c = clamp((_t - 12) / 14, 0, 1);
			_p.eyes = _t > 12 ? 2 : 0; _p.lean = 0.05; _p.low = 0.5 * abs(sin(_t * 0.16)) * _c;
			_p.x1 = lerp(0.6, 0.16, _c); _p.y1 = lerp(1.6, 2.36, _c); _p.x2 = lerp(0.4, 0.08, _c); _p.y2 = lerp(1.5, 2.32, _c);
			break;
	}
	return [_b.px, _b.py, _p.lean, _g.faces(_i), _p.x1, _p.y1, _p.x2, _p.y2, 0, _p.hurt, min(_p.down, 1), _p.charge, _p.head, _p.eyes, _p.low, 0];
}

function BoxingView() constructor
{
	canvas = -1;
	tick = -1;
	now = [undefined, undefined];
	steps = [0, 0];
	middle = 0;
	far = 6.4;

	/// Follows the game softly: a corrected guess then slides into place within two or three frames instead of jumping
	static follow = function(_g)
	{
		if (_g.tick == tick) return;
		var _first = now[0] == undefined || abs(_g.tick - tick) > 30;
		tick = _g.tick;
		for (var _i = 0; _i < 2; _i++)
		{
			var _p = boxing_pose(_g, _i), _o = now[_i];
			if (!_first)
			{
				if (_g.who[_i].py <= 0 && _g.who[_i].act != Box.Down) steps[_i] = frac(steps[_i] + 1 + (_p[0] - _o[0]) * _p[3] * 0.8);
				if (abs(_p[0] - _o[0]) < 1.5) { _p[0] = lerp(_o[0], _p[0], 0.55); _p[1] = lerp(_o[1], _p[1], 0.65); }
				_p[2] = lerp(_o[2], _p[2], 0.6);
				for (var _k = 4; _k < 8; _k++) _p[_k] = lerp(_o[_k], _p[_k], 0.65);
				_p[12] = lerp(_o[12], _p[12], 0.6); _p[14] = lerp(_o[14], _p[14], 0.5);
			}
			_p[8] = steps[_i];
			now[_i] = _p;
		}
		var _m = (now[0][0] + now[1][0]) / 2, _f = clamp(4.5 + abs(now[0][0] - now[1][0]) * 0.75, 5.3, 8);
		middle = _first ? _m : lerp(middle, _m, 0.08);
		far = _first ? _f : lerp(far, _f, 0.05);
	}
	turned = 0;             // degrees the camera stands to the side
	close = 1;              // smaller: nearer
	/// _strips: drawn in parts, so that a large picture does not keep the graphics card busy for too long
	static draw = function(_g, _x, _y, _w, _h, _pixels, _strips = 1)
	{
		follow(_g);
		var _ph = max(8, round(_pixels * _h / _w));
		if (surface_exists(canvas) && (surface_get_width(canvas) != _pixels || surface_get_height(canvas) != _ph)) surface_free(canvas);
		if (!surface_exists(canvas)) canvas = surface_create(_pixels, _ph);
		var _set = function(_name, _p, _at) { shader_set_uniform_f(shader_get_uniform(shd_boxing, _name), _p[_at], _p[_at + 1], _p[_at + 2], _p[_at + 3]); };
		for (var _i = 0; _i < _strips; _i++)
		{
		var _a = _i / _strips, _b = (_i + 1) / _strips;
		surface_set_target(canvas);
		shader_set(shd_boxing);
		shader_set_uniform_f(shader_get_uniform(shd_boxing, "u_turn"), dsin(turned), dcos(turned));
		_set("u_view", [_w / _h, tick / 60, middle, far * clamp(1.75 / (_w / _h), 1, 1.6) * close], 0);
		_set("u_hit", [_g.hit_x, _g.hit_y, min(1, _g.hit_t / 20), _g.hit_t < 20 ? _g.hit_hard : 0], 0);
		_set("u_a_where", now[0], 0); _set("u_a_hands", now[0], 4); _set("u_a_state", now[0], 8); _set("u_a_head", now[0], 12);
		_set("u_b_where", now[1], 0); _set("u_b_hands", now[1], 4); _set("u_b_state", now[1], 8); _set("u_b_head", now[1], 12);
		gpu_set_blendenable(false);
		draw_primitive_begin_texture(pr_trianglestrip, -1);
		draw_vertex_texture(0, _ph * _a, 0, _a);
		draw_vertex_texture(_pixels, _ph * _a, 1, _a);
		draw_vertex_texture(0, _ph * _b, 0, _b);
		draw_vertex_texture(_pixels, _ph * _b, 1, _b);
		draw_primitive_end();
		gpu_set_blendenable(true);
		shader_reset();
		surface_reset_target();
		if (_strips > 1) surface_getpixel(canvas, 1, 1);
		}
		if (_x < -9000) return;             // only a measurement
		gpu_set_tex_filter(true);
		draw_surface_stretched(canvas, _x, _y, _w, _h);
		gpu_set_tex_filter(false);
	}
	static destroy = function() { if (surface_exists(canvas)) surface_free(canvas); canvas = -1; }
}

/// How wide the two pictures may be on this graphics card: measured once (reading a point makes the card finish)
function boxing_width()
{
	static best = 0;
	if (best > 0) return best;
	var _v = new BoxingView(), _g = new BoxingGame(), _sizes = [240, 320, 400, 480, 560, 640], _t0;
	_v.draw(_g, -10000, 0, 320, 200, 320);          // the first picture also makes the shader ready
	surface_getpixel(_v.canvas, 2, 2);
	_t0 = get_timer();
	repeat (4) _v.draw(_g, -10000, 0, 400, 250, 400);
	surface_getpixel(_v.canvas, 2, 2);
	var _ms = (get_timer() - _t0) / 4000;
	best = _sizes[0];
	for (var i = 1; i < array_length(_sizes); i++) if (2 * _ms * sqr(_sizes[i] / 400) < 13) best = _sizes[i];
	_v.destroy();
	return best;
}

/// One device: its picture, energy, buttons, and the numbers of its connection
function boxing_draw_device(_d, _x, _y, _w, _h, _pixels, _tag)
{
	var _g = _d.game, _s = _w / 620, _colors = [ #3E8BFF, #FF5A45 ], _wait = _d.waits();
	_d.view.draw(_g, _x, _y, _w, _h, _pixels);
	for (var i = 0; i < 2; i++)
	{
		var _bw = _w * 0.36, _bx = i == 0 ? _x + 14 * _s : _x + _w - 14 * _s - _bw, _by = _y + 14 * _s, _bh = 16 * _s, _e = _g.who[i].energy / 100;
		draw_set_alpha(0.6); draw_set_color(c_black); draw_roundrect_ext(_bx - 3 * _s, _by - 3 * _s, _bx + _bw + 3 * _s, _by + _bh + 3 * _s, 10 * _s, 10 * _s, false); draw_set_alpha(1);
		draw_set_color(_colors[i]);
		if (_e > 0.01) draw_rectangle(i == 0 ? _bx + _bw * (1 - _e) : _bx, _by, i == 0 ? _bx + _bw : _bx + _bw * _e, _by + _bh, false);
	}
	if (_wait)
	{
		draw_set_alpha(0.45); draw_set_color(c_black); draw_rectangle(_x, _y, _x + _w, _y + _h, false); draw_set_alpha(1);
		var _cx = _x + _w / 2, _cy = _y + _h * 0.40;
		for (var i = 0; i < 8; i++)
		{
			draw_set_alpha(0.25 + 0.75 * frac(i / 8 - _d.lab.now / 700 + 1000));
			draw_set_color(c_white);
			draw_circle(_cx + lengthdir_x(24 * _s, -i * 45), _cy + lengthdir_y(24 * _s, -i * 45), 5.5 * _s, false);
		}
		draw_set_alpha(1);
	}
	// this player's buttons
	var _names = ["JAB", "UPPERCUT"];
	for (var i = 0; i < 2; i++)
	{
		var _on = clamp(1 - (_d.lab.now - _d.lamp[i]) / 260, 0, 1), _r = 17 * _s, _bx = _x + 30 * _s + i * 78 * _s, _by = _y + _h - 46 * _s;
		if (_d.lamp[i] == 0) _on = 0;
		draw_set_color(#0D1420); draw_circle(_bx, _by, _r + 4 * _s, false);
		draw_set_color(merge_color(#39465C, i == 0 ? #FFE27A : #FF9C4A, _on)); draw_circle(_bx, _by, _r * (1 - 0.12 * _on), false);
		if (_tag != "") ui_text(_bx, _by + 20 * _s, _names[i], 13 * _s, c_white, -1, fa_center);
	}
	if (_tag != "")
	{
		var _tw = (string_width(_tag) / 40 * 19 + 20) * _s;
		draw_set_color(_d.rollback ? #1F8F55 : #A83A34);
		draw_roundrect_ext(_x + _w - _tw - 12 * _s, _y + _h - 44 * _s, _x + _w - 12 * _s, _y + _h - 12 * _s, 14 * _s, 14 * _s, false);
		ui_text(_x + _w - 12 * _s - _tw / 2, _y + _h - 41 * _s, _tag, 19 * _s, c_white, -1, fa_center);
	}
	draw_set_color(_d.rollback ? #2FBF76 : #D9534A);
	draw_rectangle(_x, _y, _x + _w, _y + _h, true);
}

function boxing_seconds(_ms) { return string_format(_ms / 1000, 1, 1) + " s"; }

/// A number in large letters with a line below it
function boxing_number(_x, _y, _w, _number, _text, _color)
{
	ui_text(_x + _w / 2, _y, _number, 40, _color, -1, fa_center);
	ui_text(_x + _w / 2, _y + 52, _text, 19, #C8D3DF, -1, fa_center);
}

// ---------------------------------------------------------------------------------------------------------------- the page

function boxing_open()
{
	var _D = global.D;
	_D.lab = new BoxingLab([_D.rollback], { lag: _D.lag, jitter: _D.jitter, loss: _D.loss });
}

function boxing_step()
{
	var _l = global.D.lab, _ms = min(delta_time / 1000, 100);
	if (!_l.human && boxing_keys() != 0) _l.human = true;
	_l.update(_ms);
}

function boxing_draw(_ui)
{
	var _D = global.D, _l = _D.lab, _u = _ui.u, _w = _ui.w, _h = _ui.h, _side = _w > _h, _top = _u * 2.9, _px = boxing_width();
	var _dw = _side ? (_w - _u * 1.8) / 2 : _w - _u * 1.2, _dh = _side ? min(_h - _top - _u * 7.6, _dw * 0.75) : min((_h - _top - _u * 11) / 2, _dw * 0.7);
	ui_text(_u * 6.4, _u * 0.8, _l.human ? "Robot boxing: you are blue" : "Robot boxing: press a key to take over the blue robot", _u, c_white, _w - _u * 7, fa_left, 1);
	boxing_draw_device(_l.devices[0], _u * 0.6, _top, _dw, _dh, _px, "Your device");
	boxing_draw_device(_l.devices[1], _side ? _u * 1.2 + _dw : _u * 0.6, _side ? _top : _top + _dh + _u * 0.5, _dw, _dh, _px, "The other device");
	var _y = _top + (_side ? _dh : _dh * 2 + _u * 0.5) + _u * 0.5, _n = _side ? 4 : 2, _bw = (_w - _u * 1.2 - _u * 0.6 * (_n - 1)) / _n;
	var _place = method({ u: _u, y: _y, n: _n, bw: _bw }, function(_i, _text, _color) { return ui_button(u * 0.6 + (_i mod n) * (bw + u * 0.6), y + (_i div n) * u * 2.3, bw, u * 1.9, _text, _color); });
	var _again = false;
	if (_place(0, "Rollback: " + (_D.rollback ? "ON" : "OFF"), _D.rollback ? #1F8F55 : #A83A34)) { _D.rollback = !_D.rollback; _again = true; }
	if (_place(1, "Lag " + string(_D.lag) + " ms", #35506A)) { _D.lag = _D.lag >= 150 ? 0 : _D.lag + 30; _again = true; }
	if (_place(2, "Jitter " + string(_D.jitter) + " ms", #35506A)) { _D.jitter = _D.jitter >= 80 ? 0 : _D.jitter + 20; _again = true; }
	if (_place(3, "Loss " + string(round(_D.loss * 100)) + "%", #35506A)) { _D.loss = _D.loss >= 0.3 ? 0 : _D.loss + 0.05; _again = true; }
	_y += (_side ? 1 : 2) * _u * 2.3;
	var _d = _l.devices[0], _st = rollnet_stats(_d.session, 1);
	_y += ui_text(_u * 0.6, _y, "Your last press counted after " + string(round(_d.late)) + " ms   frozen " + boxing_seconds(_d.frozen) + "   corrected guesses " + string(_st.rollbacks), _u * 0.8, #C8D3DF, _w - _u * 1.2);
	ui_text(_u * 0.6, _y, "Move: A D or arrows. Jump: W. Guard: S. Jab: SPACE. Uppercut: F.", _u * 0.75, #8FA3B5, _w - _u * 1.2);
	if (_again) demo_open("boxing");
}

// ---------------------------------------------------------------------------------------------------------------- the film

/// GMROLLBACK_SHOW=1: 30 pictures a second go to the folder show. Time is counted in pictures, so a slow computer makes the same film
function BoxingFilm() constructor
{
	static network = { lag: 100, jitter: 40, loss: 0.1 };
	picture = 0;
	shot = -1;
	left = 0;
	lab = undefined;
	// a fight with a late knock-out that both could have won
	script = undefined;
	var _best = 1000;
	for (var _i = 1; _i <= 120; _i++)
	{
		var _s = boxing_script(_i, 2400);
		if (_s.over < 1100 || _s.over > 1900 || _s.left >= _best) continue;
		_best = _s.left;
		script = _s;
	}
	show_debug_message("film: knock-out at " + string(script.over) + ", energy left " + string(_best));
	shots = [
		{ time: 8.5, pairs: [false], ahead: 40, title: "Without rollback", text: "Each screen waits for the other player's buttons." },
		{ time: 10, pairs: [true], ahead: 40, title: "With GMRollback", text: "Each screen plays on and guesses. A wrong guess is played again, corrected." },
		{ time: 11, pairs: [false, true], ahead: max(0, script.over - 60 * 11.5), title: "The same fight on the same connection", text: "" },
		{ time: 6.5, pairs: [true], ahead: max(0, script.over - 60 * 2.6), title: "", text: "" }
	];
	static next = function()
	{
		shot++;
		if (lab != undefined) lab.destroy();
		if (shot >= array_length(shots)) { game_end(); return false; }
		var _s = shots[shot];
		random_set_seed(5);
		lab = new BoxingLab(_s.pairs, network, script);
		repeat (_s.ahead) lab.update(1000 / 60);
		for (var i = 0; i < array_length(lab.devices); i++) { lab.devices[i].frozen = 0; lab.devices[i].view.follow(lab.devices[i].game); }
		left = round(_s.time * 30);
		return true;
	}
	static draw = function()
	{
		if (left <= 0 && !next()) return;
		var _s = shots[shot], _w = display_get_gui_width(), _h = display_get_gui_height(), _d = lab.devices;
		repeat (2)
		{
			lab.update(1000 / 60);
			for (var i = 0; i < array_length(_d); i++) _d[i].view.follow(_d[i].game);
		}
		draw_set_font(fnt_ui);
		draw_set_color(#0B1018); draw_rectangle(0, 0, _w, _h, false);
		var _connection = string(network.lag) + " to " + string(network.lag + network.jitter) + " ms each way, " + string(network.loss * 100) + "% of the packets lost";
		if (shot < 2)
		{
			ui_text(16, 8, _s.title, 42, shot == 0 ? #FF8A80 : #7CE8A0);
			ui_text(16, 66, _s.text, 23, c_white);
			ui_text(_w - 16, 22, _connection, 21, #8FA3B5, -1, fa_right);
			for (var i = 0; i < 2; i++) boxing_draw_device(_d[i], 8 + i * 636, 106, 628, 470, 942, i == 0 ? "Blue's screen" : "Red's screen");
			var _c = shot == 0 ? #FF8A80 : #7CE8A0;
			boxing_number(0, 598, _w / 2, (max(_d[0].late, _d[1].late) > 0 ? string(round(max(_d[0].late, _d[1].late))) + " ms" : "..."), "from the button to the punch", _c);
			boxing_number(_w / 2, 598, _w / 2, string(rollnet_stats(_d[0].session, 1).rollbacks), "wrong guesses corrected", _c);
		}
		else if (shot == 2)
		{
			ui_text(_w / 2, 4, _s.title + ": " + _connection, 23, c_white, -1, fa_center);
			for (var i = 0; i < 4; i++) boxing_draw_device(_d[i], 8 + (i mod 2) * 636, 44 + (i div 2) * 340, 628, 332, 942, (i < 2 ? "Without rollback, " : "With rollback, ") + (i mod 2 == 0 ? "blue's screen" : "red's screen"));
		}
		else
		{
			boxing_draw_device(_d[0], 0, 0, _w, _h, _w, "");
			var _a = clamp((_s.time * 30 - left) / 15, 0, 1);
			draw_set_alpha(0.6 * _a); draw_set_color(c_black); draw_rectangle(0, _h - 64, _w, _h, false); draw_set_alpha(_a);
			ui_text(_w / 2, _h - 54, "GMRollback: plain GML, over any connection", 32, c_white, -1, fa_center);
			draw_set_alpha(1);
		}
		screen_save("show/" + string_replace_all(string_format(picture, 4, 0), " ", "0") + ".png");
		picture++;
		left--;
	}
}
