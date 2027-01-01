// The picture of "Spin island": small models made in code, real shadows from a map of the sun's view, and light around what glows.
// Only for the eyes: nothing here goes back into the game.

#macro ISLE_COLORS [ [0.03, 0.22, 0.95], [1.0, 0.24, 0.02], [0.95, 0.06, 0.34], [0.10, 0.62, 0.16] ]

// ---------------------------------------------------------------------------------------------------- models

function isle_format()
{
	static format = undefined;
	if (format == undefined)
	{
		vertex_format_begin();
		vertex_format_add_position_3d();
		vertex_format_add_normal();
		vertex_format_add_colour();
		format = vertex_format_end();
	}
	return format;
}
/// A point: [x, y, z, normal x, y, z]
function isle_point(_v, _p, _color, _own) { vertex_position_3d(_v, _p[0], _p[1], _p[2]); vertex_normal(_v, _p[3], _p[4], _p[5]); vertex_colour(_v, _color, _own); }
function isle_quad(_v, _a, _b, _c, _d, _color, _own) { isle_point(_v, _a, _color, _own); isle_point(_v, _b, _color, _own); isle_point(_v, _c, _color, _own); isle_point(_v, _b, _color, _own); isle_point(_v, _d, _color, _own); isle_point(_v, _c, _color, _own); }

/// A box with round edges; with an edge as large as the half sizes it is a ball. _belt: a white stripe, for the balls that roll
function isle_box(_hx, _hy, _hz, _r, _n = 4, _belt = false)
{
	var _v = vertex_create_buffer(), _rows = [];
	vertex_begin(_v, isle_format());
	for (var _half = 0; _half < 2; _half++) for (var _i = 0; _i <= _n; _i++)
	{
		var _up = 90 * (_half == 0 ? _i / _n - 1 : _i / _n), _row = [];
		for (var _q = 0; _q < 4; _q++) for (var _k = 0; _k <= _n; _k++)
		{
			var _a = 90 * (_q + _k / _n), _x = dcos(_up) * dcos(_a), _y = dsin(_up), _z = dcos(_up) * dsin(_a);
			array_push(_row, [_r * _x + (_q == 0 || _q == 3 ? 1 : -1) * (_hx - _r), _r * _y + (_half == 0 ? -1 : 1) * (_hy - _r), _r * _z + (_q < 2 ? 1 : -1) * (_hz - _r), _x, _y, _z]);
		}
		array_push(_rows, _row);
	}
	var _m = array_length(_rows[0]), _l = array_length(_rows);
	for (var _i = 0; _i < _l - 1; _i++) for (var _k = 0; _k < _m; _k++)
	{
		var _white = _belt && abs(_i + 0.5 - _l / 2 + 0.5) < 1.1;
		isle_quad(_v, _rows[_i][_k], _rows[_i][(_k + 1) % _m], _rows[_i + 1][_k], _rows[_i + 1][(_k + 1) % _m], c_white, _white ? 0 : 1);
	}
	for (var _e = 0; _e < 2; _e++)     // the flat lid and floor
	{
		var _row = _rows[_e == 0 ? 0 : _l - 1];
		isle_quad(_v, _row[0], _row[_n + 1], _row[3 * (_n + 1)], _row[2 * (_n + 1)], c_white, 1);
	}
	vertex_end(_v);
	vertex_freeze(_v);
	return _v;
}

/// Turned on a lathe around y: _line = [[radius, y], ...] from the top down. _paint(ring, angle) gives [colour, own], _rough(ring, angle) a factor for the radius
function isle_lathe(_line, _n, _paint, _rough = undefined)
{
	var _v = vertex_create_buffer(), _l = array_length(_line), _rows = [];
	vertex_begin(_v, isle_format());
	for (var _i = 0; _i < _l; _i++)
	{
		var _row = [];
		for (var _k = 0; _k <= _n; _k++)
		{
			var _a = 360 * (_k % _n) / _n, _f = _rough == undefined ? 1 : _rough(_i, _a);
			array_push(_row, [_line[_i][0] * _f * dcos(_a), _line[_i][1], _line[_i][0] * _f * dsin(_a)]);
		}
		array_push(_rows, _row);
	}
	for (var _i = 0; _i < _l - 1; _i++)
	{
		var _dr = _line[_i + 1][0] - _line[_i][0], _dy = _line[_i + 1][1] - _line[_i][1], _s = max(0.0001, sqrt(_dr * _dr + _dy * _dy)), _nr = -_dy / _s, _ny = _dr / _s;
		for (var _k = 0; _k < _n; _k++)
		{
			var _a = 360 * _k / _n, _b = 360 * (_k + 1) / _n, _p = _paint(_i, 360 * (_k + 0.5) / _n), _c = [];
			var _at = [_rows[_i][_k], _rows[_i][_k + 1], _rows[_i + 1][_k], _rows[_i + 1][_k + 1]];
			if (_rough == undefined) for (var _q = 0; _q < 4; _q++) { var _g = _q % 2 == 0 ? _a : _b; array_push(_c, [_at[_q][0], _at[_q][1], _at[_q][2], _nr * dcos(_g), _ny, _nr * dsin(_g)]); }
			else
			{
				// stone: every face is flat
				var _u = [_at[1][0] - _at[0][0], _at[1][1] - _at[0][1], _at[1][2] - _at[0][2]], _w = [_at[2][0] - _at[0][0], _at[2][1] - _at[0][1], _at[2][2] - _at[0][2]];
				if (abs(_u[0]) + abs(_u[2]) < 0.0001) _u = [_at[3][0] - _at[2][0], _at[3][1] - _at[2][1], _at[3][2] - _at[2][2]];
				var _x = _u[2] * _w[1] - _u[1] * _w[2], _y = _u[0] * _w[2] - _u[2] * _w[0], _z = _u[1] * _w[0] - _u[0] * _w[1], _f = max(0.00001, sqrt(_x * _x + _y * _y + _z * _z));
				for (var _q = 0; _q < 4; _q++) array_push(_c, [_at[_q][0], _at[_q][1], _at[_q][2], _x / _f, _y / _f, _z / _f]);
			}
			isle_quad(_v, _c[0], _c[1], _c[2], _c[3], _p[0], _p[1]);
		}
	}
	vertex_end(_v);
	vertex_freeze(_v);
	return _v;
}

/// All models, made once
function isle_models()
{
	static m = undefined;
	if (m != undefined) return m;
	m = {};
	m.ball = isle_box(1, 1, 1, 1, 5, true);
	m.round = isle_box(1, 1, 1, 1, 5);
	m.body = isle_box(0.36, 0.40, 0.31, 0.27, 6);
	m.visor = isle_box(0.275, 0.165, 0.10, 0.10, 4);
	m.eye = isle_box(0.036, 0.075, 0.03, 0.03, 3);
	m.foot = isle_box(0.135, 0.09, 0.19, 0.088, 4);
	m.chest = isle_box(0.10, 0.055, 0.04, 0.035, 3);
	m.stick = isle_lathe([[0, 1], [0.03, 1], [0.03, 0], [0, 0]], 10, function(_i, _a) { return [c_white, 1]; });
	// the ground: a white star of stripes, a ring in the island's colour, a white kerb
	m.ground = isle_lathe([[0, 0], [0.9, 0], [1.1, 0], [2.0, 0], [3.0, 0], [3.95, 0], [4.1, 0], [4.62, 0], [4.72, 0], [5.0, 0], [5.08, -0.03], [5.12, -0.12], [5.12, -0.30], [5.0, -0.36]], 96, function(_i, _a)
	{
		if (_i == 0) return [ #4B6A78, 0];
		if (_i == 1 || _i == 6 || _i == 8) return [ #FFF6E6, 0];
		if (_i == 7) return [c_white, 1];
		if (_i >= 9) return [ #FFF6E6, 0];
		return [(floor(_a / 15) % 2) == 0 ? #A8D8D0 : #F3E6CF, 0];
	});
	m.grass = isle_lathe([[4.9, -0.30], [5.55, -0.34], [5.85, -0.48], [5.80, -0.85], [5.45, -1.05]], 48, function(_i, _a) { return [_i < 1 ? #8FCB55 : (_i < 2 ? #7ABB48 : #4E9440), 0]; },
		function(_i, _a) { return _i == 0 ? 1 : 1 + 0.03 * dsin(_a * 7 + _i * 40) + 0.025 * dsin(_a * 13) + (_i > 2 ? 0.03 * dsin(_a * 23) : 0); });
	m.rock = isle_lathe([[5.5, -0.9], [5.0, -1.5], [4.5, -2.2], [3.3, -3.0], [2.7, -4.0], [1.5, -5.2], [0.7, -6.6], [0, -7.3]], 22, function(_i, _a) { return [((_i * 7 + floor(_a / 16.3636) * 3) % 5) < 2 ? #9A7480 : #8A6672, 0]; },
		function(_i, _a) { return 1 + 0.10 * dsin(_a * 3 + _i * 55) + 0.08 * dsin(_a * 5 - _i * 90) + 0.05 * dsin(_a * 11 + _i * 130); });
	m.hub = isle_lathe([[0, 0.95], [0.25, 0.93], [0.34, 0.84], [0.36, 0.3], [0.52, 0.22], [0.56, 0.12], [0.56, 0]], 32, function(_i, _a) { return [_i < 2 ? c_white : (_i < 3 ? #FFF6E6 : #37505E), _i < 2 ? 1 : 0]; });
	// the bar lies along y here and is turned down when it is drawn
	var _line = [[0, 4.95], [0.09, 4.93], [ISLE_BAR, 4.80]];
	for (var _i = 1; _i < 18; _i++) array_push(_line, [ISLE_BAR, 4.80 - 9.6 * _i / 18]);
	array_push(_line, [ISLE_BAR, -4.80], [0.09, -4.93], [0, -4.95]);
	m.bar = isle_lathe(_line, 20, function(_i, _a) { return [c_white, _i % 2 == 0 ? 1 : 0]; });
	m.tree = isle_lathe([[0, 2.4], [0.55, 1.3], [0.35, 1.3], [0.8, 0.45], [0.1, 0.45], [0.1, 0]], 9, function(_i, _a) { return [_i < 4 ? #4E9440 : #7A5240, 0]; }, function(_i, _a) { return 1; });
	return m;
}

// ---------------------------------------------------------------------------------------------------- what moves

/// Follows one game and keeps its last two pictures, so that also the moments between two frames can be drawn
function IslandView() constructor
{
	tick = -1;
	was = undefined;
	now = undefined;
	static look = function(_g)
	{
		if (_g.tick == tick) return;
		var _first = now == undefined || abs(_g.tick - tick) > 60, _o = now, _p = { bar: _g.angle, who: [], ball: array_create(_g.count * 6, 0) };
		for (var _i = 0; _i < 4; _i++)
		{
			var _b = _g.who[_i], _q = _first ? undefined : _o.who[_i], _v = sqrt(_b.vx * _b.vx + _b.vz * _b.vz);
			var _n = { x: _b.px, y: _b.py, z: _b.pz, way: 180, steps: 0, hands: 0, spin: 0, squash: 0, thrown: _b.act == Isle.Thrown ? 1 : 0, lean: 0 };
			if (_q != undefined)
			{
				// a corrected guess moves a robot a little: the eye gets it in a few frames
				if (point_distance_3d(_q.x, _q.y, _q.z, _n.x, _n.y, _n.z) < 2.5) { _n.x = lerp(_q.x, _n.x, 0.7); _n.z = lerp(_q.z, _n.z, 0.7); _n.y = lerp(_q.y, _n.y, 0.85); }
				_n.way = _q.way;
				if (_v > 0.012 && _b.act == Isle.Fine) _n.way += angle_difference(darctan2(_b.vx, _b.vz), _q.way) * 0.2;
				_n.steps = _q.steps + _v * 210;
				_n.hands = lerp(_q.hands, _b.act == Isle.Thrown ? 1 : (_b.py > 0.05 ? 0.8 : 0), 0.3);
				_n.spin = _b.act == Isle.Thrown && _b.py != 0 ? _q.spin + 11 : lerp(_q.spin, 360 * round(_q.spin / 360), 0.35);
				_n.squash = _b.py <= 0 && _q.y > 0.06 ? -0.28 : lerp(_q.squash, _b.py > 0.05 ? clamp(_b.vy * 1.6, -0.1, 0.22) : 0, 0.25);
				_n.lean = lerp(_q.lean, min(_v * 190, 16), 0.15);
			}
			_p.who[_i] = _n;
		}
		array_copy(_p.ball, 0, _g.ball, 0, _g.count * 6);
		was = _first ? _p : _o;
		now = _p;
		tick = _g.tick;
	}
}

// ---------------------------------------------------------------------------------------------------- the picture

/// Draws islands into `canvas`. _cam = { eye, look, lens (degrees) }; _isles = [{ view, x, tint, part }], part: 0 the frame before, 1 the last one
function IslandPicture() constructor
{
	canvas = -1;
	scene = -1;
	soft = [-1, -1];
	maps = [];
	sun = [-0.52, 0.66, -0.54];
	deep = false;           // drawing a map, not the picture
	offset = 0;
	u = {};
	var _names = ["u_colour", "u_mat", "u_eye", "u_mid", "u_sun", "u_sunx", "u_suny", "u_lamp"];
	for (var _i = 0; _i < array_length(_names); _i++) u[$ _names[_i]] = shader_get_uniform(shd_island, _names[_i]);
	u.shade = shader_get_sampler_index(shd_island, "u_shade");
	u.top = shader_get_sampler_index(shd_island, "u_top");
	u.dmid = shader_get_uniform(shd_island_depth, "u_mid");
	u.ddir = shader_get_uniform(shd_island_depth, "u_dir");

	static cross = function(_a, _b) { return [_a[1] * _b[2] - _a[2] * _b[1], _a[2] * _b[0] - _a[0] * _b[2], _a[0] * _b[1] - _a[1] * _b[0]]; };
	static unit = function(_a) { var _l = sqrt(_a[0] * _a[0] + _a[1] * _a[1] + _a[2] * _a[2]); return [_a[0] / _l, _a[1] / _l, _a[2] / _l]; };
	/// right, up and forward of a camera, as matrix_build_lookat makes them
	static basis = function(_forward, _up) { var _z = unit(_forward), _x = unit(cross(_up, _z)); return [_x, cross(_z, _x), _z]; };
	static surface = function(_s, _w, _h)
	{
		if (surface_exists(_s) && (surface_get_width(_s) != _w || surface_get_height(_s) != _h)) surface_free(_s);
		return surface_exists(_s) ? _s : surface_create(_w, _h);
	};
	/// On OpenGL a surface is upside down. GameMaker turns its own projections over for that, but not ours: do as it did for this surface
	static projection = function(_m)
	{
		if (matrix_get(matrix_projection)[5] > 0) _m[5] = -_m[5];
		matrix_set(matrix_projection, _m);
	};
	/// One part: a model at a place, in a colour that may glow
	static part = function(_model, _matrix, _c, _glow = 0, _shine = 0.5, _hard = 40)
	{
		matrix_set(matrix_world, _matrix);
		if (!deep)
		{
			shader_set_uniform_f(u.u_colour, _c[0], _c[1], _c[2], _glow);
			shader_set_uniform_f(u.u_mat, _shine, _hard, stony, 0);
		}
		vertex_submit(_model, pr_trianglelist, -1);
	};
	stony = 0;
	static at = function(_x, _y, _z, _rx = 0, _ry = 0, _rz = 0, _sx = 1, _sy = 1, _sz = 1) { return matrix_build(_x, _y, _z, _rx, _ry, _rz, _sx, _sy, _sz); };

	static robot = function(_a, _b, _k, _color)
	{
		var _m = isle_models(), _x = lerp(_a.x, _b.x, _k) + offset, _y = lerp(_a.y, _b.y, _k), _z = lerp(_a.z, _b.z, _k);
		if (_y < -8.9) return;
		var _way = _a.way + angle_difference(_b.way, _a.way) * _k, _s = dsin(_way), _c = dcos(_way), _sq = lerp(_a.squash, _b.squash, _k), _wide = 1 - _sq * 0.5, _high = 1 + _sq;
		var _spin = lerp(_a.spin, _b.spin, _k), _lean = lerp(_a.lean, _b.lean, _k), _hands = lerp(_a.hands, _b.hands, _k), _walk = lerp(_a.steps, _b.steps, _k), _air = _hands;
		// its own directions, then it turns over around its middle
		var _w = [_c * _wide, 0, -_s * _wide, 0, 0, _high, 0, 0, _s * _wide, 0, _c * _wide, 0, _x, _y, _z, 1];
		if (abs(_spin) > 0.5 || _lean > 0.3) _w = matrix_multiply(matrix_multiply(matrix_multiply(at(0, -0.6, 0), at(0, 0, 0, _spin + _lean)), at(0, 0.6, 0)), _w);
		var _put = function(_l, _w) { return matrix_multiply(_l, _w); };
		var _light = [min(1, _color[0] * 1.2 + 0.25), min(1, _color[1] * 1.2 + 0.35), min(1, _color[2] * 1.2 + 0.35)], _white = [0.86, 0.84, 0.80], _step = dsin(_walk), _up = abs(dcos(_walk)) * 0.10 * clamp(_lean / 8, 0, 1) * (1 - _air);
		part(_m.body, _put(at(0, 0.60 + _up * 0.6, 0, 0, 0, _step * 4 * (1 - _air)), _w), _color, 0, 0.75, 60);
		part(_m.visor, _put(at(0, 0.74 + _up * 0.6, 0.255), _w), [0.012, 0.014, 0.035], 0, 1.0, 120);
		var _eye = lerp(_a.thrown, _b.thrown, _k) > 0.5;
		for (var _i = -1; _i <= 1; _i += 2)
		{
			part(_m.eye, _put(_eye ? at(_i * 0.105, 0.75, 0.345, 0, 0, _i * 50, 0.8, 1.1, 1) : at(_i * 0.105, 0.75 + _up * 0.6, 0.345), _w), [0.55, 0.95, 1.0], 1.6, 0);
			var _st = _i * _step * (1 - _air);
			part(_m.foot, _put(at(_i * 0.17, 0.09 + max(0, _i * dcos(_walk)) * 0.10 * clamp(_lean / 8, 0, 1) * (1 - _air) + 0.06 * _air, 0.03 + _st * 0.17, _air * 25), _w), _white, 0, 0.5);
			part(_m.round, _put(at(_i * lerp(0.45, 0.50, _air), lerp(0.50, 1.02, _air) + _up * 0.5, lerp(0.10 - _st * 0.20, 0.05, _air), 0, 0, 0, 0.115, 0.115, 0.115), _w), _white, 0, 0.5);
		}
		part(_m.stick, _put(at(0, 0.98 + _up * 0.6, 0, 0, 0, 0, 1, 0.17, 1), _w), _white);
		part(_m.round, _put(at(0, 1.19 + _up * 0.6, 0, 0, 0, 0, 0.065, 0.065, 0.065), _w), _light, 1.3, 0.2);
	};
	static balls = function(_a, _b, _k)
	{
		static colors = [[1.0, 0.50, 0.02], [0.02, 0.42, 0.85], [0.92, 0.05, 0.22], [0.95, 0.78, 0.05], [0.12, 0.60, 0.20], [0.50, 0.12, 0.80], [0.05, 0.62, 0.62]];
		var _n = array_length(_b.ball), _m = isle_models().ball;
		for (var _i = 0; _i < _n; _i += 6)
		{
			var _x = _b.ball[_i], _y = _b.ball[_i + 1], _z = _b.ball[_i + 2], _j = _i div 6, _r = 0.20 + 0.035 * (_j % 5);
			if (_y < -10.5) continue;
			if (abs(_a.ball[_i + 1] - _y) < 3) { _x = lerp(_a.ball[_i], _x, _k); _y = lerp(_a.ball[_i + 1], _y, _k); _z = lerp(_a.ball[_i + 2], _z, _k); }
			// it rolls as far as it has come
			part(_m, at(_x + offset, _y, _z, _z / _r * 57.3, 0, -_x / _r * 57.3, _r, _r, _r), colors[_j % 7], 0, 0.8, 70);
		}
	};
	static isle = function(_it)
	{
		var _m = isle_models(), _a = _it.view.was, _b = _it.view.now, _k = _it.part, _t = _it.tint, _base = at(offset, 0, 0);
		part(_m.ground, _base, _t, 0, 0.35, 30);
		part(_m.grass, _base, _t, 0, 0.05);
		stony = 1; part(_m.rock, _base, _t, 0, 0.05); stony = 0;
		part(_m.hub, _base, _t, 0.5, 0.5);
		// the bar: from standing to lying, then around
		var _turn = _a.bar + angle_difference(_b.bar, _a.bar) * _k, _c = dcos(_turn), _s = dsin(_turn);
		part(_m.bar, [0, 1, 0, 0, _c, 0, _s, 0, _s, 0, -_c, 0, offset, ISLE_BAR_Y, 0, 1], [0.95, 0.07, 0.10], 0, 0.8, 60);
		// the mast with its lamp: here the packets leave and arrive
		part(_m.stick, at(offset, -0.4, 5.38, 0, 0, 0, 2.6, 4.2, 2.6), [0.85, 0.83, 0.80]);
		part(_m.round, at(offset, 3.95, 5.38, 0, 0, 0, 0.26, 0.26, 0.26), _t, _it.lamp, 0.3);
		for (var _i = 0; _i < 4; _i++) robot(_a.who[_i], _b.who[_i], _k, ISLE_COLORS[_i]);
		balls(_a, _b, _k);
	};
	/// _more = { seconds, sparks: [[x, y, z, size, r, g, b], ...] }
	static draw = function(_w, _h, _cam, _isles, _more)
	{
		canvas = surface(canvas, _w, _h);
		scene = surface(scene, _w, _h);
		soft[0] = surface(soft[0], _w div 4, _h div 4);
		soft[1] = surface(soft[1], _w div 4, _h div 4);
		var _vw = matrix_get(matrix_view), _vp = matrix_get(matrix_projection), _ww = matrix_get(matrix_world), _cull = gpu_get_cullmode(), _sun = unit(sun), _sb = basis([-_sun[0], -_sun[1], -_sun[2]], [0, 1, 0]);
		gpu_set_cullmode(cull_noculling);
		gpu_set_blendenable(false);
		// the maps: what the sun sees, and what the sky sees
		deep = true;
		for (var _i = 0; _i < array_length(_isles); _i++)
		{
			if (array_length(maps) <= _i) array_push(maps, [-1, -1]);
			for (var _j = 0; _j < 2; _j++)
			{
				var _size = _j == 0 ? 2048 : 1024, _d = _j == 0 ? _sun : [0, 1, 0];
				maps[_i][_j] = surface(maps[_i][_j], _size, _size);
				surface_set_target(maps[_i][_j]);
				draw_clear(c_white);
				gpu_set_ztestenable(true);
				gpu_set_zwriteenable(true);
				offset = _isles[_i].x;
				matrix_set(matrix_view, matrix_build_lookat(offset + _d[0] * 15, _d[1] * 15, _d[2] * 15, offset, 0, 0, 0, _j == 0 ? 1 : 0, _j == 0 ? 0 : 1));
				projection(matrix_build_projection_ortho(15, 15, 0.5, 30));
				shader_set(shd_island_depth);
				shader_set_uniform_f(u.dmid, offset, 0, 0);
				shader_set_uniform_f(u.ddir, _d[0], _d[1], _d[2]);
				isle(_isles[_i]);
				shader_reset();
				gpu_set_ztestenable(false);
				gpu_set_zwriteenable(false);
				surface_reset_target();
			}
		}
		deep = false;
		// the sky
		var _b = basis([_cam.look[0] - _cam.eye[0], _cam.look[1] - _cam.eye[1], _cam.look[2] - _cam.eye[2]], [0, 1, 0]);
		matrix_set(matrix_world, matrix_build_identity());
		surface_set_target(scene);
		draw_clear(c_black);
		shader_set(shd_island_sky);
		shader_set_uniform_f(shader_get_uniform(shd_island_sky, "u_view"), _w / _h, _more.seconds, 1 / dtan(_cam.lens / 2), 0);
		shader_set_uniform_f(shader_get_uniform(shd_island_sky, "u_eye"), _cam.eye[0], _cam.eye[1], _cam.eye[2]);
		shader_set_uniform_f(shader_get_uniform(shd_island_sky, "u_x"), _b[0][0], _b[0][1], _b[0][2]);
		shader_set_uniform_f(shader_get_uniform(shd_island_sky, "u_y"), _b[1][0], _b[1][1], _b[1][2]);
		shader_set_uniform_f(shader_get_uniform(shd_island_sky, "u_z"), _b[2][0], _b[2][1], _b[2][2]);
		shader_set_uniform_f(shader_get_uniform(shd_island_sky, "u_sun"), _sun[0], _sun[1], _sun[2]);
		page(_w, _h);
		shader_reset();
		// the islands
		matrix_set(matrix_view, matrix_build_lookat(_cam.eye[0], _cam.eye[1], _cam.eye[2], _cam.look[0], _cam.look[1], _cam.look[2], 0, 1, 0));
		projection(matrix_build_projection_perspective_fov(_cam.lens, _w / _h, 0.5, 300));
		gpu_set_ztestenable(true);
		gpu_set_zwriteenable(true);
		shader_set(shd_island);
		shader_set_uniform_f(u.u_eye, _cam.eye[0], _cam.eye[1], _cam.eye[2]);
		shader_set_uniform_f(u.u_sun, _sun[0], _sun[1], _sun[2]);
		shader_set_uniform_f(u.u_sunx, _sb[0][0], _sb[0][1], _sb[0][2]);
		shader_set_uniform_f(u.u_suny, _sb[1][0], _sb[1][1], _sb[1][2]);
		for (var _i = 0; _i < array_length(_isles); _i++)
		{
			var _it = _isles[_i];
			offset = _it.x;
			shader_set_uniform_f(u.u_mid, offset, 0, 0);
			shader_set_uniform_f(u.u_lamp, _it.tint[0], _it.tint[1], _it.tint[2], _it.lamp * 0.5);
			texture_set_stage(u.shade, surface_get_texture(maps[_i][0]));
			texture_set_stage(u.top, surface_get_texture(maps[_i][1]));
			gpu_set_tex_filter_ext(u.shade, false);
			gpu_set_tex_filter_ext(u.top, false);
			isle(_it);
		}
		// other islands, far away
		static far = [[-34, -5, 46, 0.55, 20], [30, 3, 60, 0.5, 80], [4, -9, 78, 0.9, 130], [-62, 6, 88, 0.8, 10], [66, -6, 84, 1.0, 200], [-12, 11, 110, 0.6, 50], [-24, -12, 24, 0.3, 90], [27, -11, 26, 0.34, 0]];
		var _m = isle_models(), _grey = [0.5, 0.5, 0.5];
		for (var _i = 0; _i < array_length(far); _i++)
		{
			var _f = far[_i], _bob = _f[1] + 0.4 * dsin(_more.seconds * 25 + _i * 70), _q = at(_f[0], _bob, _f[2], 0, _f[4], 0, _f[3], _f[3], _f[3]);
			part(_m.grass, _q, _grey, 0, 0.05);
			stony = 1; part(_m.rock, _q, _grey, 0, 0.05); stony = 0;
			part(_m.round, at(_f[0], _bob - 0.55 * _f[3], _f[2], 0, 0, 0, 5.1 * _f[3], 0.6 * _f[3], 5.1 * _f[3]), [0.24, 0.50, 0.11], 0, 0.05);
			for (var _k = 0; _k < 7; _k++) { var _a = _k * 137 + _i * 50, _r = (1 + (_k * 1.7) % 3.4) * _f[3]; part(_m.tree, at(_f[0] + _r * dcos(_a), _bob - 0.1 * _f[3], _f[2] + _r * dsin(_a), 0, _a, 0, _f[3] * 1.5, _f[3] * (1.3 + 0.2 * (_k % 3)), _f[3] * 1.5), _grey, 0, 0.05); }
		}
		// the packets
		var _sp = _more.sparks;
		for (var _i = 0; _i < array_length(_sp); _i++) { var _s = _sp[_i]; var _c = dcos(_s[7]) * _s[3], _n = dsin(_s[7]) * _s[3]; part(_m.round, [_c * _s[8], _n * _s[8], 0, 0, -_n, _c, 0, 0, 0, 0, _s[3], 0, _s[0], _s[1], _s[2], 1], [_s[4], _s[5], _s[6]], 2.2, 0); }
		shader_reset();
		gpu_set_ztestenable(false);
		gpu_set_zwriteenable(false);
		surface_reset_target();
		matrix_set(matrix_world, _ww);
		// the light around what glows
		gpu_set_tex_filter(true);
		glow(soft[0], scene, 0, 1 / (_w div 4), 0, 0);
		glow(soft[1], soft[0], 1, 0, 1 / (_h div 4), 0);
		glow(canvas, scene, 2, 0, 0, 0.9);
		gpu_set_tex_filter(false);
		gpu_set_blendenable(true);
		gpu_set_cullmode(_cull);
		matrix_set(matrix_view, _vw);
		matrix_set(matrix_projection, _vp);
		return canvas;
	};
	static page = function(_w, _h, _t = -1)
	{
		draw_primitive_begin_texture(pr_trianglestrip, _t);
		draw_vertex_texture(0, 0, 0, 0); draw_vertex_texture(_w, 0, 1, 0); draw_vertex_texture(0, _h, 0, 1); draw_vertex_texture(_w, _h, 1, 1);
		draw_primitive_end();
	};
	static glow = function(_to, _from, _job, _x, _y, _bright)
	{
		surface_set_target(_to);
		shader_set(shd_island_glow);
		shader_set_uniform_f(shader_get_uniform(shd_island_glow, "u_job"), _job, _x, _y, _bright);
		if (_job == 2) { var _s = shader_get_sampler_index(shd_island_glow, "u_soft"); texture_set_stage(_s, surface_get_texture(soft[1])); gpu_set_tex_filter_ext(_s, true); }
		page(surface_get_width(_to), surface_get_height(_to), surface_get_texture(_from));
		shader_reset();
		surface_reset_target();
	};
	static destroy = function()
	{
		var _all = [canvas, scene, soft[0], soft[1]];
		for (var _i = 0; _i < array_length(maps); _i++) array_push(_all, maps[_i][0], maps[_i][1]);
		for (var _i = 0; _i < array_length(_all); _i++) if (surface_exists(_all[_i])) surface_free(_all[_i]);
		maps = [];
	};
}

/// The lab's packets on their way from mast to mast, as lights. Lost ones go out half way and fall; without the cable they don't get away from the mast.
/// _a, _b: where the two islands are; _now: the moment, which may lie between two frames
function island_sparks(_lab, _pair, _a, _b, _now)
{
	var _out = [];
	for (var _i = 0; _i < array_length(_lab.packets); _i++)
	{
		var _p = _lab.packets[_i], _first = _p.from.me == 0, _from = _lab.devices[_pair * 2 + (_first ? 0 : 1)];
		if (_p.from != _from) continue;
		var _t = clamp((_now - _p.sent) / (_p.due - _p.sent), 0, 1), _fall = 0, _size = 0.17;
		if (_p.lost)
		{
			var _stop = _p.cut ? 0.03 : 0.30 + 0.45 * frac(_p.sent * 0.0137), _after = max(0, _t - _stop);
			_t = min(_t, _stop) + _after * 0.25;
			_fall = _after * _after * 9;
			_size *= max(0, 1 - _after * 1.9);
		}
		var _x0 = _first ? _a : _b, _x1 = _first ? _b : _a, _h = _first ? 3.2 : 2.3, _x = lerp(_x0, _x1, _t), _y = 3.95 + _h * 4 * _t * (1 - _t) - _fall, _way = _x1 - _x0;
		var _tilt = darctan2(_h * 4 * (1 - 2 * _t), _way) * (_way < 0 ? 1 : 1);
		if (_size <= 0.005) continue;
		var _c = _p.lost && _fall > 0 ? [1.0, 0.16, 0.05] : (_first ? [0.10, 0.55, 1.0] : [1.0, 0.55, 0.08]);
		array_push(_out, [_x, _y, 5.38 + (_first ? 0.25 : -0.25), _size, _c[0], _c[1], _c[2], _tilt, _p.lost && _fall > 0 ? 1 : 3.2]);
	}
	return _out;
}
