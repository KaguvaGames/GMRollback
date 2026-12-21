// GMRollback: what the devices say to each other, and when. The other half of the session (__RollnetSession in GMRollback).
// The format is in docs/PROTOCOL.md. Every packet repeats what the other side has not confirmed yet, so lost, late, doubled and
// reordered packets need no special care.

#macro __ROLLNET_MAGIC 183
#macro __ROLLNET_FORMAT 16          // format version 1 in the high half of the second byte
#macro __ROLLNET_HELLO 1
#macro __ROLLNET_INPUT 2
#macro __ROLLNET_BYE 3
#macro __ROLLNET_WATCH 4
#macro __ROLLNET_WATCH_ACK 5
#macro __ROLLNET_PACKET_MAX 1100    // stays under what every network passes on in one piece

function __RollnetPackets() constructor
{
	// ---------------------------------------------------------------- time

	static __poll = function()
	{
		if (!__alive) return;
		var _now = __now(), _pause = _now - __poll_at;
		__poll_at = _now;
		__send_late(_now);
		if (state == RollnetState.Ended) return;

		var _everybody = true;
		for (var _i = 0; _i < array_length(__peers); _i++)
		{
			var _q = __peers[_i];
			if (_q.gone) continue;
			if (!_q.connected)
			{
				if (_q.kind != 1) _everybody = false;
				if (_q.address != ROLLNET_ANYONE && _now - _q.hello_at >= 100) __send_hello(_q, _now);
				if (_q.kind != 1) continue;
			}
			// when this game stood still, its packets are still waiting to be read: that is not the other's silence
			if (_pause > 250) _q.heard_at = min(_now, _q.heard_at + _pause - 250);
			var _silent = _now - _q.heard_at;
			if (_silent > __timeout_ms)
			{
				__send_bye(_q.address, RollnetReason.Removed);
				__drop(_q, RollnetReason.Timeout);
				if (!__alive || state == RollnetState.Ended) return;
				continue;
			}
			if (_q.kind != 1 && !_q.quiet && _silent > __interrupt_ms)
			{
				_q.quiet = true;
				__tell(RollnetEvent.PeerInterrupted, { player: array_length(_q.players) > 0 ? _q.players[0] : -1, silent_ms: _silent });
				if (!__alive || state == RollnetState.Ended) return;
			}
			if (_q.connected && _now - _q.sent_at > 100) __send_to(_q);
		}
		if (_everybody && state == RollnetState.Connecting)
		{
			state = RollnetState.Running;
			__tell(RollnetEvent.Started, { seed: __seed });
		}
	}

	// ---------------------------------------------------------------- sending

	/// Every packet leaves here, through the simulated network when there is one
	static __post = function(_address)
	{
		var _size = buffer_tell(__packet);
		__packets_out++;
		__bytes_out += _size;
		if (__network == undefined) { __fn_send(_address, __packet, _size); return; }
		var _n = __network;
		var _copies = rollnet_rng_next(_n.rng) < _n.duplicate ? 2 : 1;
		repeat (_copies)
		{
			if (rollnet_rng_next(_n.rng) < _n.loss) continue;
			var _b = buffer_create(_size, buffer_fixed, 1);
			buffer_copy(__packet, 0, _size, _b, 0);
			array_push(__late, [__now() + _n.lag + rollnet_rng_next(_n.rng) * _n.jitter, _address, _b, _size]);
		}
	}

	static __send_late = function(_now)
	{
		var _n = array_length(__late);
		if (_n == 0) return;
		var _keep = [], _due = [];
		for (var _i = 0; _i < _n; _i++) array_push(__late[_i][0] <= _now ? _due : _keep, __late[_i]);
		__late = _keep;
		array_sort(_due, function(_a, _b) { return sign(_a[0] - _b[0]); });
		for (var _i = 0; _i < array_length(_due); _i++)
		{
			__fn_send(_due[_i][1], _due[_i][2], _due[_i][3]);
			buffer_delete(_due[_i][2]);
		}
	}

	static __simulate_network = function(_o)
	{
		if (_o == undefined) { __network = undefined; return; }
		__network = {
			lag: max(0, _o[$ "lag"] ?? 0), jitter: max(0, _o[$ "jitter"] ?? 0), loss: clamp(_o[$ "loss"] ?? 0, 0, 1),
			duplicate: clamp(_o[$ "duplicate"] ?? 0, 0, 1), rng: rollnet_rng(_o[$ "seed"] ?? __nonce)
		};
	}

	static __start_packet = function(_kind)
	{
		buffer_seek(__packet, buffer_seek_start, 0);
		buffer_write(__packet, buffer_u8, __ROLLNET_MAGIC);
		buffer_write(__packet, buffer_u8, __ROLLNET_FORMAT + _kind);
		buffer_write(__packet, buffer_u32, __nonce);
	}

	static __send_hello = function(_q, _now)
	{
		_q.hello_at = _now;
		_q.sent_at = _now;
		__start_packet(__ROLLNET_HELLO);
		buffer_write(__packet, buffer_u32, _q.nonce);           // "I heard this one of yours"
		buffer_write(__packet, buffer_u32, __match);
		buffer_write(__packet, buffer_u32, __config);
		buffer_write(__packet, buffer_u8, __spectating ? 255 : __local[0]);
		buffer_write(__packet, buffer_u8, _q.connected ? 1 : 0);
		buffer_write(__packet, buffer_u32, __seed);
		buffer_write(__packet, buffer_u8, string_byte_length(__info));
		buffer_write(__packet, buffer_text, __info);
		__post(_q.address);
	}

	static __send_bye = function(_address, _reason)
	{
		if (_address == ROLLNET_ANYONE) return;
		__start_packet(__ROLLNET_BYE);
		buffer_write(__packet, buffer_u32, __match);
		buffer_write(__packet, buffer_u8, _reason);
		__post(_address);
	}

	static __send_all = function()
	{
		for (var _i = 0; _i < array_length(__peers); _i++) if (__peers[_i].connected && !__peers[_i].gone) __send_to(__peers[_i]);
	}

	static __send_to = function(_q)
	{
		if (_q.kind == 0) __send_inputs(_q);
		else if (_q.kind == 1) __send_watch(_q);
		else { __head(_q, __ROLLNET_WATCH_ACK); buffer_write(__packet, buffer_s32, __last[0]); __post(_q.address); }
	}

	/// The start of the packets of a running match: their number, and what the other side needs to measure the ping
	static __head = function(_q, _kind)
	{
		var _now = __now();
		_q.sent_at = _now;
		_q.seq_out++;
		__start_packet(_kind);
		buffer_write(__packet, buffer_u32, _q.seq_out);
		buffer_write(__packet, buffer_u16, floor(_now) % 65536);
		buffer_write(__packet, buffer_u16, _q.stamp);
		buffer_write(__packet, buffer_u16, _q.stamp_at < 0 ? 65535 : min(65534, floor(_now - _q.stamp_at)));
	}

	static __write_checksum = function()
	{
		var _n = array_length(__checks);
		buffer_write(__packet, buffer_s32, _n > 0 ? __checks[_n - 1][0] : -1);
		buffer_write(__packet, buffer_u32, _n > 0 ? __checks[_n - 1][1] : 0);
	}

	static __write_value = function(_v)
	{
		if (!__many) { buffer_write(__packet, __types[0], _v); return; }
		for (var _i = 0; _i < array_length(__types); _i++) buffer_write(__packet, __types[_i], _v[_i]);
	}

	/// To another player's device: our inputs that it has not confirmed, and what we have of everybody
	static __send_inputs = function(_q)
	{
		__head(_q, __ROLLNET_INPUT);
		buffer_write(__packet, buffer_s32, __frame);
		buffer_write(__packet, buffer_s16, clamp(floor(_q.ahead_here * 16 + 0.5), -32000, 32000));
		for (var _p = 0; _p < __count; _p++)
		{
			buffer_write(__packet, buffer_u8, __gone[_p] ? 1 : 0);
			buffer_write(__packet, buffer_s32, __gone[_p] ? __cut[_p] : __last[_p]);
		}
		__write_checksum();
		var _n = array_length(__local), _from = _q.acked + 1, _to = __last[__local[0]];
		for (var _i = 1; _i < _n; _i++) _to = min(_to, __last[__local[_i]]);
		_from = max(_from, _to - __ROLLNET_RING + 1);
		buffer_write(__packet, buffer_s32, _from);
		// runs of frames with the same input: [how many, one input per local player]
		while (_from <= _to && buffer_tell(__packet) + 1 + _n * __input_bytes <= __ROLLNET_PACKET_MAX)
		{
			var _run = 1, _at = _from % __ROLLNET_RING;
			while (_run < 255 && _from + _run <= _to)
			{
				var _next = (_from + _run) % __ROLLNET_RING, _same = true;
				for (var _i = 0; _i < _n && _same; _i++) _same = __rollnet_same(__real[__local[_i]][_at], __real[__local[_i]][_next]);
				if (!_same) break;
				_run++;
			}
			buffer_write(__packet, buffer_u8, _run);
			for (var _i = 0; _i < _n; _i++) __write_value(__real[__local[_i]][_at]);
			_from += _run;
		}
		__post(_q.address);
	}

	/// To a spectator: everybody's inputs of the frames that are certain
	static __send_watch = function(_q)
	{
		__head(_q, __ROLLNET_WATCH);
		buffer_write(__packet, buffer_s32, __frame);
		for (var _p = 0; _p < __count; _p++) buffer_write(__packet, buffer_s32, __gone[_p] ? __cut[_p] : -2);
		__write_checksum();
		var _from = _q.acked + 1, _to = array_length(__history) - 1;
		// a cut can still change while others don't agree on it: the frames we send are all before that
		buffer_write(__packet, buffer_s32, _from);
		while (_from <= _to && buffer_tell(__packet) + 1 + __count * __input_bytes <= __ROLLNET_PACKET_MAX)
		{
			var _row = __history[_from], _run = 1;
			while (_run < 255 && _from + _run <= _to)
			{
				var _other = __history[_from + _run], _same = true;
				for (var _p = 0; _p < __count && _same; _p++) _same = __rollnet_same(_row[_p], _other[_p]);
				if (!_same) break;
				_run++;
			}
			buffer_write(__packet, buffer_u8, _run);
			for (var _p = 0; _p < __count; _p++) __write_value(_row[_p]);
			_from += _run;
		}
		__post(_q.address);
	}

	// ---------------------------------------------------------------- receiving

	static __receive = function(_address, _b, _size, _offset)
	{
		if (!__alive || _size < 6 || !buffer_exists(_b)) return false;
		var _tell = buffer_tell(_b);
		buffer_seek(_b, buffer_seek_start, _offset);
		var _ours = buffer_read(_b, buffer_u8) == __ROLLNET_MAGIC;
		if (_ours)
		{
			var _kind = buffer_read(_b, buffer_u8) - __ROLLNET_FORMAT;
			if (_kind >= __ROLLNET_HELLO && _kind <= __ROLLNET_WATCH_ACK)
			{
				__packets_in++;
				__bytes_in += _size;
				__read(_address, _kind, buffer_read(_b, buffer_u32), _b, _offset + _size);
			}
			else _ours = false;
		}
		if (buffer_exists(_b)) buffer_seek(_b, buffer_seek_start, _tell);
		return _ours;
	}

	static __read = function(_address, _kind, _nonce, _b, _end)
	{
		if (_kind == __ROLLNET_HELLO) { __read_hello(_address, _nonce, _b, _end); return; }
		var _q = __find_peer(_address);
		if (_q == undefined || _nonce == 0) return;
		if (_kind == __ROLLNET_BYE)
		{
			if (_end - buffer_tell(_b) < 5) return;
			if (buffer_read(_b, buffer_u32) != __match || (_q.nonce != _nonce && _q.nonce != 0)) return;
			var _reason = buffer_read(_b, buffer_u8);
			if (_q.gone || state == RollnetState.Ended) return;
			if (_reason == RollnetReason.Left) __drop(_q, _reason);
			else if (_q.kind == 1) __drop(_q, RollnetReason.Left);
			else __end(_reason);                                    // it says that we are out
			return;
		}
		if (_q.nonce != _nonce) return;                             // from an older match
		if (_q.gone || state == RollnetState.Ended)
		{
			if (_q.gone && _q.reason == RollnetReason.Timeout) __send_bye(_address, RollnetReason.Removed);
			else if (state == RollnetState.Ended) __send_bye(_address, RollnetReason.Left);
			return;
		}
		if (_kind == __ROLLNET_INPUT && _q.kind == 0) __read_input(_q, _b, _end);
		else if (_kind == __ROLLNET_WATCH && _q.kind == 2) __read_watch(_q, _b, _end);
		else if (_kind == __ROLLNET_WATCH_ACK && _q.kind == 1)
		{
			if (!__read_head(_q, _b, _end, 4)) return;
			_q.acked = clamp(buffer_read(_b, buffer_s32), _q.acked, array_length(__history) - 1);
		}
	}

	static __refuse = function(_address, _reason, _answer)
	{
		if (_answer != RollnetReason.None) __send_bye(_address, _answer);
		for (var _i = 0; _i < array_length(__told); _i++) if (__told[_i][0] == _address && __told[_i][1] == _reason) return;
		if (array_length(__told) >= 16) return;
		array_push(__told, [_address, _reason]);
		__tell(RollnetEvent.Refused, { peer: _address, reason: _reason });
	}

	static __read_hello = function(_address, _nonce, _b, _end)
	{
		if (_end - buffer_tell(_b) < 19 || _nonce == 0) return;
		var _echo = buffer_read(_b, buffer_u32), _match = buffer_read(_b, buffer_u32), _config = buffer_read(_b, buffer_u32);
		var _player = buffer_read(_b, buffer_u8), _done = buffer_read(_b, buffer_u8), _seed = buffer_read(_b, buffer_u32), _length = buffer_read(_b, buffer_u8);
		if (_length > 200 || _end - buffer_tell(_b) != _length || state == RollnetState.Ended) return;

		var _q = __find_peer(_address);
		if (_match != __match) { __refuse(_address, RollnetReason.OtherMatch, RollnetReason.None); return; }
		if (_config != __config) { __refuse(_address, RollnetReason.OtherVersion, RollnetReason.None); return; }
		if (_q == undefined && _player == 255)
		{
			if (__spectators_max == 0) return;
			var _n = 0;
			for (var _i = 0; _i < array_length(__peers); _i++) if (__peers[_i].kind == 1 && !__peers[_i].gone) _n++;
			if (_n >= __spectators_max) { __refuse(_address, RollnetReason.Full, RollnetReason.Full); return; }
			_q = __new_peer(_address, 1);
			_q.heard_at = __now();
			array_push(__peers, _q);
		}
		if (_q == undefined)
		{
			// a place that waits for whoever comes
			for (var _i = 0; _i < array_length(__peers) && _q == undefined; _i++)
				if (__peers[_i].address == ROLLNET_ANYONE && __peers[_i].players[0] == _player) _q = __peers[_i];
			if (_q == undefined) { __refuse(_address, state == RollnetState.Running ? RollnetReason.Full : RollnetReason.WrongPlayer, RollnetReason.None); return; }
			_q.address = _address;
		}
		if (_q.kind == 0 && _q.players[0] != _player) { __refuse(_address, RollnetReason.WrongPlayer, RollnetReason.None); return; }
		if (_q.nonce != 0 && _q.nonce != _nonce && _q.connected)
		{
			if (_q.kind == 1) { _q.nonce = 0; _q.connected = false; _q.acked = -1; _q.seq_in = 0; _q.gone = false; }     // a spectator may start over
			else { __send_bye(_address, RollnetReason.AlreadyRunning); return; }
		}
		if (_q.gone)
		{
			if (_q.kind != 1) { __send_bye(_address, RollnetReason.Removed); return; }
			_q.gone = false; _q.connected = false; _q.acked = -1; _q.seq_in = 0;
		}
		_q.nonce = _nonce;
		var _text = "";
		if (_length > 0)
		{
			var _copy = buffer_create(_length + 1, buffer_fixed, 1);
			repeat (_length) buffer_write(_copy, buffer_u8, buffer_read(_b, buffer_u8));
			buffer_write(_copy, buffer_u8, 0);
			buffer_seek(_copy, buffer_seek_start, 0);
			_text = buffer_read(_copy, buffer_string);
			buffer_delete(_copy);
		}
		_q.info = _text;
		if ((_player == 0 || _q.kind == 2) && !_q.connected) __seed = _seed;       // player 0's number is everybody's
		_q.heard_at = __now();
		if (_echo == __nonce) __connect(_q);
		if (!_done && __alive && __now() - _q.hello_at >= 15) __send_hello(_q, __now());
	}

	static __connect = function(_q)
	{
		if (_q.connected) return;
		_q.connected = true;
		_q.heard_at = __now();
		if (_q.kind == 1) __tell(RollnetEvent.SpectatorJoined, { peer: _q.address, info: _q.info });
		else __tell(RollnetEvent.PeerConnected, { player: array_length(_q.players) > 0 ? _q.players[0] : -1, info: _q.info });
	}

	/// Reads what __head wrote. False: too short or not newer than what we have
	static __read_head = function(_q, _b, _end, _more)
	{
		if (_end - buffer_tell(_b) < 10 + _more) return false;
		var _seq = buffer_read(_b, buffer_u32), _stamp = buffer_read(_b, buffer_u16), _echo = buffer_read(_b, buffer_u16), _held = buffer_read(_b, buffer_u16);
		var _now = __now();
		_q.heard_at = _now;
		if (!_q.connected) __connect(_q);           // it only sends these after it heard our hello
		if (!__alive || state == RollnetState.Ended) return false;
		if (_q.quiet)
		{
			_q.quiet = false;
			__tell(RollnetEvent.PeerResumed, { player: array_length(_q.players) > 0 ? _q.players[0] : -1 });
			if (!__alive || state == RollnetState.Ended) return false;
		}
		_q.arrived++;
		if (_seq <= _q.seq_in)
		{
			if (_seq < _q.seq_in && _q.lost > 0) _q.lost--;     // late, not lost (a doubled packet counts here too)
			return false;
		}
		_q.lost += _seq - _q.seq_in - 1;
		_q.seq_in = _seq;
		_q.stamp = _stamp;
		_q.stamp_at = _now;
		if (_held != 65535)
		{
			var _trip = (floor(_now) % 65536 - _echo - _held + 131072) % 65536;
			if (_trip < 20000)
			{
				_q.jitter = _q.trip < 0 ? 0 : _q.jitter * 0.9 + abs(_trip - _q.trip) * 0.1;
				_q.trip = _q.trip < 0 ? _trip : _q.trip * 0.9 + _trip * 0.1;
			}
		}
		return true;
	}

	static __read_value = function(_b)
	{
		if (!__many) return buffer_read(_b, __types[0]);
		var _n = array_length(__types), _v = array_create(_n, 0);
		for (var _i = 0; _i < _n; _i++) _v[_i] = buffer_read(_b, __types[_i]);
		return _v;
	}

	static __read_input = function(_q, _b, _end)
	{
		if (!__read_head(_q, _b, _end, 4 + 2 + 5 * __count + 8 + 4)) return;
		var _frame = buffer_read(_b, buffer_s32), _ahead = buffer_read(_b, buffer_s16) / 16;
		var _rumor = false;
		for (var _p = 0; _p < __count; _p++)
		{
			var _left = buffer_read(_b, buffer_u8) == 1, _last = buffer_read(_b, buffer_s32);
			_q.last[_p] = _left ? _last : max(_q.last[_p], _last);
			_q.left[_p] = _left;
			if (_left) _rumor = true;
		}
		var _acked = __ROLLNET_FAR;
		for (var _i = 0; _i < array_length(__local); _i++) _acked = min(_acked, _q.last[__local[_i]]);
		_q.acked = clamp(_acked, _q.acked, __last[__local[0]]);
		var _check = buffer_read(_b, buffer_s32), _checksum = buffer_read(_b, buffer_u32);

		// its inputs: only the ones that follow what we have
		var _f = buffer_read(_b, buffer_s32), _n = array_length(_q.players), _values = array_create(_n, 0);
		if (_f < 0) return;
		while (_end - buffer_tell(_b) >= 1 + _n * __input_bytes)
		{
			var _run = buffer_read(_b, buffer_u8);
			for (var _i = 0; _i < _n; _i++) _values[_i] = __read_value(_b);
			for (var _k = 0; _k < _run; _k++)
			{
				if (_f == __last[_q.players[0]] + 1 && _f < __frame + 128)
				{
					for (var _i = 0; _i < _n; _i++)
					{
						var _p = _q.players[_i], _at = _f % __ROLLNET_RING;
						__real[_p][_at] = _values[_i];
						__last[_p] = _f;
						if (_f < __frame && !__rollnet_same(__used[_p][_at], _values[_i])) __bad = min(__bad, _f);
					}
				}
				_f++;
			}
		}

		// who runs ahead? Both sides guess the other's frame now; half of the difference has no error from the ping
		if (state == RollnetState.Running && _q.trip >= 0)
		{
			var _mine = __frame - (_frame + _q.trip * 0.0005 * __fps);
			_q.ahead_here = _q.ahead_known ? _q.ahead_here + (_mine - _q.ahead_here) * 0.1 : _mine;
			_q.ahead_there = _q.ahead_known ? _q.ahead_there + (_ahead - _q.ahead_there) * 0.1 : _ahead;
			_q.ahead_known = true;
		}
		__heard_check(_q, _check, _checksum);
		if (_rumor && __alive) __hear_who_left(_q);
	}

	/// Another device says that players left: everybody must cut their input at the same frame, the lowest one anybody has
	static __hear_who_left = function(_q)
	{
		for (var _i = 0; _i < array_length(__local); _i++)
		{
			if (_q.left[__local[_i]]) { __end(RollnetReason.Removed); return; }
		}
		for (var _p = 0; _p < __count; _p++)
		{
			if (!_q.left[_p]) continue;
			if (!__gone[_p])
			{
				for (var _i = 0; _i < array_length(__peers); _i++)
				{
					if (__peers[_i].kind != 0 || !array_contains(__peers[_i].players, _p)) continue;
					__drop(__peers[_i], RollnetReason.Timeout, _q.last);
					if (!__alive || state == RollnetState.Ended) return;
				}
			}
			else if (_q.last[_p] < __cut[_p])
			{
				__cut[_p] = _q.last[_p];
				if (__cut[_p] + 1 < __frame) __bad = min(__bad, max(0, __cut[_p] + 1));
			}
		}
	}

	static __read_watch = function(_q, _b, _end)
	{
		if (!__read_head(_q, _b, _end, 4 + 4 * __count + 8 + 4)) return;
		buffer_read(_b, buffer_s32);
		for (var _p = 0; _p < __count; _p++)
		{
			var _cut = buffer_read(_b, buffer_s32);
			if (_cut > -2 && !__gone[_p])
			{
				__gone[_p] = true;
				__cut[_p] = _cut;
				__tell(RollnetEvent.PlayerLeft, { player: _p, reason: RollnetReason.Left, frame: _cut });
				if (!__alive || state == RollnetState.Ended) return;
			}
			else if (_cut > -2) __cut[_p] = min(__cut[_p], _cut);
		}
		var _check = buffer_read(_b, buffer_s32), _checksum = buffer_read(_b, buffer_u32), _f = buffer_read(_b, buffer_s32);
		if (_f < 0) return;
		var _values = array_create(__count, 0);
		while (_end - buffer_tell(_b) >= 1 + __count * __input_bytes)
		{
			var _run = buffer_read(_b, buffer_u8);
			for (var _p = 0; _p < __count; _p++) _values[_p] = __read_value(_b);
			for (var _k = 0; _k < _run; _k++)
			{
				if (_f == __last[0] + 1 && _f < __frame + __ROLLNET_RING - 2)
				{
					for (var _p = 0; _p < __count; _p++) { __real[_p][_f % __ROLLNET_RING] = _values[_p]; __last[_p] = _f; }
				}
				_f++;
			}
		}
		__heard_check(_q, _check, _checksum);
	}
}
