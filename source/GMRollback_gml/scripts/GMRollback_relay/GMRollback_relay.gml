// GMRollback: a transport for browsers (and everything else) over a WebSocket, through the small relay in tools/relay.
//
// Browsers can't open UDP ports, so both players connect to a relay and it passes the packets on. A WebSocket never loses packets, but a
// lost one holds back the ones behind it: expect more deep rollbacks than with UDP on bad networks.
//
// Messages: we send a room name first. The relay answers [255, our place, how many are here] now and whenever somebody comes or goes.
// After that every message is [the other's place, packet]; the relay writes the sender's place there.

enum RollnetRelayState { Connecting, Waiting, Ready, Closed }

/// Joins a room. Its places are 0, 1, 2...: use them as the peers and as the player order.
/// @param {string} url          "ws://address" or "wss://name"
/// @param {real} port
/// @param {string} room         the same text for everybody in the match
/// @param {real} places         when so many are here, on_ready is called
/// @param {function} on_ready   gets our place
/// @param {function} [on_closed]   the connection is gone
function rollnet_relay_open(_url, _port, _room, _places, _on_ready, _on_closed = undefined)
{
	var _r = {
		socket: network_create_socket(string_pos("wss://", _url) == 1 ? network_socket_wss : network_socket_ws),
		state: RollnetRelayState.Connecting, room: string(_room), places: _places, place: -1, present: 0,
		on_ready: _on_ready, on_closed: _on_closed, sessions: [], out: buffer_create(256, buffer_grow, 1)
	};
	if (_r.socket < 0) { _r.state = RollnetRelayState.Closed; return _r; }
	network_connect_raw_async(_r.socket, _url, _port);
	return _r;
}

/// The function for the option `send`. Peers are the places in the room.
function rollnet_relay_sender(_relay)
{
	return method(_relay, function(_peer, _buffer, _size)
	{
		if (state != RollnetRelayState.Ready) return;
		if (buffer_get_size(out) < _size + 1) buffer_resize(out, _size + 1);
		buffer_seek(out, buffer_seek_start, 0);
		buffer_write(out, buffer_u8, _peer);
		buffer_copy(_buffer, 0, _size, out, 1);
		buffer_seek(out, buffer_seek_start, _size + 1);
		network_send_raw(socket, out, _size + 1, network_send_binary);
	});
}

/// `players` for rollnet_create: ROLLNET_LOCAL at our place, the others by their number
function rollnet_relay_players(_relay)
{
	var _list = array_create(_relay.places, 0);
	for (var _i = 0; _i < _relay.places; _i++) _list[_i] = _i == _relay.place ? ROLLNET_LOCAL : _i;
	return _list;
}

function rollnet_relay_attach(_relay, _session) { array_push(_relay.sessions, _session); }

/// Call in the Async Networking event. True when it was about this relay.
function rollnet_relay_async(_relay)
{
	if (_relay == undefined || _relay.state == RollnetRelayState.Closed) return false;
	var _type = async_load[? "type"];
	if (async_load[? "id"] != _relay.socket && (async_load[? "socket"] ?? -2) != _relay.socket) return false;
	if (_type == network_type_non_blocking_connect || _type == network_type_connect)
	{
		if (!(async_load[? "succeeded"] ?? true)) { __rollnet_relay_gone(_relay); return true; }
		if (_relay.state != RollnetRelayState.Connecting) return true;
		_relay.state = RollnetRelayState.Waiting;
		buffer_seek(_relay.out, buffer_seek_start, 0);
		buffer_write(_relay.out, buffer_text, _relay.room);
		network_send_raw(_relay.socket, _relay.out, buffer_tell(_relay.out), network_send_binary);
		return true;
	}
	if (_type == network_type_disconnect) { __rollnet_relay_gone(_relay); return true; }
	if (_type != network_type_data) return false;
	var _b = async_load[? "buffer"], _size = async_load[? "size"];
	if (_size < 1) return true;
	buffer_seek(_b, buffer_seek_start, 0);
	var _from = buffer_read(_b, buffer_u8);
	if (_from == 255)
	{
		if (_size < 3) return true;
		_relay.place = buffer_read(_b, buffer_u8);
		_relay.present = buffer_read(_b, buffer_u8);
		if (_relay.state == RollnetRelayState.Waiting && _relay.present >= _relay.places)
		{
			_relay.state = RollnetRelayState.Ready;
			_relay.on_ready(_relay.place);
		}
		return true;
	}
	for (var _i = 0; _i < array_length(_relay.sessions); _i++) if (rollnet_receive(_relay.sessions[_i], _from, _b, _size - 1, 1)) return true;
	return true;
}

function __rollnet_relay_gone(_relay)
{
	if (_relay.state == RollnetRelayState.Closed) return;
	rollnet_relay_close(_relay);
	if (is_callable(_relay.on_closed)) _relay.on_closed();
}

function rollnet_relay_close(_relay)
{
	if (_relay == undefined || _relay.state == RollnetRelayState.Closed) return;
	_relay.state = RollnetRelayState.Closed;
	if (_relay.socket >= 0) network_destroy(_relay.socket);
	buffer_delete(_relay.out);
	_relay.sessions = [];
}
