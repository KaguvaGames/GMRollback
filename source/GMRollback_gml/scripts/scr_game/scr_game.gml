// "Spark Keeper", the demo's game, for 2 to 4 players. A spark lies on the ice. Who carries it gets a point twice a second; a dash
// into the carrier shakes it loose. First to 20 wins the round. Made of circles, on purpose.
//
// It is written the way rollback wants it: the whole game is in one struct, one function plays one frame of it from nothing but that
// struct and the players' inputs, and it can be written to a buffer and read back.

#macro GAME_W 640
#macro GAME_H 360
#macro GAME_R 15            // a player's radius
#macro GAME_GOAL 20

enum Key { Left = 1, Right = 2, Up = 4, Down = 8, Dash = 16 }

global.game_sounds = 0;     // effects started (the demo flashes and beeps when it changes)

function SparkGame(_players, _seed) constructor
{
	/// Plays one frame. _session: for the effects and to know who left (or undefined)
	static step = function(_inputs, _session = undefined)
	{
		tick++;
		if (pause > 0)
		{
			pause--;
			if (pause == 0 && winner >= 0) next_round();
			if (winner >= 0) return;
		}
		for (var _i = 0; _i < count; _i++) move(players[_i], _inputs[_i], _i == holder);
		for (var _i = 0; _i < count; _i++) for (var _j = _i + 1; _j < count; _j++) bump(_i, _j, _session);

		if (holder >= 0)
		{
			spark_x = players[holder].px; spark_y = players[holder].py;
			if (tick % 30 == 0)
			{
				players[holder].points++;
				if (players[holder].points >= GAME_GOAL)
				{
					winner = holder; players[holder].rounds++; pause = 180;
					if (_session != undefined) rollnet_once(_session, "win", function() { global.game_sounds++; });
				}
			}
		}
		else
		{
			spark_x += spark_vx; spark_y += spark_vy; spark_vx *= 0.97; spark_vy *= 0.97;
			if (spark_x < 8 || spark_x > GAME_W - 8) { spark_vx = -spark_vx; spark_x = clamp(spark_x, 8, GAME_W - 8); }
			if (spark_y < 8 || spark_y > GAME_H - 8) { spark_vy = -spark_vy; spark_y = clamp(spark_y, 8, GAME_H - 8); }
			if (loose > 0) loose--;
			else for (var _i = 0; _i < count; _i++)
			{
				if (_session != undefined && !rollnet_player_present(_session, _i)) continue;
				if (players[_i].stun > 0 || rollnet_length(players[_i].px - spark_x, players[_i].py - spark_y) > GAME_R + 8) continue;
				holder = _i;
				break;
			}
		}
		if (_session != undefined && holder >= 0 && !rollnet_player_present(_session, holder)) drop();
		if (bug == 1 && tick % 40 == 0) { forgotten++; players[0].vx += forgotten * 0.01; }
		if (bug == 2 && tick % 40 == 0) players[1].vy += random(0.5);
	}

	static move = function(_p, _k, _carries)
	{
		if (_p.cool > 0) _p.cool--;
		if (_p.hot > 0) _p.hot--;
		var _dx = ((_k & Key.Right) ? 1 : 0) - ((_k & Key.Left) ? 1 : 0), _dy = ((_k & Key.Down) ? 1 : 0) - ((_k & Key.Up) ? 1 : 0);
		if (_p.stun > 0) { _p.stun--; _dx = 0; _dy = 0; }
		if (_dx != 0 && _dy != 0) { _dx *= 0.7071; _dy *= 0.7071; }
		if (_dx != 0 || _dy != 0) { _p.fx = _dx; _p.fy = _dy; }
		var _push = _carries ? 0.26 : 0.32;
		_p.vx = (_p.vx + _dx * _push) * 0.93;
		_p.vy = (_p.vy + _dy * _push) * 0.93;
		if ((_k & Key.Dash) && _p.cool == 0 && _p.stun == 0 && !_carries)
		{
			_p.vx += _p.fx * 8; _p.vy += _p.fy * 8;
			_p.cool = 50; _p.hot = 14;
		}
		_p.px += _p.vx; _p.py += _p.vy;
		if (_p.px < GAME_R) { _p.px = GAME_R; _p.vx = abs(_p.vx) * 0.7; }
		if (_p.px > GAME_W - GAME_R) { _p.px = GAME_W - GAME_R; _p.vx = -abs(_p.vx) * 0.7; }
		if (_p.py < GAME_R) { _p.py = GAME_R; _p.vy = abs(_p.vy) * 0.7; }
		if (_p.py > GAME_H - GAME_R) { _p.py = GAME_H - GAME_R; _p.vy = -abs(_p.vy) * 0.7; }
		for (var _j = 0; _j < array_length(pillars); _j++) bounce(_p, pillars[_j][0], pillars[_j][1], pillars[_j][2] + GAME_R);
	}

	static bounce = function(_p, _x, _y, _r)
	{
		var _dx = _p.px - _x, _dy = _p.py - _y, _d = rollnet_length(_dx, _dy);
		if (_d >= _r || _d == 0) return;
		_dx /= _d; _dy /= _d;
		_p.px = _x + _dx * _r; _p.py = _y + _dy * _r;
		var _v = _p.vx * _dx + _p.vy * _dy;
		if (_v < 0) { _p.vx -= _dx * _v * 1.7; _p.vy -= _dy * _v * 1.7; }
	}

	static bump = function(_i, _j, _session)
	{
		var _a = players[_i], _b = players[_j], _dx = _b.px - _a.px, _dy = _b.py - _a.py, _d = rollnet_length(_dx, _dy);
		if (_d >= GAME_R * 2 || _d == 0) return;
		_dx /= _d; _dy /= _d;
		var _over = (GAME_R * 2 - _d) / 2;
		_a.px -= _dx * _over; _a.py -= _dy * _over; _b.px += _dx * _over; _b.py += _dy * _over;
		var _v = (_b.vx - _a.vx) * _dx + (_b.vy - _a.vy) * _dy;
		if (_v > 0) return;
		_a.vx += _dx * _v; _a.vy += _dy * _v; _b.vx -= _dx * _v; _b.vy -= _dy * _v;
		if (_a.hot > 0 && _b.hot == 0) hit(_j, _session);
		if (_b.hot > 0 && _a.hot == 0) hit(_i, _session);
	}

	static hit = function(_i, _session)
	{
		players[_i].stun = 35;
		if (_session != undefined) rollnet_once(_session, "hit" + string(_i), function() { global.game_sounds++; });
		if (holder == _i) drop();
	}

	static drop = function()
	{
		holder = -1;
		loose = 20;
		var _way = rollnet_rng_range(rng, 0, 360);          // the shared random numbers, and the safe sin and cos
		spark_vx = rollnet_lengthdir_x(6, _way);
		spark_vy = rollnet_lengthdir_y(6, _way);
	}

	static next_round = function()
	{
		winner = -1; holder = -1; loose = 0; pause = 60;
		spark_vx = 0; spark_vy = 0;
		spark_x = GAME_W / 2 + rollnet_rng_whole(rng, -40, 40);
		spark_y = GAME_H / 2 + rollnet_rng_whole(rng, -40, 40);
		for (var _i = 0; _i < count; _i++) players[_i].points = 0;
	}

	static save = function(_b)
	{
		buffer_write(_b, buffer_u32, tick); buffer_write(_b, buffer_u32, rng.a); buffer_write(_b, buffer_u32, rng.b);
		buffer_write(_b, buffer_s8, winner); buffer_write(_b, buffer_u16, pause); buffer_write(_b, buffer_s8, holder); buffer_write(_b, buffer_u16, loose);
		buffer_write(_b, buffer_f64, spark_x); buffer_write(_b, buffer_f64, spark_y); buffer_write(_b, buffer_f64, spark_vx); buffer_write(_b, buffer_f64, spark_vy);
		for (var _i = 0; _i < count; _i++)
		{
			var _p = players[_i];
			buffer_write(_b, buffer_f64, _p.px); buffer_write(_b, buffer_f64, _p.py); buffer_write(_b, buffer_f64, _p.vx); buffer_write(_b, buffer_f64, _p.vy);
			buffer_write(_b, buffer_f64, _p.fx); buffer_write(_b, buffer_f64, _p.fy);
			buffer_write(_b, buffer_u8, _p.cool); buffer_write(_b, buffer_u8, _p.hot); buffer_write(_b, buffer_u8, _p.stun);
			buffer_write(_b, buffer_u16, _p.points); buffer_write(_b, buffer_u16, _p.rounds);
		}
	}

	static load = function(_b)
	{
		tick = buffer_read(_b, buffer_u32); rng.a = buffer_read(_b, buffer_u32); rng.b = buffer_read(_b, buffer_u32);
		winner = buffer_read(_b, buffer_s8); pause = buffer_read(_b, buffer_u16); holder = buffer_read(_b, buffer_s8); loose = buffer_read(_b, buffer_u16);
		spark_x = buffer_read(_b, buffer_f64); spark_y = buffer_read(_b, buffer_f64); spark_vx = buffer_read(_b, buffer_f64); spark_vy = buffer_read(_b, buffer_f64);
		for (var _i = 0; _i < count; _i++)
		{
			var _p = players[_i];
			_p.px = buffer_read(_b, buffer_f64); _p.py = buffer_read(_b, buffer_f64); _p.vx = buffer_read(_b, buffer_f64); _p.vy = buffer_read(_b, buffer_f64);
			_p.fx = buffer_read(_b, buffer_f64); _p.fy = buffer_read(_b, buffer_f64);
			_p.cool = buffer_read(_b, buffer_u8); _p.hot = buffer_read(_b, buffer_u8); _p.stun = buffer_read(_b, buffer_u8);
			_p.points = buffer_read(_b, buffer_u16); _p.rounds = buffer_read(_b, buffer_u16);
		}
	}

	/// The same state as one struct, for rollnet_write_value (slower, but a failed sync test then names the field)
	static as_value = function()
	{
		return { tick: tick, rng: rng, winner: winner, pause: pause, holder: holder, loose: loose, spark_x: spark_x, spark_y: spark_y, spark_vx: spark_vx, spark_vy: spark_vy, players: players };
	}
	static from_value = function(_v)
	{
		tick = _v.tick; rng = _v.rng; winner = _v.winner; pause = _v.pause; holder = _v.holder; loose = _v.loose;
		spark_x = _v.spark_x; spark_y = _v.spark_y; spark_vx = _v.spark_vx; spark_vy = _v.spark_vy; players = _v.players;
	}

	/// What a simple computer player presses. It only makes an input, so it may use random()
	static bot = function(_i)
	{
		var _p = players[_i], _x = spark_x, _y = spark_y, _keys = 0;
		if (holder == _i)
		{
			// away from the nearest other player, and not into a corner
			var _best = 100000, _o = _p;
			for (var _j = 0; _j < count; _j++)
			{
				var _d = rollnet_length(players[_j].px - _p.px, players[_j].py - _p.py);
				if (_j != _i && _d < _best) { _best = _d; _o = players[_j]; }
			}
			_x = _p.px * 2 - _o.px + (GAME_W / 2 - _p.px) * 0.6;
			_y = _p.py * 2 - _o.py + (GAME_H / 2 - _p.py) * 0.6;
		}
		else if (holder >= 0 && _p.cool == 0 && rollnet_length(_x - _p.px, _y - _p.py) < 110 && random(1) < 0.15) _keys = Key.Dash;
		if (_x < _p.px - 8) _keys += Key.Left;
		if (_x > _p.px + 8) _keys += Key.Right;
		if (_y < _p.py - 8) _keys += Key.Up;
		if (_y > _p.py + 8) _keys += Key.Down;
		return _keys;
	}

	count = _players;
	tick = 0;
	rng = rollnet_rng(_seed);
	winner = -1;
	pause = 60;                                     // frames until the round starts, or the next one
	holder = -1;
	spark_x = GAME_W / 2; spark_y = GAME_H / 2; spark_vx = 0; spark_vy = 0;
	loose = 0;                                      // frames in which nobody can pick it up
	pillars = [[180, 100, 26], [460, 100, 26], [180, 260, 26], [460, 260, 26]];     // never change, so they are not saved
	bug = 0;                                        // for the sync test's demonstration: 1 a value that is not saved, 2 random()
	forgotten = 0;
	players = [];
	var _spots = [[60, 60], [GAME_W - 60, GAME_H - 60], [GAME_W - 60, 60], [60, GAME_H - 60]];
	for (var _i = 0; _i < count; _i++)
		players[_i] = { px: _spots[_i][0], py: _spots[_i][1], vx: 0, vy: 0, fx: (_i % 2 == 0) ? 1 : -1, fy: 0, cool: 0, hot: 0, stun: 0, points: 0, rounds: 0 };
}
