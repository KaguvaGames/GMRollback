// GMRollback: a ready transport over GameMaker's own UDP (Windows, macOS, Linux, Android, iOS; browsers have no UDP).
//
// It sends straight to an address: on the same network, to a server, or over the internet to a player whose port is open.
// It does not open routers and does not find players: a lobby or matchmaker has to give the addresses.

/// Opens a UDP port. undefined when it is taken, or in a browser.
/// @param {real} [port]   0: any free one (enough for the side that connects first)
function rollnet_udp_open(_port = 0)
{
	if (os_browser != browser_not_a_browser) return undefined;
	var _socket = _port > 0 ? network_create_socket_ext(network_socket_udp, _port) : network_create_socket(network_socket_udp);
	if (_socket < 0) return undefined;
	return { socket: _socket, port: _port, sessions: [], known: {} };
}

/// The function for the option `send`. Peers are texts "address:port", IPv4 (see rollnet_udp_address).
function rollnet_udp_sender(_udp)
{
	return method(_udp, function(_peer, _buffer, _size)
	{
		if (socket < 0) return;
		var _to = known[$ _peer];
		if (_to == undefined)
		{
			var _colon = string_last_pos(":", _peer), _digits = string_digits(string_delete(_peer, 1, _colon));
			if (_colon < 2 || _digits == "") return;
			_to = { ip: string_copy(_peer, 1, _colon - 1), port: real(_digits) };
			known[$ _peer] = _to;
		}
		network_send_udp_raw(socket, _to.ip, _to.port, _buffer, _size);
	});
}

/// The peer text of an address. Names ("game.example.com") become numbers here, because packets arrive from numbers. This can take a moment.
function rollnet_udp_address(_host, _port)
{
	_host = string_trim(_host);
	if (string_length(string_letters(_host)) > 0) { var _ip = network_resolve(_host); if (is_string(_ip) && _ip != "") _host = _ip; }
	return _host + ":" + string(floor(_port));
}

/// Packets that arrive go to these sessions
function rollnet_udp_attach(_udp, _session) { array_push(_udp.sessions, _session); }
function rollnet_udp_detach(_udp, _session)
{
	for (var _i = array_length(_udp.sessions) - 1; _i >= 0; _i--) if (_udp.sessions[_i] == _session) array_delete(_udp.sessions, _i, 1);
}

/// Call in the Async Networking event. True when it was a packet of ours.
function rollnet_udp_async(_udp)
{
	if (_udp == undefined || _udp.socket < 0 || async_load[? "type"] != network_type_data || async_load[? "id"] != _udp.socket) return false;
	var _ip = string(async_load[? "ip"]);
	if (string_pos("::ffff:", _ip) == 1) _ip = string_delete(_ip, 1, 7);
	var _peer = _ip + ":" + string(async_load[? "port"]), _buffer = async_load[? "buffer"], _size = async_load[? "size"];
	for (var _i = 0; _i < array_length(_udp.sessions); _i++)
		if (rollnet_receive(_udp.sessions[_i], _peer, _buffer, _size)) return true;
	return false;
}

function rollnet_udp_close(_udp)
{
	if (_udp == undefined || _udp.socket < 0) return;
	network_destroy(_udp.socket);
	_udp.socket = -1;
	_udp.sessions = [];
}
