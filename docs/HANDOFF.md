# Notes for whoever goes on with this

**Where things are**

- `source/GMRollback_gml/scripts/GMRollback*`: the library. `GMRollback` has the public functions and the session (frames, rollback, sync test, leaving); `GMRollback_packets` is its base constructor (hello, packets, ping); `_state`, `_math`, `_udp`, `_relay` stand alone.
- `scr_game` (the demo's rules), `scr_demo` (pages, drawing), `scr_ui`, `scr_test` + `scr_test_cases` (self-test in one program, made-up clock and network), `scr_net_test` (two real programs).
- `tools/gen_project.py` writes the `.yyp` and the `.yy` files. Run it after adding a script, object or room, never GameMaker's resource tool.
- `tools/windows`, `mac`, `linux`, `web`: build a copy of the project and run the tests. Each script says how at its top.

**Switches of the demo** (command line, `?name=value` in a browser, or `GMROLLBACK_<NAME>` in the environment): `autotest=1`, `shots=1` (saves pictures of itself), `page=lab|one|test`, `net=udp|relay` and its settings (see `scr_net_test`).

**How it holds together**

- `__real[player][frame % 256]` are certain inputs, `__used` what a frame was played with. A wrong guess sets `__bad` to the first wrong frame; the next `__advance` loads the state before it and plays on (`__repair`).
- `__slots` holds the state *before* a frame.
- `__settled()` is the last frame nobody can change: all inputs here, all inputs at the others, and the same last input of everybody who left. Checksums and the spectators' history are taken only there.
- Packets are only accepted from a peer whose session number matches the one from its hello.

**Traps we met**

- Inside `{ ... }`, `self` is the new struct, and functions written there belong to it.
- `struct.field ??= value` fails when the field doesn't exist yet.
- GameMaker's `buffer_crc32` leaves out the final inversion of CRC-32: "123456789" gives 873187033.
- Struct fields come in another order on each platform: `rollnet_write_value` sorts them.
- GameMaker's `dsin` and `point_direction` differ in the last digits between Windows and macOS.
- HTML5: only one `static` per statement, no `a[i++][k]`.

**Ideas that are not done**

- Rejoining a running match (the state would have to travel).
- A server program that plays the inputs again and reports the result.
- Measured numbers for YYC builds.
