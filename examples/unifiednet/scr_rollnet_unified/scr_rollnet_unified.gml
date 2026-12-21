// GMRollback over UnifiedNet: the messages between obj_rollnet_unified_client and obj_rollnet_unified_server.
// The server does not play. It gives everybody a place, and passes the players' packets on: with GameNetworkingSockets to programs,
// with WebSocket to browsers, or inside one program in local mode.

#macro ROLLNET_UNIFIED_PLACES 2         // players in a match (the same in the server's and the clients' build)
#macro ROLLNET_UNIFIED_BIGGEST 1200     // bytes: bigger packets are not ours

enum rollnet_unified_actions
{
	seat,       // server -> client: u8 place. Everybody is there: start
	full,       // server -> client: no place left
	left,       // server -> client: u8 place. This player's connection is gone
	packet      // u8 place (from a client: to whom; from the server: from whom), then a GMRollback packet
}

/// Copies the rest of a message behind what is already in _out. Byte by byte: buffers filled by an extension can't be used with
/// buffer_copy, and these packets are small (about 50 bytes).
function rollnet_unified_copy(_in, _count, _out)
{
	repeat (_count) buffer_write(_out, buffer_u8, buffer_read(_in, buffer_u8));
}
