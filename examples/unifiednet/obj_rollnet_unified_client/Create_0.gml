// A player of the example: child of obj_unified_net_client. The game is GMRollback's demo game (scr_game); put your own in start_match.

session = undefined;
game = undefined;
place = -1;
problem = "";
rollnet_tx = buffer_create(ROLLNET_UNIFIED_BIGGEST + 8, buffer_fixed, 1);
if (!variable_instance_exists(id, "read_keys")) read_keys = function()
{
	return (keyboard_check(vk_left) ? Key.Left : 0) | (keyboard_check(vk_right) ? Key.Right : 0) | (keyboard_check(vk_up) ? Key.Up : 0)
		| (keyboard_check(vk_down) ? Key.Down : 0) | (keyboard_check(vk_space) ? Key.Dash : 0);
};

start_match = function(_place)
{
	place = _place;
	var _players = [];
	for (var _i = 0; _i < ROLLNET_UNIFIED_PLACES; _i++) _players[_i] = _i == _place ? ROLLNET_LOCAL : _i;     // peers are the places
	game = new SparkGame(ROLLNET_UNIFIED_PLACES, 1);
	if (session != undefined) rollnet_destroy(session);
	session = rollnet_create({
		players: _players,
		// method(id, ...): these functions belong to this instance, not to the struct of options
		save: method(id, function(_b) { game.save(_b); }),
		load: method(id, function(_b) { game.load(_b); }),
		step: method(id, function(_inputs) { game.step(_inputs, session); }),
		send: method(id, function(_peer, _b, _size)
		{
			buffer_seek(rollnet_tx, buffer_seek_start, 0);
			buffer_write(rollnet_tx, buffer_u8, rollnet_unified_actions.packet);
			buffer_write(rollnet_tx, buffer_u8, _peer);
			buffer_copy(_b, 0, _size, rollnet_tx, 2);
			unified_net_send(rollnet_tx, _size + 2, UNIFIED_SEND.UNRELIABLE_NO_NAGLE);
		}),
		on_event: method(id, function(_e)
		{
			if (_e.event == RollnetEvent.Started) game = new SparkGame(ROLLNET_UNIFIED_PLACES, _e.seed);
			if (_e.event == RollnetEvent.Desync) problem = "The two games differ at frame " + string(_e.frame);
			if (_e.event == RollnetEvent.PlayerLeft) problem = "Player " + string(_e.player + 1) + " left";
		})
	});
};

unified_net_callback_data = function(_buff, _len)
{
	buffer_seek(_buff, buffer_seek_start, 0);
	if (_len < 2) return;
	var _action = buffer_read(_buff, buffer_u8), _value = buffer_read(_buff, buffer_u8);
	switch (_action)
	{
		case rollnet_unified_actions.seat: start_match(_value); break;
		case rollnet_unified_actions.full: problem = "The match is full"; break;
		case rollnet_unified_actions.left: if (session != undefined) rollnet_remove_player(session, _value); break;
		case rollnet_unified_actions.packet: if (session != undefined) rollnet_receive(session, _value, _buff, _len - 2, 2); break;
	}
};

unified_net_callback_disconnected = function() { problem = "The connection is gone"; };

event_inherited();
