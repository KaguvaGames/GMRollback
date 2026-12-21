# GMRollback guide

1. [How it works](#1-how-it-works) · 2. [The smallest game](#2-the-smallest-game) · 3. [Writing the game so that it can go back](#3-writing-the-game-so-that-it-can-go-back) · 4. [Saving the state](#4-saving-the-state) · 5. [Options](#5-options) · 6. [Functions](#6-functions) · 7. [Events](#7-events) · 8. [Transports](#8-transports) · 9. [Finding desyncs](#9-finding-desyncs) · 10. [Tuning](#10-tuning) · 11. [Several players, spectators, people who leave](#11-several-players-spectators-people-who-leave) · 12. [What it does not do](#12-what-it-does-not-do)

## 1. How it works

Every device runs the whole game. Only the players' inputs travel. Your own input counts after a small delay (2 frames). The others' inputs arrive later than you need them, so the library guesses them ("they hold the same keys as before") and the game goes on without waiting. When the real input arrives and the guess was wrong, the library loads the state from before that frame and plays the frames again with the right input, all inside one frame of the screen.

It needs three things from the game: write its state to a buffer (`save`), take it back (`load`), and play one frame from the inputs alone (`step`).

## 2. The smallest game

Add the scripts `GMRollback`, `GMRollback_packets`, `GMRollback_state` and `GMRollback_math` to your project, and `GMRollback_udp` or `GMRollback_relay` if you want one of those transports.

```gml
/// Create
world = { ax: 100, ay: 200, bx: 500, by: 200 };

save = function(_buffer)  { rollnet_write_value(_buffer, world); };
load = function(_buffer)  { rollnet_read_value(_buffer, world); };
step = function(_inputs, _frame)
{
    // _inputs[player]: 1 = left, 2 = right
    world.ax += ((_inputs[0] & 2) ? 4 : 0) - ((_inputs[0] & 1) ? 4 : 0);
    world.bx += ((_inputs[1] & 2) ? 4 : 0) - ((_inputs[1] & 1) ? 4 : 0);
};
read_input = function() { return (keyboard_check(vk_left) ? 1 : 0) + (keyboard_check(vk_right) ? 2 : 0); };

udp = rollnet_udp_open(7788);
session = rollnet_create({
    players: [ROLLNET_LOCAL, ROLLNET_ANYONE],       // the guest has [rollnet_udp_address("<host's address>", 7788), ROLLNET_LOCAL]
    input: buffer_u8,
    save: save, load: load, step: step,
    send: rollnet_udp_sender(udp)
});
rollnet_udp_attach(udp, session);

/// Step
rollnet_update(session, read_input);

/// Async - Networking
rollnet_udp_async(udp);

/// Draw
draw_circle(world.ax, world.ay, 20, false);
draw_circle(world.bx, world.by, 20, false);

/// Clean Up
rollnet_destroy(session);
rollnet_udp_close(udp);
```

**Make the functions before the struct of options**, as above. A `function() { }` written directly inside `{ ... }` belongs to that struct, so `world` in it would be a field of the options. If you want them inside, wrap them: `save: method(id, function(_buffer) { ... })`.

The demo (`source/GMRollback_gml`) is a complete game: its rules are in `scr_game`, everything about rollback in the function `demo_match` in `scr_demo`.

## 3. Writing the game so that it can go back

`step` runs many times for the same frame. It must give the same result every time, and on every device.

- **Everything that matters is in the state.** If `step` reads a value that `save` does not write, the replay differs.
- **Only from `step`.** No Step events, alarms, `speed`, `path_start`, physics or collision events for things that matter: GameMaker runs those once a frame, outside of the replay. Move and check collisions by hand (`collision_*`, `place_meeting` or your own distances) inside `step`.
- **No `random()`, `irandom()`, `choose()`** in `step`. Use `rollnet_rng` and keep its two numbers in the state. Start it with `rollnet_seed(session)`, the same number on every device.
- **No clock**: not `delta_time`, `current_time`, `get_timer()`. Count frames.
- **No device**: not the keyboard, the window's size or the camera. Only `_inputs`.
- **Order.** `with (obj)` gives no promise about its order after instances were made and destroyed again. Use arrays, or `rollnet_world_each`.
- **Fractions.** `+ - * /` and `sqrt` give the same bits on every platform. `sin`, `cos`, `dsin`, `lengthdir_x`, `point_direction`, `power` don't: our self-test gets different last digits from GameMaker's own `dsin` and `point_direction` on Windows and on a Mac. For matches between different platforms use `rollnet_dsin`, `rollnet_dcos`, `rollnet_lengthdir_x/_y`, `rollnet_darctan2`, `rollnet_point_direction`, or whole numbers.
- **`x` and `y` of an instance** are 32-bit numbers in native builds and 64-bit ones in a browser. For matches between browsers and programs keep positions in fields of your own (`px`, `py`) and copy them to `x`, `y` for drawing.
- **Sounds and particles** would start again in every replay. Use `rollnet_once(session, "hit", function() { audio_play_sound(...); })`, or compare the state in Draw and play what changed.

What does not matter for the game (particles, camera shake, menus) can stay as it is, outside of `step`.

## 4. Saving the state

`save` runs once per frame and once per replayed frame, so its speed counts. Four ways, from fast to comfortable:

| Way | 200 things with 10 numbers each: save + load | Good for |
|---|---|---|
| `buffer_write` / `buffer_read` by hand | 0.6 ms | many things |
| `rollnet_write_fields` / `rollnet_read_fields` | 2.0 ms | a list of number fields |
| `rollnet_write_value` / `rollnet_read_value` | 7.7 ms | small states, any shape; the sync test names the wrong field |
| `rollnet_world_...` | about as `_fields` | instances that come and go |

Times: Windows PC (office-class, 2024.14 VM build). A frame at 60 fps has 16.7 ms. In a bad moment the library loads once and saves up to 8 times in one frame, so plan for *load + 8 × (save + step)*. The demo's state is 160 bytes: 0.006 ms to save. YYC builds are faster; we did not measure them.

**Any value**

```gml
save = function(_b) { rollnet_write_value(_b, world); };
load = function(_b) { rollnet_read_value(_b, world); };     // fills the same struct: references to it stay right
```

Numbers, texts, `true`/`false`, `undefined`, arrays and structs inside each other. Functions in structs are skipped. Instances, ds_ structures and buffers can't be saved this way.

**Fields**

```gml
fields = rollnet_fields(["px", "py", "vx", "vy", "hp"]);     // once
save = function(_b) { for (var i = 0; i < array_length(tanks); i++) rollnet_write_fields(_b, tanks[i], fields); };
load = function(_b) { for (var i = 0; i < array_length(tanks); i++) rollnet_read_fields(_b, tanks[i], fields); };
```

Structs or instances, numbers only.

**A world of instances**

```gml
world = rollnet_world_create([[obj_bullet, ["vx", "vy", "age"]], [obj_crate, ["hp"]]], "Instances");
save = function(_b) { rollnet_world_write(world, _b); };
load = function(_b) { rollnet_world_read(world, _b); };
// inside step:
rollnet_world_add(world, obj_bullet, _x, _y, { vx: 5, vy: 0 });
rollnet_world_each(world, obj_bullet, function(_bullet)
{
    _bullet.x += _bullet.vx;
    if (++_bullet.age > 90) rollnet_world_remove(world, _bullet);
});
```

When the game goes back to a time before a bullet existed, the bullet goes away; when it goes back to before one was destroyed, it comes back as a new instance. So don't keep an instance's id in the state: keep its number `rollnet_uid`.

Always write the same number of things in the same order as you read them. You can mix the ways in one buffer.

## 5. Options

`rollnet_create({ ... })`. It throws a text that says what is wrong.

| Option | Default | |
|---|---|---|
| `players` | | One entry per player, the same order on every device: `ROLLNET_LOCAL`, a peer (whatever your transport calls it: a number or a text), or `ROLLNET_ANYONE` for whoever comes. 1 to 8. The same peer twice: two players on that device |
| `save(buffer)`, `load(buffer)`, `step(inputs, frame)` | | see above. `inputs` is an array with one entry per player |
| `send(peer, buffer, size)` | | Sends the first `size` bytes. Don't keep the buffer. Not needed when everybody is local |
| `input` | `buffer_u8` | The kind of one player's input: `buffer_u8/s8/u16/s16/u32/s32`, or an array of kinds (then each input is an array). Up to 64 bytes. Values are rounded and kept in range |
| `on_event(event)` | | see [events](#7-events) |
| `input_delay` | 2 | Frames until your own input counts. 0 to 30 |
| `max_prediction` | 8 | How far the game may run ahead of the others' inputs. 0: it never guesses and waits instead (lockstep) |
| `fps` | 60 | Frames of the game per second, for `rollnet_update` and the time sync |
| `check_every` | 30 | Compares a checksum of the state every so many frames. 0: never |
| `sync_test` | 0 | Plays the last N frames again in every frame and compares. Only with local players |
| `interrupt_ms`, `timeout_ms` | 750, 5000 | Silence until `PeerInterrupted`, and until the player counts as gone |
| `time_sync` | true | The device that runs ahead waits a frame now and then |
| `predict(player, last_input, frames_ago)` | | Your own guess instead of "the same as before", for example letting go of a stick |
| `spectators` | 0 | How many may watch this device |
| `spectate` | | Watch the device at this peer. `players` is then the number of players |
| `info` | "" | A text the others get in `PeerConnected`, such as a name. Up to 200 bytes |
| `match_id` | "" | Only devices with the same text play together |
| `game_version` | "" | Another text: `Refused` with `OtherVersion`. Change it when the rules change |
| `seed` | by chance | Player 0's seed goes to everybody |
| `network` | | Makes the own packets worse, to test: `{ lag, jitter, loss, duplicate, seed }` |
| `describe(a, size_a, b, size_b)` | | Your own text for `SyncTestFailed` |
| `clock()` | `get_timer` | Milliseconds, for tests |

## 6. Functions

**Session**

| | |
|---|---|
| `rollnet_update(session, read_inputs)` | Call once per screen frame. Plays as many game frames as real time asks for (0 to 5) and returns how many. `read_inputs()` gives this device's input, or an array when several players are local |
| `rollnet_advance(session, inputs)` | Instead of that: one frame per call, when your room speed is the game's speed. `false`: no frame this time (waiting) |
| `rollnet_poll(session)` | Only keeps the connection alive, during a loading screen for example |
| `rollnet_receive(session, peer, buffer, size, [offset])` | A packet arrived. `true`: it was one of ours. It leaves the buffer's position as it was |
| `rollnet_leave(session)`, `rollnet_destroy(session)` | Say goodbye; say goodbye and free the memory |
| `rollnet_remove_player(session, player)` | Take somebody out now: the transport says the connection is gone, or the others voted |
| `rollnet_state(session)` | `RollnetState.Connecting`, `.Running`, `.Ended` |
| `rollnet_frame(session)`, `rollnet_confirmed_frame(session)` | The next frame; the last one that can't change any more. Give a prize or save a result when the *confirmed* frame has passed it |
| `rollnet_is_replaying(session)`, `rollnet_once(session, name, effect)` | For effects, see above |
| `rollnet_player_present(session, player)` | Inside `step` the same answer on every device |
| `rollnet_seed(session)` | The shared seed, from `Started` on |
| `rollnet_set_input_delay(session, frames)` | During the match |
| `rollnet_simulate_network(session, network)` | `undefined`: off |
| `rollnet_stats(session, [player])` | `ping`, `jitter`, `loss`, `ahead`, `info`, `connected` of that player, and `frame`, `confirmed`, `guessed`, `rollbacks`, `replayed_frames`, `deepest_rollback`, `stalls`, `waits`, `desyncs`, `bytes_out/in`, `packets_out/in`, `input_delay` |
| `rollnet_checksum(buffer, size)` | The same number on every platform (GameMaker's `buffer_crc32`, which leaves out CRC-32's last inversion) |

**State:** `rollnet_fields`, `rollnet_write_fields`, `rollnet_read_fields`, `rollnet_write_value`, `rollnet_read_value`, `rollnet_describe_difference`, `rollnet_world_create / add / remove / each / count / write / read / clear`.

**Numbers:** `rollnet_dsin`, `rollnet_dcos`, `rollnet_lengthdir_x`, `rollnet_lengthdir_y`, `rollnet_darctan2(y, x)`, `rollnet_point_direction`, `rollnet_length(x, y)`; `rollnet_rng(seed)`, `rollnet_rng_next(rng)` (0 up to 1), `rollnet_rng_range(rng, low, high)`, `rollnet_rng_whole(rng, low, high)`. Save `rng.a` and `rng.b` as `buffer_u32` with the rest.

**UDP:** `rollnet_udp_open([port])`, `rollnet_udp_sender(udp)`, `rollnet_udp_address(host, port)`, `rollnet_udp_attach(udp, session)`, `rollnet_udp_detach`, `rollnet_udp_async(udp)`, `rollnet_udp_close(udp)`.

**Relay:** `rollnet_relay_open(url, port, room, places, on_ready, [on_closed])`, `rollnet_relay_sender`, `rollnet_relay_players`, `rollnet_relay_attach`, `rollnet_relay_async`, `rollnet_relay_close`.

## 7. Events

`on_event` gets a struct with `event` and these fields:

| `RollnetEvent.` | Fields | |
|---|---|---|
| `PeerConnected` | `player`, `info` | a device answered |
| `Started` | `seed` | everybody is there. Set the game up here: frame 0 comes next |
| `PeerInterrupted`, `PeerResumed` | `player` (`silent_ms`) | show "waiting for..." |
| `PlayerLeft` | `player`, `reason`, `frame` | their input is blank after that frame |
| `Desync` | `player`, `frame`, `checksum_here`, `checksum_there` | the games are different: end the match, and look for the cause |
| `SyncTestFailed` | `frame`, `text` | |
| `SpectatorJoined`, `SpectatorLeft` | `peer` (`info`, `reason`) | |
| `Refused` | `peer`, `reason` | somebody with another match, version or player order |
| `Ended` | `reason` | this device is out |

Reasons: `RollnetReason.None, Left, Timeout, Removed, Full, AlreadyRunning, OtherMatch, OtherVersion, WrongPlayer`.

Don't change the game's state in an event, except in `Started`. "Player 2 left" must reach the rules through `rollnet_player_present` inside `step`; the event comes at another frame on each device.

## 8. Transports

A transport is one function that sends and one call when something arrives:

```gml
send: function(_peer, _buffer, _size) { ... }                 // may lose, double or reorder packets
rollnet_receive(session, _peer, _buffer, _size);              // _peer: the same value as in players
```

Packets have at most 1100 bytes, usually about 50, and go out 60 times a second to each other player (about 3 KB/s each way). Send them **unreliable**: a late input is worthless and the next packet has it again. Over a reliable connection (WebSocket, TCP) it works too, but one lost piece delays everything behind it. The library doesn't encrypt; use your transport's encryption. The packets are described in [PROTOCOL.md](PROTOCOL.md).

- **UDP** (`GMRollback_udp`): GameMaker's own sockets, on Windows, macOS, Linux, Android and iOS. Directly to an address: the same network, or a host whose port is open. It doesn't get through home routers by itself; for that use Steam, GameNetworkingSockets' P2P or a relay. On Android, GameMaker 2024.14 crashes at the first UDP socket of a *debuggable* build (its call to `AcquireMulticastLock` fails Android's extra checks); release builds are not checked, so test with those.
- **Relay** (`GMRollback_relay` and `tools/relay/relay.mjs`): WebSocket rooms, also for browsers, also between a browser and a program. `node relay.mjs 7790`. For a public game put it behind a web server with `wss://` and add your own player checks.
- **UnifiedNet / GameNetworkingSockets**: [examples/unifiednet](../examples/unifiednet/README.md).
- **Steam**: `steam_net_packet_send` with `steam_net_packet_type_unreliable` in `send`, the other's Steam id as the peer. We did not try it.

## 9. Finding desyncs

A desync means the two games are no longer the same. It is nearly always something from section 3.

1. **Sync test first**, before any network: `players: [ROLLNET_LOCAL, ROLLNET_LOCAL], sync_test: 7`. In every frame the library goes back 7 frames, plays them again and compares. `SyncTestFailed` gives the frame, and if your `save` uses `rollnet_write_value`, the name: `player.vx: 1.5, then 1.62`. Otherwise it gives the position in the buffer. The demo has a button for it, with two mistakes to switch on.
2. **Then two copies on one PC**, with `network: { lag: 60, jitter: 30, loss: 0.1 }`.
3. **Then two platforms.** What passes 1 and 2 and fails here is a fraction or an order: see "Fractions", "`x` and `y`", "Order".

The sync test can't find a value that is wrong in the same way each time on one device, such as the window's size. The checksums between devices do.

## 10. Tuning

- `input_delay` 2 or 3 hides about 33 to 50 ms, so that most frames need no replay. Fighting games take 1 to 3, slower games more. You can set it from the ping at the start; each device may have its own.
- `max_prediction` 8 with a delay of 2 covers a ping of about 300 ms. When the others are further behind, the game waits (`stalls`).
- Replays cost time: *replayed frames × (step + save)*. If that doesn't fit into a frame, save faster (section 4), lower `max_prediction` or raise `input_delay`.
- A frozen window (dragged, or a phone app in the background) stops the others after `max_prediction` frames, and counts as gone after `timeout_ms`.

## 11. Several players, spectators, people who leave

- **3 to 8 players:** every device sends to every other one. Tested with 2 to 4.
- **Two on one device:** `[ROLLNET_LOCAL, ROLLNET_LOCAL, "peer", "peer"]`; the input is then an array with two entries.
- **Somebody leaves:** each device may have heard a different last input. The library agrees on the lowest one and replays from there, so the ones who stay go on with the same game. `rollnet_player_present` tells your rules.
- **One link breaks** while others work: whoever the first device takes out is out for everybody.
- **Spectators:** the host gives `spectators: 4`, the viewer `{ players: 2, spectate: <host>, save, load, step, send }`. They get only certain inputs, so they never roll back. A late one plays from frame 0 and catches up at up to 8 times the speed. The host keeps all inputs in memory for that (only when they changed).
- **Coming back** into a running match after leaving is not possible; start a new one, or watch.

## 12. What it does not do

- It finds no players, opens no routers, has no accounts and no chat. That is the transport's or a lobby's job.
- Inputs are trusted. A changed program can't alter your game (it only makes a desync), but it can see everything, since every device has the whole state, and it can play by computer. For ranked games let a server replay the inputs.
- It doesn't save GameMaker's instances by itself, unlike GameMaker's built-in rollback on GX.games: you say what the state is.
