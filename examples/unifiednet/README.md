# GMRollback over UnifiedNet / GameNetworkingSockets

An example, not part of the library: two players over UnifiedNet's client and server objects. The server gives out the places and passes the packets on. It works with every transport UnifiedNet has: GameNetworkingSockets (unreliable messages) for programs, WebSocket for browsers, and local mode inside one program.

- `scr_rollnet_unified`: the messages and one helper
- `obj_rollnet_unified_server`: child of `obj_unified_net_server`
- `obj_rollnet_unified_client`: child of `obj_unified_net_client`. It plays the demo's game; put yours into `start_match`

## Put it into a UnifiedNet project

1. Add `GMRollback`, `GMRollback_packets`, `GMRollback_state`, `GMRollback_math` and, for the demo's game, `scr_game`.
2. Add the script and the two objects of this folder.
3. Add the game to `games` in `unified_configs()`, with free ports and its own handshake:

```gml
rollnet: {
    type: "realtime", no_players_timeout: true, server: "<address>", port_udp: 27990, port_tcp: 37990, wss_link: "",
    rm_server: rm_rollnet_server, rm_client: rm_rollnet_client, obj_server: obj_rollnet_unified_server, obj_client: obj_rollnet_unified_client,
    handshake: {key: [82,79,76,7,113,5], accepted: [78,69,84,9]}, protocol_version: 1,
},
```

4. Local test: `var _server = instance_create_depth(0, 0, 0, obj_rollnet_unified_server, {local: true});` and two clients with `{local: true, local_server: _server}`. Give the second one its own `read_keys`.

## Why a server that only passes packets on?

It is the smallest step from UnifiedNet's client and server. The players need no open port, the server knows who is who (its handshake), and it sees every input, so it could also keep them, for replays or to check a result by playing them again. The price is the way through the server. With GameNetworkingSockets' P2P connections the same `send` / `rollnet_receive` pair works directly between two players.

Things to keep in mind here:

- Send with `UNIFIED_SEND.UNRELIABLE_NO_NAGLE`. Reliable messages queue up behind a lost one.
- Buffers that an extension filled can't be used with `buffer_copy`. `rollnet_receive` only reads, so the message can go in as it is, with the offset 2.
- The server never sends a packet for a player that it did not get from that player's own connection.

## Tested

2026-12-20, on a Mac: two programs, one hosting and playing (UnifiedNet's LOCAL transport), the other joined over GameNetworkingSockets (UDP, `lan_join`). 1200 frames, no desync, and the host is told when the other leaves. Never tried: a dedicated server, WebSocket players, WebRTC, P2P, an encrypted connection.

GameNetworkingSockets reports connections once per program, so don't run a UnifiedNet server and a GNS client in the same program to try this: the client's connection is never accepted. Use two programs, or the LOCAL transport.
