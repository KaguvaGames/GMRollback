// "Spin island", the demo's third game: four robots on a round island, a bar that turns faster and faster, and as many balls as you like.
// Jump over the bar, or it throws you off. Two devices with two robots each. Like the other games it is one struct with step, save and load;
// the picture is made from it in scr_island_view and never changes it.

#macro ISLE_R 5             // the island's radius, metres
#macro ISLE_BAR 0.16        // the bar's own radius
#macro ISLE_BAR_Y 0.46      // and how high it turns
#macro ISLE_BODY 0.38       // a robot's radius

enum Isle { Fine, Thrown }

/// @param {real} seed    the same one on every device
/// @param {real} balls   how many balls roll about
function IslandGame(_seed, _balls) constructor
{
	tick = 0;
	angle = 30;             // the bar, degrees
	turn = 1.5;             // degrees a frame
	count = _balls;
	rng = rollnet_rng(_seed);
	who = [];
	for (var _i = 0; _i < 4; _i++) who[_i] = { px: 0, py: 0, pz: 0, vx: 0, vy: 0, vz: 0, act: Isle.Fine, t: 0, held: 0, rush: 0, falls: 0, spin: 0 };
	// six numbers for each ball: where it is and how fast
	ball = array_create(_balls * 6, 0);
	static place = function(_b, _i)
	{
		var _a = 90 * _i + 45;
		_b.px = 3.3 * rollnet_dcos(_a); _b.pz = 3.3 * rollnet_dsin(_a); _b.vx = 0; _b.vy = 0; _b.vz = 0; _b.act = Isle.Fine; _b.t = 0; _b.rush = 0;
	}
	static drop = function(_k, _high)
	{
		var _a = rollnet_rng_range(rng, 0, 360), _r = rollnet_rng_range(rng, 0.8, 4.2);
		ball[_k] = _r * rollnet_dcos(_a); ball[_k + 1] = _high; ball[_k + 2] = _r * rollnet_dsin(_a);
		ball[_k + 3] = 0; ball[_k + 4] = 0; ball[_k + 5] = 0;
	}
	static size = function(_i) { return 0.20 + 0.035 * (_i % 5); }      // a ball's radius

	for (var _i = 0; _i < 4; _i++) place(who[_i], _i);
	for (var _i = 0; _i < _balls; _i++) drop(_i * 6, 0.4 + (_i % 12) * 0.5);

	/// Plays one frame. _inputs: the buttons of the four robots
	static step = function(_inputs, _session = undefined)
	{
		tick++;
		angle += turn;
		if (angle >= 360) angle -= 360;
		turn = min(3.0, turn + 0.0006);
		var _c = rollnet_dcos(angle), _s = rollnet_dsin(angle), _w = turn * 0.017453292519943295;
		for (var _i = 0; _i < 4; _i++) walk(who[_i], _i, _inputs[_i], _c, _s, _w, _session);
		for (var _i = 0; _i < 4; _i++) for (var _j = _i + 1; _j < 4; _j++) push(who[_i], who[_j]);
		if (count > 0) roll(_c, _s, _w);
	}

	static walk = function(_b, _i, _k, _c, _s, _w, _session)
	{
		var _new = _k & ~_b.held, _ground = _b.py <= 0 && _b.px * _b.px + _b.pz * _b.pz < (ISLE_R + 0.1) * (ISLE_R + 0.1) && _b.py > -0.4;
		_b.held = _k;
		_b.t++;
		if (_b.rush > 0) _b.rush--;
		if (_b.act == Isle.Fine && _ground)
		{
			var _x = ((_k & Key.Right) ? 1 : 0) - ((_k & Key.Left) ? 1 : 0), _z = ((_k & Key.Up) ? 1 : 0) - ((_k & Key.Down) ? 1 : 0), _f = _x != 0 && _z != 0 ? 0.0495 : 0.07;
			if (_b.rush < 24) { _b.vx += (_x * _f - _b.vx) * 0.22; _b.vz += (_z * _f - _b.vz) * 0.22; }
			if ((_new & Key.Dash) && _b.rush == 0) { _b.rush = 36; var _l = max(0.001, sqrt(_b.vx * _b.vx + _b.vz * _b.vz)); _b.vx *= 0.17 / _l; _b.vz *= 0.17 / _l; }
			if (_new & BOX_BIG) { _b.vy = 0.155; _b.t = 0; }
		}
		_b.vy -= 0.0085;
		_b.px += _b.vx; _b.py += _b.vy; _b.pz += _b.vz;
		if (_b.py <= 0 && _b.py > -0.5 && _b.px * _b.px + _b.pz * _b.pz < (ISLE_R + 0.1) * (ISLE_R + 0.1))
		{
			_b.py = 0; _b.vy = 0;
			if (_b.act == Isle.Thrown && _b.t > 20) _b.act = Isle.Fine;
		}
		// the bar
		if (_b.act == Isle.Fine && _b.py < ISLE_BAR_Y + ISLE_BAR && _b.py > -1)
		{
			var _far = -_b.px * _s + _b.pz * _c, _along = _b.px * _c + _b.pz * _s;
			if (abs(_far) < ISLE_BODY + ISLE_BAR && abs(_along) < ISLE_R - 0.1)
			{
				var _v = 0.13 + _w * 1.2, _way = _along > 0 ? 1 : -1, _l = max(0.3, sqrt(_b.px * _b.px + _b.pz * _b.pz));
				_b.act = Isle.Thrown; _b.t = 0; _b.falls++;
				_b.vx = -_s * _v * _way + _b.px / _l * 0.07; _b.vz = _c * _v * _way + _b.pz / _l * 0.07; _b.vy = 0.17;
				if (_session != undefined) rollnet_once(_session, "bar" + string(_i), function() { global.game_sounds++; });
			}
		}
		if (_b.py < -9) { place(_b, _i); _b.py = 7; }        // back from the sky
	}

	static push = function(_a, _b)
	{
		var _x = _b.px - _a.px, _z = _b.pz - _a.pz, _d = _x * _x + _z * _z;
		if (_d > 0.64 || _d < 0.000001 || abs(_a.py - _b.py) > 0.9) return;
		_d = sqrt(_d);
		_x /= _d; _z /= _d;
		var _m = (0.8 - _d) / 2, _hard = (_a.vx - _b.vx) * _x + (_a.vz - _b.vz) * _z;
		_a.px -= _x * _m; _a.pz -= _z * _m; _b.px += _x * _m; _b.pz += _z * _m;
		if (_hard <= 0) return;
		var _h = _hard * (_a.rush > 24 || _b.rush > 24 ? 1.15 : 0.6);
		_a.vx -= _x * _h; _a.vz -= _z * _h; _b.vx += _x * _h; _b.vz += _z * _h;
	}

	/// The balls: gravity, the ground, the bar, the robots, and each other (only the ones in the cells around, so that many are possible)
	static roll = function(_c, _s, _w)
	{
		static head = array_create(256, -1);
		static next = [];
		var _b = ball, _n = count;
		for (var _i = 0; _i < 256; _i++) head[_i] = -1;
		for (var _i = 0; _i < _n; _i++)
		{
			var _k = _i * 6, _r = 0.20 + 0.035 * (_i % 5);
			_b[_k + 4] -= 0.0085;
			var _x = _b[_k] + _b[_k + 3], _y = _b[_k + 1] + _b[_k + 4], _z = _b[_k + 2] + _b[_k + 5], _d = _x * _x + _z * _z;
			if (_y < _r && _y > -0.4 && _d < ISLE_R * ISLE_R)
			{
				_y = _r;
				_b[_k + 4] = _b[_k + 4] < -0.03 ? _b[_k + 4] * -0.55 : 0;
				_b[_k + 3] *= 0.988; _b[_k + 5] *= 0.988;
			}
			if (_y < -11) { drop(_k, 8 + (_i % 7) * 0.5); continue; }
			// the bar
			if (_y < 1.1 && _y > -0.2)
			{
				var _far = -_x * _s + _z * _c, _along = _x * _c + _z * _s, _up = _y - ISLE_BAR_Y, _e = _far * _far + _up * _up, _m = _r + ISLE_BAR;
				if (_e < _m * _m && abs(_along) < ISLE_R && _e > 0.000001)
				{
					_e = sqrt(_e);
					var _nx = -_s * _far / _e, _ny = _up / _e, _nz = _c * _far / _e, _v = _w * _along;
					_x += _nx * (_m - _e); _y = max(_r, _y + _ny * (_m - _e)); _z += _nz * (_m - _e);
					var _hit = (-_s * _v - _b[_k + 3]) * _nx - _b[_k + 4] * _ny + (_c * _v - _b[_k + 5]) * _nz;
					if (_hit > 0) { _b[_k + 3] += _nx * _hit * 1.35; _b[_k + 4] += _ny * _hit * 1.35 + _hit * 0.35; _b[_k + 5] += _nz * _hit * 1.35; }
				}
			}
			// the robots
			if (_y < 2.6) for (var _j = 0; _j < 4; _j++)
			{
				var _o = who[_j], _dx = _x - _o.px, _dz = _z - _o.pz, _m = _r + ISLE_BODY, _e = _dx * _dx + _dz * _dz;
				if (_e > _m * _m || _e < 0.000001 || _y < _o.py - 0.1 || _y > _o.py + 1.2) continue;
				_e = sqrt(_e);
				_dx /= _e; _dz /= _e;
				_x += _dx * (_m - _e); _z += _dz * (_m - _e);
				var _hit = (_o.vx - _b[_k + 3]) * _dx + (_o.vz - _b[_k + 5]) * _dz;
				if (_hit > 0) { _b[_k + 3] += _dx * _hit * 1.4; _b[_k + 5] += _dz * _hit * 1.4; }
			}
			_b[_k] = _x; _b[_k + 1] = _y; _b[_k + 2] = _z;
			// each other: cells of 0.72, which is wider than the largest two
			if (_y < -0.5) { next[_i] = -1; continue; }
			var _cx = clamp(floor(_x / 0.72) + 8, 0, 15), _cz = clamp(floor(_z / 0.72) + 8, 0, 15);
			for (var _gz = max(0, _cz - 1); _gz <= min(15, _cz + 1); _gz++) for (var _gx = max(0, _cx - 1); _gx <= min(15, _cx + 1); _gx++)
			{
				for (var _q = head[_gz * 16 + _gx]; _q >= 0; _q = next[_q])
				{
					var _p = _q * 6, _ex = _b[_k] - _b[_p], _ey = _b[_k + 1] - _b[_p + 1], _ez = _b[_k + 2] - _b[_p + 2], _m = _r + 0.20 + 0.035 * (_q % 5), _e = _ex * _ex + _ey * _ey + _ez * _ez;
					if (_e >= _m * _m || _e < 0.000001) continue;
					_e = sqrt(_e);
					_ex /= _e; _ey /= _e; _ez /= _e;
					_m = (_m - _e) / 2;
					_b[_k] += _ex * _m; _b[_k + 1] += _ey * _m; _b[_k + 2] += _ez * _m; _b[_p] -= _ex * _m; _b[_p + 1] -= _ey * _m; _b[_p + 2] -= _ez * _m;
					var _hit = ((_b[_p + 3] - _b[_k + 3]) * _ex + (_b[_p + 4] - _b[_k + 4]) * _ey + (_b[_p + 5] - _b[_k + 5]) * _ez) * 0.85;
					if (_hit <= 0) continue;
					_b[_k + 3] += _ex * _hit; _b[_k + 4] += _ey * _hit; _b[_k + 5] += _ez * _hit; _b[_p + 3] -= _ex * _hit; _b[_p + 4] -= _ey * _hit; _b[_p + 5] -= _ez * _hit;
				}
			}
			next[_i] = head[_cz * 16 + _cx];
			head[_cz * 16 + _cx] = _i;
		}
	}

	static save = function(_f)
	{
		buffer_write(_f, buffer_u32, tick); buffer_write(_f, buffer_f64, angle); buffer_write(_f, buffer_f64, turn); buffer_write(_f, buffer_f64, rng.a); buffer_write(_f, buffer_f64, rng.b);
		for (var _i = 0; _i < 4; _i++)
		{
			var _b = who[_i];
			buffer_write(_f, buffer_f64, _b.px); buffer_write(_f, buffer_f64, _b.py); buffer_write(_f, buffer_f64, _b.pz); buffer_write(_f, buffer_f64, _b.vx); buffer_write(_f, buffer_f64, _b.vy); buffer_write(_f, buffer_f64, _b.vz);
			buffer_write(_f, buffer_u8, _b.act); buffer_write(_f, buffer_u32, _b.t); buffer_write(_f, buffer_u8, _b.held); buffer_write(_f, buffer_u8, _b.rush); buffer_write(_f, buffer_u16, _b.falls);
		}
		for (var _i = 0, _n = count * 6, _l = ball; _i < _n; _i++) buffer_write(_f, buffer_f64, _l[_i]);
	}

	static load = function(_f)
	{
		tick = buffer_read(_f, buffer_u32); angle = buffer_read(_f, buffer_f64); turn = buffer_read(_f, buffer_f64); rng.a = buffer_read(_f, buffer_f64); rng.b = buffer_read(_f, buffer_f64);
		for (var _i = 0; _i < 4; _i++)
		{
			var _b = who[_i];
			_b.px = buffer_read(_f, buffer_f64); _b.py = buffer_read(_f, buffer_f64); _b.pz = buffer_read(_f, buffer_f64); _b.vx = buffer_read(_f, buffer_f64); _b.vy = buffer_read(_f, buffer_f64); _b.vz = buffer_read(_f, buffer_f64);
			_b.act = buffer_read(_f, buffer_u8); _b.t = buffer_read(_f, buffer_u32); _b.held = buffer_read(_f, buffer_u8); _b.rush = buffer_read(_f, buffer_u8); _b.falls = buffer_read(_f, buffer_u16);
		}
		for (var _i = 0, _n = count * 6, _l = ball; _i < _n; _i++) _l[_i] = buffer_read(_f, buffer_f64);
	}
}

/// A computer player. It sees only its own device's game and jumps at the last moment, as people do. It is no part of the game's state
function IslandBot(_seed) constructor
{
	rng = rollnet_rng(_seed);
	keys = 0;
	left = 0;
	static press = function(_g, _me)
	{
		var _b = _g.who[_me], _k;
		left--;
		if (left <= 0)
		{
			// walks about, but stays away from the edge and the middle
			var _r = sqrt(_b.px * _b.px + _b.pz * _b.pz), _x = rollnet_rng_range(rng, -1, 1), _z = rollnet_rng_range(rng, -1, 1);
			if (_r > 3.7) { _x = -_b.px; _z = -_b.pz; } else if (_r < 2.2) { _x = _b.px; _z = _b.pz; }
			keys = 0;
			if (abs(_x) > 0.4 * abs(_z)) keys |= _x > 0 ? Key.Right : Key.Left;
			if (abs(_z) > 0.4 * abs(_x)) keys |= _z > 0 ? Key.Up : Key.Down;
			left = rollnet_rng_whole(rng, 10, 26);
			if (_r < 3.3 && rollnet_rng_next(rng) < 0.18) keys |= Key.Dash;
		}
		_k = keys;
		if (_b.px * _b.px + _b.pz * _b.pz > 17) _k = (_k & ~(Key.Left | Key.Right | Key.Up | Key.Down)) | (_b.px > 1.2 ? Key.Left : (_b.px < -1.2 ? Key.Right : 0)) | (_b.pz > 1.2 ? Key.Down : (_b.pz < -1.2 ? Key.Up : 0));
		// frames until the bar touches it: it has two ends
		var _a = rollnet_darctan2(_b.pz, _b.px) - _g.angle;
		_a -= 180 * floor(_a / 180);
		_a = (_a - 31 / max(1, sqrt(_b.px * _b.px + _b.pz * _b.pz))) / _g.turn;        // it is as wide as the robot and the bar together
		if (_a < 30) _k &= ~Key.Dash;
		if (_a < 14) _k = 0;                // stands still and waits for it
		if (_a < 8 && _a > -2) _k |= BOX_BIG;
		if ((_b.held & Key.Dash) != 0) _k &= ~Key.Dash;
		return _k;
	}
}

/// One device in the lab: two robots, its own copy of the game, its own picture
function IslandDevice(_lab, _me, _rollback) constructor
{
	lab = _lab;
	me = _me;
	facing = undefined;
	rollback = _rollback;
	game = new IslandGame(lab.seed, lab.balls);
	bots = [new IslandBot(11 + _me * 2), new IslandBot(12 + _me * 2)];
	started = false;
	desyncs = 0;
	events = 0;             // connection interrupted and back
	last = 0;
	frozen = 0;             // ms without a new frame, all together
	longest = 0;            // and the longest of them
	played = 0;
	session = rollnet_create({
		players: me == 0 ? [ROLLNET_LOCAL, ROLLNET_LOCAL, "second", "second"] : ["first", "first", ROLLNET_LOCAL, ROLLNET_LOCAL],
		input: buffer_u8, game_version: "island 1", check_every: 10, seed: 1,
		input_delay: rollback ? 2 : lab.slow_delay(), max_prediction: rollback ? 12 : 0,
		clock: method(lab, function() { return now; }),
		send: method(self, function(_peer, _buffer, _size) { if (facing != undefined) lab.post(self, _buffer, _size); }),
		save: method(self, function(_buffer) { game.save(_buffer); }),
		load: method(self, function(_buffer) { game.load(_buffer); }),
		step: method(self, function(_inputs) { game.step(_inputs, session); }),
		on_event: method(self, function(_e)
		{
			if (_e.event == RollnetEvent.Started) { started = true; last = lab.now; }
			if (_e.event == RollnetEvent.Desync) desyncs++;
			if (_e.event == RollnetEvent.PeerInterrupted || _e.event == RollnetEvent.PeerResumed) events++;
		})
	});
	static read = function()
	{
		var _a = bots[0].press(game, me * 2), _b = bots[1].press(game, me * 2 + 1);
		if (me == 0 && lab.human) _a = island_keys();
		return [_a, _b];
	}
	static update = function()
	{
		var _n = rollnet_update(session, method(self, read));
		if (!started || _n == 0) return;
		played += _n;
		if (lab.now - last > 45) { frozen += lab.now - last - 1000 / 60; longest = max(longest, lab.now - last); }
		last = lab.now;
	}
	static destroy = function() { rollnet_destroy(session); }
}

/// The keys of the person at this device: as in Spark Keeper, and the jump on SPACE
function island_keys()
{
	var _k = demo_keys(0, true), _jump = (_k & Key.Dash) != 0;
	_k &= ~Key.Dash;
	if (_jump) _k |= BOX_BIG;
	if (keyboard_check(ord("F")) || keyboard_check(vk_shift)) _k |= Key.Dash;
	return _k;
}

/// One pair of devices for each entry of _pairs (true: with rollback), all with the same simulated connection. The lab carries the packets
/// itself, so that they can be seen on their way: packets = [{from, sent, due, lost, cut, data, size}, ...]
function IslandLab(_pairs, _network, _balls, _seed = 5) constructor
{
	now = 1000;
	lag = _network.lag;
	jitter = _network.jitter;
	loss = _network.loss;
	balls = _balls;
	seed = _seed;
	cut = false;                // the cable is pulled out: nothing arrives
	human = false;
	dice = rollnet_rng(99);
	packets = [];
	sent = 0;
	gone = 0;
	devices = [];
	static slow_delay = function() { return min(30, ceil((lag + jitter / 2) / (1000 / 60)) + 1); }
	for (var _i = 0; _i < array_length(_pairs); _i++)
	{
		var _a = new IslandDevice(self, 0, _pairs[_i]), _b = new IslandDevice(self, 1, _pairs[_i]);
		_a.facing = _b;
		_b.facing = _a;
		array_push(devices, _a, _b);
	}
	static post = function(_from, _buffer, _size)
	{
		var _lost = cut || rollnet_rng_next(dice) < loss, _b = buffer_create(_size, buffer_fixed, 1);
		buffer_copy(_buffer, 0, _size, _b, 0);
		sent++;
		if (_lost) gone++;
		array_push(packets, { from: _from, sent: now, due: now + lag + rollnet_rng_next(dice) * jitter, lost: _lost, cut: cut, data: _b, size: _size });
	}
	/// _ms: how much time passed since the last call
	static update = function(_ms)
	{
		now += _ms;
		for (var _i = 0; _i < array_length(packets); _i++)
		{
			var _p = packets[_i];
			if (_p.due > now) continue;
			if (!_p.lost) rollnet_receive(_p.from.facing.session, _p.from.me == 0 ? "first" : "second", _p.data, _p.size);
			buffer_delete(_p.data);
			array_delete(packets, _i, 1);
			_i--;
		}
		for (var _i = 0; _i < array_length(devices); _i++) devices[_i].update();
	}
	static destroy = function()
	{
		for (var _i = 0; _i < array_length(devices); _i++) { devices[_i].facing = undefined; devices[_i].destroy(); }
		for (var _i = 0; _i < array_length(packets); _i++) buffer_delete(packets[_i].data);
		devices = [];
		packets = [];
	}
}
