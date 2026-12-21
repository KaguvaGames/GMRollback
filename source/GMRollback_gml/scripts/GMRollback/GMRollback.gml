// GMRollback: rollback netcode for GameMaker, in plain GML, over any transport.
// Copyright (c) 2026 Kaguva Games. See LICENSE. The guide is docs/GUIDE.md.
//
// The game gives four functions (save, load, step, send) and the inputs of its own players. The library sends the inputs to the
// others, guesses the ones that have not arrived, and when a guess was wrong it loads an old state and plays the frames again.

#macro ROLLNET_VERSION "1.0.0"
#macro ROLLNET_LOCAL "<local>"      // in `players`: this player plays on this device
#macro ROLLNET_ANYONE "<anyone>"    // in `players`: whoever says hello for this place first (a host that waits for a guest)

#macro __ROLLNET_RING 256           // inputs kept per player, in frames
#macro __ROLLNET_FAR 1000000000     // "no limit" for frame numbers

enum RollnetState { Connecting, Running, Ended }

enum RollnetEvent
{
	PeerConnected,      // {player, info}              a device answered (player: its first player)
	Started,            // {seed}                      everybody is there, frame 0 comes next
	PeerInterrupted,    // {player, silent_ms}         nothing heard for `interrupt_ms`
	PeerResumed,        // {player}                    heard again
	PlayerLeft,         // {player, reason, frame}     one for each player; their input is blank after `frame`
	Desync,             // {player, frame, checksum_here, checksum_there}   the games are different
	SyncTestFailed,     // {frame, text}               playing a frame again gave another result
	SpectatorJoined,    // {peer, info}
	SpectatorLeft,      // {peer, reason}
	Refused,            // {peer, reason}              somebody with another match, version or player order
	Ended               // {reason}                    this device is out of the match
}

enum RollnetReason { None, Left, Timeout, Removed, Full, AlreadyRunning, OtherMatch, OtherVersion, WrongPlayer }

/// Makes a session. Throws a text that says what is wrong when an option is. See docs/GUIDE.md for all options.
/// @param {struct} options   {players, input, save, load, step, send, ...}
function rollnet_create(_options) { return new __RollnetSession(_options); }

/// Call once in every frame: plays one frame of the game when it is time for one. True when it did.
/// @param {struct} session
/// @param inputs    this device's input: a value, or an array with one value for each local player when there are several
function rollnet_advance(_session, _inputs) { return _session.__advance(_inputs); }

/// Instead of rollnet_advance, for games whose screen does not run at `fps`: plays as many frames as the time that passed asks for (5 at most).
/// Returns how many it played.
/// @param {function} read_inputs   gives the inputs for one frame, as for rollnet_advance
function rollnet_update(_session, _read_inputs) { return _session.__update(_read_inputs); }

/// Keeps the connection alive while the game does not advance (loading, a menu). rollnet_advance does this too.
function rollnet_poll(_session) { _session.__poll(); }

/// Gives the session a packet that arrived. True when it belonged to it.
/// @param peer      who sent it: the same value as in `players`
/// @param {id.buffer} buffer
/// @param {real} size
/// @param {real} [offset]
function rollnet_receive(_session, _peer, _buffer, _size, _offset = 0) { return _session.__receive(_peer, _buffer, _size, _offset); }

/// Says goodbye to the others and ends the session.
function rollnet_leave(_session) { _session.__leave(); }

/// Takes a player's device out of the match now, without waiting for `timeout_ms`: when the transport already knows that the connection
/// is gone, or for a vote to remove somebody. The other devices follow. True when the player was still in.
function rollnet_remove_player(_session, _player) { return _session.__remove(_player); }

/// Ends the session if needed and frees its memory. Don't use it afterwards.
function rollnet_destroy(_session) { _session.__destroy(); }

/// RollnetState
function rollnet_state(_session) { return _session.state; }

/// The next frame to play (0 before the first one). Inside `step`: the frame being played.
function rollnet_frame(_session) { return _session.__playing >= 0 ? _session.__playing : _session.__frame; }

/// The last played frame that can't change any more (-1: none yet).
function rollnet_confirmed_frame(_session) { return min(_session.__settled(), _session.__frame - 1); }

/// True while old frames are played again. Don't start sounds or other effects then, or use rollnet_once.
function rollnet_is_replaying(_session) { return _session.__replaying; }

/// Runs an effect (a sound, particles) once for this frame, also when the frame is played again. Only inside `step`. True when it ran.
/// @param {string} name     two effects in the same frame need two names
/// @param {function} effect
function rollnet_once(_session, _name, _effect) { return _session.__once(_name, _effect); }

/// Is this player still in the match? Inside `step` it answers for the frame being played, the same on every device.
function rollnet_player_present(_session, _player) { return _session.__present(_player); }

/// A random number (0 to 4294967295) that all devices share, from RollnetEvent.Started on.
function rollnet_seed(_session) { return _session.__seed; }

/// Changes the input delay of this device's players during the match (0 to 30 frames).
function rollnet_set_input_delay(_session, _frames)
{
	_session.__delay = __rollnet_whole(_frames, 0, 30, "input_delay");
}

/// Makes this device's outgoing packets worse, to test. `undefined` turns it off.
/// @param {struct} network   {lag, jitter (both in ms, one way), loss, duplicate (both 0 to 1), seed}
function rollnet_simulate_network(_session, _network) { _session.__simulate_network(_network); }

/// Numbers about a player's connection and about the session. For a local player only the session's numbers mean something.
function rollnet_stats(_session, _player = -1) { return _session.__stats(_player); }

/// The checksum of a state (or any buffer): the same number on every platform.
function rollnet_checksum(_buffer, _size)
{
	if (_size <= 0) return 0;
	var _crc = real(buffer_crc32(_buffer, 0, _size));
	return _crc < 0 ? _crc + 4294967296 : _crc;
}

// ---------------------------------------------------------------------------------------------------------------- inside

function __rollnet_whole(_value, _low, _high, _name)
{
	if (!is_numeric(_value) || is_nan(_value) || _value < _low || _value > _high || floor(_value) != _value)
		throw ("rollnet: " + _name + " must be a whole number from " + string(_low) + " to " + string(_high) + ", not " + string(_value));
	return _value;
}

function __rollnet_text_number(_text)
{
	var _b = buffer_create(64, buffer_grow, 1);
	buffer_write(_b, buffer_text, string(_text));
	var _crc = rollnet_checksum(_b, buffer_tell(_b));
	buffer_delete(_b);
	return _crc;
}

function __rollnet_nonce()
{
	// not from random(): that would change the game's own random numbers
	static _count = 0;
	_count += 1;
	return 1 + __rollnet_text_number(string_format(date_current_datetime(), 1, 12) + " " + string(get_timer()) + " " + string(_count)) % 4294967290;
}

function __rollnet_same(_a, _b)
{
	if (!is_array(_a)) return _a == _b;
	for (var _i = array_length(_a) - 1; _i >= 0; _i--) if (_a[_i] != _b[_i]) return false;
	return true;
}

function __RollnetSession(_o) : __RollnetPackets() constructor
{
	static __now = function() { return is_callable(__fn_clock) ? __fn_clock() : get_timer() / 1000; }

	static __tell = function(_event, _data)
	{
		_data.event = _event;
		if (is_callable(__fn_event)) __fn_event(_data);
	}

	/// kind: 0 a player's device, 1 a spectator of ours, 2 the device we watch
	static __new_peer = function(_address, _kind)
	{
		return {
			address: _address, kind: _kind, players: [], connected: false, gone: false, nonce: 0, info: "", hello_at: -100000, sent_at: 0, heard_at: 0, quiet: false,
			seq_out: 0, seq_in: 0, lost: 0, arrived: 0, stamp: 0, stamp_at: -1, trip: -1, jitter: 0, ahead_here: 0, ahead_there: 0, ahead_known: false,
			last: array_create(__count, -1), left: array_create(__count, false), acked: -1, checks: [], reason: RollnetReason.None
		};
	}

	static __find_peer = function(_address)
	{
		for (var _i = 0; _i < array_length(__peers); _i++)
		{
			var _a = __peers[_i].address;
			if (typeof(_a) == typeof(_address) ? _a == _address : (is_numeric(_a) && is_numeric(_address) && _a == _address)) return __peers[_i];
		}
		return undefined;
	}

	// ---------------------------------------------------------------- one frame

	static __advance = function(_inputs)
	{
		if (!__alive || __playing >= 0) return false;
		__poll();
		if (state != RollnetState.Running) return false;
		if (__spectating) return __advance_watching();

		__repair();
		__settle();
		if (__should_wait()) { __n_waits++; __send_all(); return false; }
		__queue_local(_inputs);
		if (__frame - __heard() > __window || __frame - __settled() > __slot_count - 2)
		{
			__n_stalls++;
			__send_all();
			return false;
		}
		__store(__frame);
		__play(__frame);
		__frame++;
		if (__sync_test > 0) __test_again();
		if (state != RollnetState.Running) return true;         // `step` may have left
		__settle();
		__send_all();
		return true;
	}

	static __update = function(_read)
	{
		if (!__alive) return 0;
		var _now = __now(), _tick = 1000 / __fps;
		var _dt = __update_at < 0 ? _tick : _now - __update_at;
		__update_at = _now;
		var _n = 1;
		if (abs(_dt - _tick) > _tick * 0.25)        // a screen at about our speed: one frame each, without stutter
		{
			__carry += _dt / _tick;
			_n = floor(__carry + 0.0001);
			__carry = clamp(__carry - _n, 0, 1);
			_n = min(_n, 5);
		}
		if (_n < 1) { __poll(); return 0; }
		var _done = 0;
		repeat (_n) { if (__advance(_read())) _done++; }
		return _done;
	}

	/// Loads the state before the first wrong frame and plays on from there with what we know now
	static __repair = function()
	{
		if (__bad >= __frame) { __bad = __ROLLNET_FAR; return; }
		var _from = __bad;
		__bad = __ROLLNET_FAR;
		__n_rollbacks++;
		__n_replayed += __frame - _from;
		__n_deepest = max(__n_deepest, __frame - _from);
		__fetch(_from);
		__replaying = true;
		for (var _f = _from; _f < __frame; _f++)
		{
			if (_f != _from) __store(_f);
			__play(_f);
			if (!__alive) return;
		}
		__replaying = false;
	}

	static __store = function(_f)
	{
		var _slot = __slots[_f % __slot_count];
		if (_slot.buffer == -1) _slot.buffer = buffer_create(256, buffer_grow, 1);
		buffer_seek(_slot.buffer, buffer_seek_start, 0);
		__fn_save(_slot.buffer);
		_slot.size = buffer_tell(_slot.buffer);
		_slot.frame = _f;
	}

	static __fetch = function(_f)
	{
		var _slot = __slots[_f % __slot_count];
		if (_slot.frame != _f) throw ("rollnet: the state of frame " + string(_f) + " is gone (now " + string(__frame) + ")");    // can't happen
		buffer_seek(_slot.buffer, buffer_seek_start, 0);
		__fn_load(_slot.buffer);
	}

	static __play = function(_f)
	{
		var _in = array_create(__count, 0), _at = _f % __ROLLNET_RING;
		for (var _p = 0; _p < __count; _p++)
		{
			var _v = __input_of(_p, _f);
			__used[_p][_at] = _v;
			_in[_p] = _v;
		}
		var _slot = __slots[_f % __slot_count];
		if (_slot.effects_frame != _f) { _slot.effects_frame = _f; _slot.effects = {}; }
		__playing = _f;
		__fn_step(_in, _f);
		__playing = -1;
	}

	static __input_of = function(_p, _f)
	{
		if (__gone[_p] && _f > __cut[_p]) return __blank;
		var _last = __last[_p];
		if (_f <= _last) return __real[_p][_f % __ROLLNET_RING];
		var _guess = _last >= 0 ? __real[_p][_last % __ROLLNET_RING] : __blank;
		return is_callable(__fn_predict) ? __clean(__fn_predict(_p, _guess, _f - _last)) : _guess;
	}

	/// Whole numbers inside the type's range: what the others will read
	static __clean = function(_v)
	{
		if (!__many) return __clean_one(_v, __types[0]);
		var _n = array_length(__types), _out = array_create(_n, 0);
		if (is_array(_v)) for (var _i = min(_n, array_length(_v)) - 1; _i >= 0; _i--) _out[_i] = __clean_one(_v[_i], __types[_i]);
		return _out;
	}
	static __clean_one = function(_v, _type)
	{
		if (!is_numeric(_v)) return 0;
		_v = floor(real(_v) + 0.5);
		if (is_nan(_v)) return 0;
		switch (_type)
		{
			case buffer_u8: return clamp(_v, 0, 255);
			case buffer_s8: return clamp(_v, -128, 127);
			case buffer_u16: return clamp(_v, 0, 65535);
			case buffer_s16: return clamp(_v, -32768, 32767);
			case buffer_s32: return clamp(_v, -2147483648, 2147483647);
		}
		return clamp(_v, 0, 4294967295);
	}

	/// This device's input goes to frame + delay. When it is already there (after a wait), the new one is dropped.
	static __queue_local = function(_inputs)
	{
		var _n = array_length(__local), _to = __frame + __delay;
		for (var _i = 0; _i < _n; _i++)
		{
			var _p = __local[_i];
			if (__last[_p] >= _to) continue;
			var _v = __clean(_n == 1 ? _inputs : (is_array(_inputs) && _i < array_length(_inputs) ? _inputs[_i] : 0));
			// frames nobody pressed anything for: the first `delay` ones, or a delay that grew
			var _fill = __last[_p] < 0 ? __blank : _v;
			for (var _f = __last[_p] + 1; _f < _to; _f++) __real[_p][_f % __ROLLNET_RING] = _fill;
			__real[_p][_to % __ROLLNET_RING] = _v;
			__last[_p] = _to;
		}
	}

	/// The last frame for which we have everybody's input
	static __heard = function()
	{
		var _m = __ROLLNET_FAR;
		for (var _p = 0; _p < __count; _p++) if (!__gone[_p]) _m = min(_m, __last[_p]);
		return _m;
	}

	/// The last frame that can't change any more: every device has the inputs, and all agree on when a player left
	static __settled = function()
	{
		if (__spectating) return __frame - 1;
		var _m = __heard(), _n = array_length(__peers);
		for (var _i = 0; _i < _n; _i++)
		{
			var _q = __peers[_i];
			if (_q.kind != 0 || _q.gone) continue;
			for (var _p = 0; _p < __count; _p++)
			{
				if (__gone[_p]) { if (!_q.left[_p] || _q.last[_p] != __cut[_p]) _m = min(_m, _q.last[_p], __cut[_p]); }
				else if (_q.players[0] != _p && !array_contains(__local, _p) && !array_contains(_q.players, _p)) _m = min(_m, _q.last[_p]);
			}
		}
		return min(_m, __bad - 1);
	}

	/// Takes checksums and history of the frames that just became certain
	static __settle = function()
	{
		var _sure = __settled();
		if (__check_every > 0)
		{
			while (__check_next <= _sure + 1 && __check_next < __frame)
			{
				var _slot = __slots[__check_next % __slot_count];
				if (_slot.frame == __check_next) __keep_check(__check_next, rollnet_checksum(_slot.buffer, _slot.size));
				__check_next += __check_every;
			}
		}
		if (__spectators_max > 0)
		{
			var _n = array_length(__history), _to = min(_sure, __frame - 1);
			for (var _f = _n; _f <= _to; _f++)
			{
				var _row = array_create(__count, 0), _same = _f > 0;
				for (var _p = 0; _p < __count; _p++)
				{
					_row[_p] = __used[_p][_f % __ROLLNET_RING];
					if (_same && !__rollnet_same(_row[_p], __history[_f - 1][_p])) _same = false;
				}
				array_push(__history, _same ? __history[_f - 1] : _row);
			}
		}
	}

	static __keep_check = function(_f, _checksum)
	{
		array_push(__checks, [_f, _checksum]);
		if (array_length(__checks) > 64) array_delete(__checks, 0, 1);
		for (var _i = 0; _i < array_length(__peers); _i++)
		{
			var _q = __peers[_i];
			for (var _k = array_length(_q.checks) - 1; _k >= 0; _k--)
			{
				if (_q.checks[_k][0] > _f) continue;
				if (_q.checks[_k][0] == _f) __compare(_q, _f, _checksum, _q.checks[_k][1]);
				array_delete(_q.checks, _k, 1);
			}
		}
	}

	static __heard_check = function(_q, _f, _checksum)
	{
		if (_f < 0 || __check_every == 0) return;
		for (var _i = array_length(__checks) - 1; _i >= 0; _i--)
		{
			if (__checks[_i][0] == _f)
			{
				if (_q[$ "checked"] == _f) return;      // the same one comes in many packets
				_q.checked = _f;
				__compare(_q, _f, __checks[_i][1], _checksum);
				return;
			}
		}
		if (_f < __check_next) return;
		for (var _i = array_length(_q.checks) - 1; _i >= 0; _i--) if (_q.checks[_i][0] == _f) return;
		array_push(_q.checks, [_f, _checksum]);
		if (array_length(_q.checks) > 32) array_delete(_q.checks, 0, 1);
	}

	static __compare = function(_q, _f, _here, _there)
	{
		if (_here == _there) return;
		__n_desyncs++;
		__tell(RollnetEvent.Desync, { player: array_length(_q.players) > 0 ? _q.players[0] : -1, frame: _f, checksum_here: _here, checksum_there: _there });
	}

	/// The device that runs ahead waits a frame now and then, so that nobody has to guess more than the others
	static __should_wait = function()
	{
		if (!__time_sync || __frame < __wait_after) return false;
		var _ahead = 0;
		for (var _i = 0; _i < array_length(__peers); _i++)
		{
			var _q = __peers[_i];
			if (_q.kind == 0 && !_q.gone && _q.ahead_known) _ahead = max(_ahead, (_q.ahead_here - _q.ahead_there) / 2);
		}
		if (_ahead < 1) return false;
		for (var _i = 0; _i < array_length(__peers); _i++) { __peers[_i].ahead_here -= 1; __peers[_i].ahead_there += 1; }
		__wait_after = __frame + (_ahead > 4 ? 2 : 8);
		return true;
	}

	static __once = function(_name, _effect)
	{
		if (__playing < 0) return false;
		var _done = __slots[__playing % __slot_count].effects;
		_name = "k_" + string(_name);
		if (struct_exists(_done, _name)) return false;
		_done[$ _name] = true;
		_effect();
		return true;
	}

	static __present = function(_p)
	{
		if (!is_numeric(_p) || _p < 0 || _p >= __count) return false;
		if (!__gone[_p]) return true;
		return __playing >= 0 && __playing <= __cut[_p];
	}

	// ---------------------------------------------------------------- the sync test

	static __test_again = function()
	{
		var _n = min(__sync_test, __frame);
		if (_n < 1) return;
		__store(__frame);
		var _slot;
		for (var _f = __frame - _n + 1; _f <= __frame; _f++)
		{
			_slot = __slots[_f % __slot_count];
			_slot.checksum = rollnet_checksum(_slot.buffer, _slot.size);
		}
		__fetch(__frame - _n);
		__replaying = true;
		for (var _f = __frame - _n; _f < __frame; _f++)
		{
			__play(_f);
			if (!__alive) return;
			if (__spare == -1) __spare = buffer_create(256, buffer_grow, 1);
			buffer_seek(__spare, buffer_seek_start, 0);
			__fn_save(__spare);
			var _size = buffer_tell(__spare);
			_slot = __slots[(_f + 1) % __slot_count];
			if (_size == _slot.size && rollnet_checksum(__spare, _size) == _slot.checksum) continue;
			__n_desyncs++;
			var _text = __fn_describe(_slot.buffer, _slot.size, __spare, _size);
			var _old = _slot.buffer;        // the new one is what the game has now
			_slot.buffer = __spare;
			_slot.size = _size;
			__spare = _old;
			__replaying = false;
			__tell(RollnetEvent.SyncTestFailed, { frame: _f, text: _text });
			if (!__alive) return;
			__replaying = true;
			for (var _g = _f + 1; _g < __frame; _g++) __play(_g);
			break;
		}
		__replaying = false;
	}

	// ---------------------------------------------------------------- watching

	static __advance_watching = function()
	{
		var _have = __last[0], _behind = _have - __frame + 1;       // frames we could play now
		if (_behind < 1) { __n_stalls++; __send_all(); return false; }
		repeat (_behind > 12 ? min(_behind - 8, 8) : 1)
		{
			if (__check_every > 0 && __frame % __check_every == 0)
			{
				__store(__frame);
				var _slot = __slots[__frame % __slot_count];
				__check_next = __frame + 1;
				__keep_check(__frame, rollnet_checksum(_slot.buffer, _slot.size));
			}
			__play(__frame);
			if (!__alive) return true;
			__frame++;
		}
		__send_all();
		return true;
	}

	// ---------------------------------------------------------------- players that leave

	/// Takes a device out of the match. `_cuts`: the last input that counts for each player, from another device (or undefined)
	static __drop = function(_q, _reason, _cuts = undefined)
	{
		if (_q.gone) return;
		_q.gone = true;
		_q.reason = _reason;
		if (_q.kind == 1)
		{
			__tell(RollnetEvent.SpectatorLeft, { peer: _q.address, reason: _reason });
			return;
		}
		if (_q.kind == 2) { __end(_reason); return; }
		for (var _i = 0; _i < array_length(_q.players); _i++)
		{
			var _p = _q.players[_i];
			__gone[_p] = true;
			__cut[_p] = __last[_p];
			if (_cuts != undefined) __cut[_p] = min(__cut[_p], _cuts[_p]);
			if (__cut[_p] + 1 < __frame) __bad = min(__bad, __cut[_p] + 1);     // blank input from here on
		}
		for (var _i = 0; _i < array_length(_q.players); _i++)
			__tell(RollnetEvent.PlayerLeft, { player: _q.players[_i], reason: _reason, frame: __cut[_q.players[_i]] });
		if (state == RollnetState.Connecting)
		{
			for (var _i = 0; _i < array_length(__peers); _i++) if (__peers[_i].kind == 0 && !__peers[_i].gone) return;
			__end(_reason);
		}
	}

	static __remove = function(_p)
	{
		if (!__alive || state == RollnetState.Ended || __spectating) return false;
		for (var _i = 0; _i < array_length(__peers); _i++)
		{
			var _q = __peers[_i];
			if (_q.kind != 0 || _q.gone || !array_contains(_q.players, _p)) continue;
			__send_bye(_q.address, RollnetReason.Removed);
			__drop(_q, RollnetReason.Removed);
			return true;
		}
		return false;
	}

	static __end = function(_reason)
	{
		if (state == RollnetState.Ended) return;
		state = RollnetState.Ended;
		__tell(RollnetEvent.Ended, { reason: _reason });
	}

	static __leave = function()
	{
		if (!__alive || state == RollnetState.Ended) return;
		__network = undefined;
		repeat (3) for (var _i = 0; _i < array_length(__peers); _i++) if (!__peers[_i].gone) __send_bye(__peers[_i].address, RollnetReason.Left);
		state = RollnetState.Ended;
	}

	static __destroy = function()
	{
		if (!__alive) return;
		__leave();
		__alive = false;
		for (var _i = 0; _i < array_length(__slots); _i++) if (__slots[_i].buffer != -1) buffer_delete(__slots[_i].buffer);
		for (var _i = 0; _i < array_length(__late); _i++) buffer_delete(__late[_i][2]);
		if (__spare != -1) buffer_delete(__spare);
		buffer_delete(__packet);
		__slots = []; __late = []; __spare = -1; __packet = -1;
	}

	static __stats = function(_p)
	{
		var _q = undefined;
		for (var _i = 0; _i < array_length(__peers); _i++) if (__spectating || array_contains(__peers[_i].players, _p)) _q = __peers[_i];
		var _heard = __heard();
		return {
			ping: _q == undefined ? 0 : max(0, _q.trip),                                    // round trip, ms (-1 is shown as 0 until measured)
			jitter: _q == undefined ? 0 : _q.jitter,                                        // how much the ping changes, ms
			loss: _q == undefined || _q.arrived + _q.lost == 0 ? 0 : _q.lost / (_q.arrived + _q.lost),   // packets from them that never came, 0 to 1
			ahead: _q == undefined ? 0 : (_q.ahead_here - _q.ahead_there) / 2,              // frames we are ahead of them
			info: _q == undefined ? __info : _q.info,
			connected: _q == undefined ? true : (_q.connected && !_q.gone),
			frame: __frame,
			confirmed: min(__settled(), __frame - 1),
			guessed: __spectating || _heard == __ROLLNET_FAR ? 0 : max(0, __frame - 1 - _heard),    // frames on the screen that are guesses now
			rollbacks: __n_rollbacks, replayed_frames: __n_replayed, deepest_rollback: __n_deepest,
			stalls: __n_stalls,                                                             // calls without a frame: too far ahead of what we know
			waits: __n_waits,                                                               // calls without a frame: we let the others catch up
			desyncs: __n_desyncs,
			bytes_out: __bytes_out, bytes_in: __bytes_in, packets_out: __packets_out, packets_in: __packets_in,
			input_delay: __delay
		};
	}

	// ================================================================ making it

	if (!is_struct(_o)) throw "rollnet: rollnet_create needs a struct with options";

	// ---- options
	var _players = _o[$ "players"];
	__spectating = _o[$ "spectate"] != undefined;
	if (__spectating && is_numeric(_players)) _players = array_create(__rollnet_whole(_players, 1, 8, "players"), ROLLNET_ANYONE);
	if (!is_array(_players) || array_length(_players) < 1 || array_length(_players) > 8) throw "rollnet: players must be an array with 1 to 8 places (or, with spectate, their number)";
	__count = array_length(_players);
	__fn_save = _o[$ "save"];
	__fn_load = _o[$ "load"];
	__fn_step = _o[$ "step"];
	__fn_send = _o[$ "send"];
	__fn_event = _o[$ "on_event"];
	__fn_predict = _o[$ "predict"];
	__fn_clock = _o[$ "clock"];
	__fn_describe = _o[$ "describe"] ?? rollnet_describe_difference;
	if (!is_callable(__fn_save) || !is_callable(__fn_load) || !is_callable(__fn_step)) throw "rollnet: save, load and step must be functions";
	__fps = __rollnet_whole(_o[$ "fps"] ?? 60, 1, 1000, "fps");
	__delay = __rollnet_whole(_o[$ "input_delay"] ?? 2, 0, 30, "input_delay");
	__window = __rollnet_whole(_o[$ "max_prediction"] ?? 8, 0, 60, "max_prediction");
	__check_every = __rollnet_whole(_o[$ "check_every"] ?? 30, 0, 100000, "check_every");
	__sync_test = __rollnet_whole(_o[$ "sync_test"] ?? 0, 0, 60, "sync_test");
	__interrupt_ms = _o[$ "interrupt_ms"] ?? 750;
	__timeout_ms = _o[$ "timeout_ms"] ?? 5000;
	__time_sync = _o[$ "time_sync"] ?? true;
	__spectators_max = __rollnet_whole(_o[$ "spectators"] ?? 0, 0, 64, "spectators");
	__info = string(_o[$ "info"] ?? "");
	if (string_byte_length(__info) > 200) throw "rollnet: info can't be longer than 200 bytes";

	// ---- the shape of one player's input
	__types = _o[$ "input"] ?? buffer_u8;
	__many = is_array(__types);
	if (!__many) __types = [__types];
	__input_bytes = 0;
	__blank = __many ? array_create(array_length(__types), 0) : 0;
	var _shape = "";
	for (var _i = 0; _i < array_length(__types); _i++)
	{
		var _t = __types[_i];
		if (_t != buffer_u8 && _t != buffer_s8 && _t != buffer_u16 && _t != buffer_s16 && _t != buffer_u32 && _t != buffer_s32) throw "rollnet: input takes buffer_u8, s8, u16, s16, u32, s32 or an array of them";
		__input_bytes += buffer_sizeof(_t);
		_shape += string(buffer_sizeof(_t)) + ((_t == buffer_s8 || _t == buffer_s16 || _t == buffer_s32) ? "s" : "u");
	}
	if (__input_bytes < 1 || __input_bytes > 64) throw "rollnet: one input must have 1 to 64 bytes";
	__match = __rollnet_text_number(_o[$ "match_id"] ?? "");
	__config = __rollnet_text_number("1|" + string(__count) + "|" + string(__fps) + "|" + _shape + "|" + string(_o[$ "game_version"] ?? ""));

	// ---- state
	state = RollnetState.Connecting;
	__clock_start = 0;
	__nonce = __rollnet_nonce();
	__seed = _o[$ "seed"] ?? __nonce;
	__rollnet_whole(__seed, 0, 4294967295, "seed");
	__frame = 0;
	__playing = -1;             // the frame inside `step`, or -1
	__replaying = false;
	__bad = __ROLLNET_FAR;      // the first frame that was played with a wrong guess
	__real = [];                // [player][frame % ring]: inputs that are certain
	__used = [];                // [player][frame % ring]: what the frame was played with
	__last = array_create(__count, -1);     // the last frame without a gap in __real
	__gone = array_create(__count, false);
	__cut = array_create(__count, -2);      // for players that left: their last input that counts
	for (var _i = 0; _i < __count; _i++)
	{
		__real[_i] = array_create(__ROLLNET_RING, __blank);
		__used[_i] = array_create(__ROLLNET_RING, __blank);
	}
	__slots = [];               // saved states: slot (frame % length) holds the state BEFORE that frame
	__slot_count = __spectating ? 2 : max(2 * __window + 20, __sync_test + 3);
	for (var _i = 0; _i < __slot_count; _i++) __slots[_i] = { frame: -1, buffer: -1, size: 0, checksum: 0, effects: {}, effects_frame: -1 };
	__spare = -1;
	__checks = [];              // [frame, checksum] of our last settled states
	__check_next = 0;
	__history = [];             // settled inputs of all players, only when spectators may come
	__wait_after = 0;
	__told = [];                // refused peers we already told the game about
	__late = [];                // simulated network: [time, peer, buffer, size]
	__network = undefined;
	__packet = buffer_create(256, buffer_grow, 1);
	__need_flush = false;
	__carry = 0;
	__update_at = -1;
	__alive = true;
	__n_rollbacks = 0; __n_replayed = 0; __n_deepest = 0; __n_stalls = 0; __n_waits = 0; __n_desyncs = 0;
	__bytes_out = 0; __bytes_in = 0; __packets_out = 0; __packets_in = 0;

	// ---- players and peers
	__local = [];
	__peers = [];
	if (__spectating)
	{
		if (__sync_test > 0) throw "rollnet: a spectator can't run the sync test";
		array_push(__peers, __new_peer(_o.spectate, 2));
	}
	else
	{
		for (var _i = 0; _i < __count; _i++)
		{
			var _p = _players[_i];
			if (_p == ROLLNET_LOCAL) { array_push(__local, _i); continue; }
			if (_p == undefined) throw "rollnet: players[" + string(_i) + "] is undefined";
			var _peer = (_p == ROLLNET_ANYONE) ? undefined : __find_peer(_p);
			if (_peer == undefined) { _peer = __new_peer(_p, 0); array_push(__peers, _peer); }
			array_push(_peer.players, _i);
		}
		if (array_length(__local) == 0) throw "rollnet: players needs at least one ROLLNET_LOCAL (or use spectate)";
		if (__sync_test > 0 && array_length(__peers) > 0) throw "rollnet: in the sync test every player must be ROLLNET_LOCAL";
	}
	if ((array_length(__peers) > 0 || __spectators_max > 0) && !is_callable(__fn_send)) throw "rollnet: send must be a function";
	__poll_at = __now();
	__simulate_network(_o[$ "network"]);
}
