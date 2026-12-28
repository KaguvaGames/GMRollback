// "Robot boxing", the demo's second game: two robots, a jab, an uppercut, a guard and a jump. Like Spark Keeper it is one struct with
// step, save and load. The picture is made from that struct in scr_boxing_view and never changes it.

enum Box { Ready, Jab, Upper, Hurt, Down, Glad }        // what a robot is doing

#macro BOX_BIG 32           // the uppercut's button, beside the ones in the enum Key (Dash is the jab, Down the guard)
#macro BOX_WALL 4.2

function BoxingGame() constructor
{
	/// Plays one frame
	static step = function(_inputs, _session = undefined)
	{
		tick++;
		if (hit_t < 200) hit_t++;
		if (pause > 0)
		{
			pause--;
			for (var _i = 0; _i < 2; _i++) { who[_i].t = min(who[_i].t + 1, 250); fall(who[_i]); }
			if (pause == 0 && winner >= 0) next_round();
			return;
		}
		for (var _i = 0; _i < 2; _i++) move(who[_i], _inputs[_i], faces(_i));
		// they can't stand inside each other
		var _a = who[0], _b = who[1], _gap = abs(_b.px - _a.px), _way = faces(0);
		if (_gap < 1.05 && abs(_a.py - _b.py) < 1.1) { _a.px -= _way * (1.05 - _gap) / 2; _b.px += _way * (1.05 - _gap) / 2; }
		_a.px = clamp(_a.px, -BOX_WALL, BOX_WALL); _b.px = clamp(_b.px, -BOX_WALL, BOX_WALL);
		for (var _i = 0; _i < 2; _i++) if (winner < 0) punch(_i, _session);
	}

	static faces = function(_i) { return who[1 - _i].px >= who[_i].px ? 1 : -1; }

	static move = function(_b, _k, _way)
	{
		var _new = _k & ~_b.held, _ground = _b.py <= 0, _want = ((_k & Key.Right) ? 1 : 0) - ((_k & Key.Left) ? 1 : 0);
		_b.held = _k;
		_b.t = min(_b.t + 1, 250);
		_b.guard = 0;
		switch (_b.act)
		{
			case Box.Ready:
				if (_new & Key.Dash) { start(_b, Box.Jab); break; }
				if ((_new & BOX_BIG) && _ground) { start(_b, Box.Upper); break; }
				if (!_ground) break;
				_b.guard = (_k & Key.Down) ? 1 : 0;
				_b.vx += (_want * (_b.guard ? 0.012 : (_want == _way ? 0.05 : 0.038)) - _b.vx) * 0.25;
				if (_new & Key.Up) { _b.vy = 0.112; _b.vx = _want * 0.055; }
				break;
			case Box.Jab:
				if (_ground) _b.vx *= 0.8;
				if (_b.t == 3 && _ground) _b.vx += _way * 0.05;
				if (_b.t >= 17) start(_b, Box.Ready);
				else if (_b.t >= 11 && (_new & Key.Dash)) start(_b, Box.Jab);
				break;
			case Box.Upper:
				if (_ground) _b.vx *= 0.8;
				if (_b.t == 14) { _b.vx = _way * 0.075; _b.vy = 0.062; }
				if (_b.t >= 40 && _ground) start(_b, Box.Ready);
				break;
			case Box.Hurt:
				if (_ground) _b.vx *= 0.9;
				if (_b.t >= _b.pain && _ground) start(_b, Box.Ready);
				break;
		}
		fall(_b);
	}

	static start = function(_b, _act) { _b.act = _act; _b.t = 0; _b.landed = 0; }

	static fall = function(_b)
	{
		if (_b.act == Box.Down) _b.vx *= 0.92;
		if (_b.act == Box.Glad) _b.vx = 0;
		_b.px = clamp(_b.px + _b.vx, -BOX_WALL, BOX_WALL);
		_b.py += _b.vy;
		_b.vy -= 0.0072;
		if (_b.py <= 0) { _b.py = 0; _b.vy = 0; }
	}

	static punch = function(_i, _session)
	{
		var _b = who[_i], _o = who[1 - _i], _way = faces(_i), _jab = _b.act == Box.Jab;
		if (_b.landed || !(_jab ? (_b.t >= 5 && _b.t <= 8) : (_b.act == Box.Upper && _b.t >= 15 && _b.t <= 21))) return;
		if (abs(_o.px - _b.px) > (_jab ? 1.55 : 1.45) || abs(_o.py - _b.py) > (_jab ? 0.75 : 1.2)) return;
		_b.landed = 1;
		var _kept = _o.guard == 1, _harm = _jab ? 5 : 18;
		hit_x = _o.px - _way * 0.42; hit_y = _o.py + (_jab ? 1.5 : 1.75); hit_t = 0;
		hit_hard = _kept ? 0.12 : (_jab ? 0.35 : 0.9);
		if (_kept) { _harm = 1; _o.vx = _way * 0.05; }
		else
		{
			start(_o, Box.Hurt);
			_o.pain = _jab ? 15 : 34;
			_o.vx = _way * (_jab ? 0.05 : 0.10);
			if (!_jab) _o.vy = 0.085;
		}
		// the session plays a sound or an effect once, however often this frame is played again
		if (_session != undefined) rollnet_once(_session, "blow" + string(_i), function() { global.game_sounds++; });
		_o.energy = max(0, _o.energy - _harm);
		if (_o.energy > 0) return;
		winner = _i;
		pause = 190;
		hit_hard = 1;
		_b.won++;
		start(_o, Box.Down);
		start(_b, Box.Glad);
	}

	static next_round = function()
	{
		winner = -1;
		pause = 50;
		for (var _i = 0; _i < 2; _i++)
		{
			var _b = who[_i];
			start(_b, Box.Ready);
			_b.px = _i == 0 ? -1.7 : 1.7; _b.py = 0; _b.vx = 0; _b.vy = 0; _b.energy = 100;
		}
	}

	static save = function(_f)
	{
		buffer_write(_f, buffer_u32, tick); buffer_write(_f, buffer_u16, pause); buffer_write(_f, buffer_s8, winner);
		buffer_write(_f, buffer_f64, hit_x); buffer_write(_f, buffer_f64, hit_y); buffer_write(_f, buffer_u8, hit_t); buffer_write(_f, buffer_f64, hit_hard);
		for (var _i = 0; _i < 2; _i++)
		{
			var _b = who[_i];
			buffer_write(_f, buffer_f64, _b.px); buffer_write(_f, buffer_f64, _b.py); buffer_write(_f, buffer_f64, _b.vx); buffer_write(_f, buffer_f64, _b.vy);
			buffer_write(_f, buffer_u8, _b.act); buffer_write(_f, buffer_u8, _b.t); buffer_write(_f, buffer_u8, _b.pain); buffer_write(_f, buffer_u8, _b.landed);
			buffer_write(_f, buffer_u8, _b.guard); buffer_write(_f, buffer_u8, _b.held); buffer_write(_f, buffer_u8, _b.energy); buffer_write(_f, buffer_u8, _b.won);
		}
	}

	static load = function(_f)
	{
		tick = buffer_read(_f, buffer_u32); pause = buffer_read(_f, buffer_u16); winner = buffer_read(_f, buffer_s8);
		hit_x = buffer_read(_f, buffer_f64); hit_y = buffer_read(_f, buffer_f64); hit_t = buffer_read(_f, buffer_u8); hit_hard = buffer_read(_f, buffer_f64);
		for (var _i = 0; _i < 2; _i++)
		{
			var _b = who[_i];
			_b.px = buffer_read(_f, buffer_f64); _b.py = buffer_read(_f, buffer_f64); _b.vx = buffer_read(_f, buffer_f64); _b.vy = buffer_read(_f, buffer_f64);
			_b.act = buffer_read(_f, buffer_u8); _b.t = buffer_read(_f, buffer_u8); _b.pain = buffer_read(_f, buffer_u8); _b.landed = buffer_read(_f, buffer_u8);
			_b.guard = buffer_read(_f, buffer_u8); _b.held = buffer_read(_f, buffer_u8); _b.energy = buffer_read(_f, buffer_u8); _b.won = buffer_read(_f, buffer_u8);
		}
	}

	tick = 0;
	winner = -1;
	pause = 0;
	hit_x = 0; hit_y = 0; hit_t = 200; hit_hard = 0;        // the last blow: where, frames ago, how hard (0 to 1)
	who = [];
	for (var _i = 0; _i < 2; _i++) who[_i] = { px: 0, py: 0, vx: 0, vy: 0, act: Box.Ready, t: 0, pain: 0, landed: 0, guard: 0, held: 0, energy: 100, won: 0 };
	next_round();
}

/// A computer player. It only presses buttons, so it is no part of the game's state
function BoxingBot(_seed) constructor
{
	rng = rollnet_rng(_seed);
	keys = 0;
	left = 0;
	age = 0;

	static press = function(_game, _me)
	{
		age++;
		left--;
		if (left <= 0) decide(_game.who[_me], _game.who[1 - _me], _game.faces(_me));
		return age > 3 ? keys & (Key.Left | Key.Right | Key.Down) : keys;       // the punches and the jump are only tapped
	}

	static decide = function(_b, _o, _way)
	{
		var _gap = abs(_o.px - _b.px), _r = rollnet_rng_next(rng), _on = _way > 0 ? Key.Right : Key.Left, _off = _way > 0 ? Key.Left : Key.Right;
		age = 0;
		if (_gap > 2.0) { keys = _r < 0.18 ? _on | Key.Up : _on; left = rollnet_rng_whole(rng, 8, 20); return; }
		if (_o.act == Box.Upper && _o.t < 14 && _r < 0.55) { keys = _r < 0.3 ? Key.Down : _off; left = 24; return; }
		if (_gap > 1.5) { keys = _r < 0.72 ? _on : (_r < 0.9 ? _on | Key.Dash : Key.Down); left = rollnet_rng_whole(rng, 5, 12); return; }
		if (_r < 0.50) { keys = Key.Dash; left = 12; }
		else if (_r < 0.68) { keys = BOX_BIG; left = 42; }
		else if (_r < 0.83) { keys = Key.Down; left = rollnet_rng_whole(rng, 14, 30); }
		else if (_r < 0.93) { keys = _off; left = rollnet_rng_whole(rng, 10, 20); }
		else { keys = _off | Key.Up; left = 30; }
	}
}

/// The buttons of a whole fight between two computer players: {keys: [[first, second], ...] for every frame, over: the frame of the knock-out}
function boxing_script(_seed, _frames)
{
	var _g = new BoxingGame(), _a = new BoxingBot(_seed), _b = new BoxingBot(_seed + 1000), _out = { keys: array_create(_frames), over: -1, left: 0 };
	for (var _i = 0; _i < _frames; _i++)
	{
		var _in = [_a.press(_g, 0), _b.press(_g, 1)];
		_out.keys[_i] = _in;
		_g.step(_in);
		if (_g.winner >= 0 && _out.over < 0) { _out.over = _i; _out.left = _g.who[_g.winner].energy; }
	}
	return _out;
}

/// One player's device in the lab. With rollback it plays on and guesses (at most 12 frames). Without it, max_prediction 0: a frame is only played
/// when both players' buttons for it are here, and the input delay is as long as a packet usually needs, as such games do.
function BoxingDevice(_lab, _me, _rollback) constructor
{
	lab = _lab;
	me = _me;
	facing = undefined;
	rollback = _rollback;
	game = new BoxingGame();
	view = new BoxingView();
	bot = new BoxingBot(irandom(1000000));
	started = false;
	desyncs = 0;
	last = 0;               // when the last frame was played
	frozen = 0;             // ms without a new frame, all together
	pressed = [];           // [frame in which it counts, when it was pressed]
	late = 0;               // ms from the last press to the frame in which it counts
	lamp = [0, 0];          // the buttons light up when they are pressed
	keys = 0;
	session = rollnet_create({
		players: me == 0 ? [ROLLNET_LOCAL, "second"] : ["first", ROLLNET_LOCAL], input: buffer_u8, game_version: "boxing 1", check_every: 10,
		input_delay: rollback ? 2 : lab.slow_delay(), max_prediction: rollback ? 12 : 0,
		network: { lag: lab.lag, jitter: lab.jitter, loss: lab.loss, seed: 7 + me },
		clock: method(lab, function() { return now; }),
		send: method(self, function(_peer, _buffer, _size) { if (facing != undefined) rollnet_receive(facing.session, me == 0 ? "first" : "second", _buffer, _size); }),
		save: method(self, function(_buffer) { game.save(_buffer); }),
		load: method(self, function(_buffer) { game.load(_buffer); }),
		step: method(self, function(_inputs) { game.step(_inputs, session); }),
		on_event: method(self, function(_e)
		{
			if (_e.event == RollnetEvent.Started) { started = true; last = lab.now; }
			if (_e.event == RollnetEvent.Desync) desyncs++;
		})
	});

	static read = function()
	{
		var _k = 0, _frame = rollnet_frame(session) + rollnet_stats(session).input_delay;
		if (lab.script != undefined) _k = _frame < array_length(lab.script.keys) ? lab.script.keys[_frame][me] : 0;
		else if (me == 0 && lab.human) _k = boxing_keys();
		else _k = bot.press(game, me);
		var _new = _k & ~keys;
		keys = _k;
		if (_new & (Key.Dash | BOX_BIG)) { array_push(pressed, [_frame, lab.now]); lamp[(_new & BOX_BIG) ? 1 : 0] = lab.now; }
		return _k;
	}
	static update = function()
	{
		var _n = rollnet_update(session, method(self, read));
		if (!started || _n == 0) return;
		if (lab.now - last > 45) frozen += lab.now - last - 1000 / 60;
		last = lab.now;
		while (array_length(pressed) > 0 && rollnet_frame(session) > pressed[0][0]) { late = lab.now - pressed[0][1]; array_delete(pressed, 0, 1); }
	}
	static waits = function() { return started && lab.now - last > 60; }
	static destroy = function() { rollnet_destroy(session); view.destroy(); }
}

/// The keys of the person at this device
function boxing_keys()
{
	var _k = demo_keys(0, true);
	if (keyboard_check(ord("F")) || keyboard_check(vk_shift)) _k = (_k & ~Key.Dash) | BOX_BIG;
	return _k;
}

/// Two devices, or four: one pair for each entry of _pairs (true: with rollback), all with the same connection and the same buttons
function BoxingLab(_pairs, _network, _script = undefined) constructor
{
	now = 1000;                 // the clock of the lab, ms
	lag = _network.lag;
	jitter = _network.jitter;
	loss = _network.loss;
	script = _script;
	human = false;
	devices = [];
	static slow_delay = function() { return min(30, ceil((lag + jitter / 2) / (1000 / 60)) + 1); }
	for (var _i = 0; _i < array_length(_pairs); _i++)
	{
		var _a = new BoxingDevice(self, 0, _pairs[_i]), _b = new BoxingDevice(self, 1, _pairs[_i]);
		_a.facing = _b;
		_b.facing = _a;
		array_push(devices, _a, _b);
	}
	/// _ms: how much time passed since the last call
	static update = function(_ms)
	{
		now += _ms;
		for (var _i = 0; _i < array_length(devices); _i++) devices[_i].update();
	}
	static destroy = function() { for (var _i = 0; _i < array_length(devices); _i++) devices[_i].destroy(); devices = []; }
}
