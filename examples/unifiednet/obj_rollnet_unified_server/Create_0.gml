// The server of the example: child of obj_unified_net_server.

seats = array_create(ROLLNET_UNIFIED_PLACES, undefined);        // place -> socket
started = false;
rollnet_tx = buffer_create(ROLLNET_UNIFIED_BIGGEST + 8, buffer_fixed, 1);

seat_of = function(_socket)
{
	for (var _i = 0; _i < ROLLNET_UNIFIED_PLACES; _i++) if (seats[_i] == _socket) return _i;
	return -1;
};

/// A short message: an action and one number
tell = function(_socket, _action, _value)
{
	buffer_seek(rollnet_tx, buffer_seek_start, 0);
	buffer_write(rollnet_tx, buffer_u8, _action);
	buffer_write(rollnet_tx, buffer_u8, _value);
	unified_net_send_to_client(_socket, rollnet_tx, buffer_tell(rollnet_tx), UNIFIED_SEND.RELIABLE);
};

unified_net_callback_socket_connected = function(_socket)
{
	var _place = started ? -1 : seat_of(undefined);
	if (_place < 0) { tell(_socket, rollnet_unified_actions.full, 0); return; }
	seats[_place] = _socket;
	if (seat_of(undefined) >= 0) return;
	started = true;
	for (var _i = 0; _i < ROLLNET_UNIFIED_PLACES; _i++) tell(seats[_i], rollnet_unified_actions.seat, _i);
};

unified_net_callback_socket_disconnected = function(_socket)
{
	var _place = seat_of(_socket);
	if (_place < 0) return;
	seats[_place] = undefined;
	if (!started) return;
	var _left = 0;
	for (var _i = 0; _i < ROLLNET_UNIFIED_PLACES; _i++) if (seats[_i] != undefined) { tell(seats[_i], rollnet_unified_actions.left, _place); _left++; }
	if (_left == 0) started = false;        // the next players may come
};

unified_net_callback_data = function(_type, _socket, _buff, _len)
{
	buffer_seek(_buff, buffer_seek_start, 0);
	if (_len < 3 || _len > ROLLNET_UNIFIED_BIGGEST || buffer_read(_buff, buffer_u8) != rollnet_unified_actions.packet) return;
	var _from = seat_of(_socket), _to = buffer_read(_buff, buffer_u8);
	if (!started || _from < 0 || _to >= ROLLNET_UNIFIED_PLACES || _to == _from || seats[_to] == undefined) return;
	buffer_seek(rollnet_tx, buffer_seek_start, 0);
	buffer_write(rollnet_tx, buffer_u8, rollnet_unified_actions.packet);
	buffer_write(rollnet_tx, buffer_u8, _from);
	rollnet_unified_copy(_buff, _len - 2, rollnet_tx);
	// never reliable: a late input is worth nothing, and the next packet has it again
	unified_net_send_to_client(seats[_to], rollnet_tx, buffer_tell(rollnet_tx), UNIFIED_SEND.UNRELIABLE_NO_NAGLE);
};

event_inherited();
