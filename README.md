# GMRollback

Rollback netcode for GameMaker, in the style of GGPO, over any connection. Functions start with `rollnet_`.

Your own character reacts at once, the others' inputs are guessed, and when a guess was wrong the game goes back a few frames and plays them again before anybody sees it. That is how good fighting games feel local with 100 ms of ping.

![Robot boxing: the same fight on the same bad connection, above without rollback and below with it](docs/pictures/boxing.jpg)

- **Your game gives four functions** (save, load, step, send) and the inputs. The library does the rest: input delay, prediction, rollback and replay, confirmed frames, keeping the players in step.
- **Any transport.** Ready to use: GameMaker's own UDP, and a WebSocket relay for browsers. Your own takes one function to send and one call to receive.
- **2 to 4 players tested**, up to 8 possible, several on one device, spectators who can come late.
- **Finds the bugs that rollback is known for:** the sync test plays every frame again and names the value that came out differently; checksums find games that drift apart during a match.
- **Players leave and connections break** without the others losing the match.
- **State helpers:** any struct, lists of fields, or instances that come and go. Trigonometry and random numbers with the same bits on every platform.
- **Plain GML**, no native library: the same code on Windows, macOS, Linux, Android, iOS and in browsers, and they can play with each other.

```gml
session = rollnet_create({
    players: [ROLLNET_LOCAL, "192.0.2.10:7788"],
    save: save_game, load: load_game, step: play_one_frame,
    send: rollnet_udp_sender(udp)
});
rollnet_update(session, read_input);        // in Step
```

[Guide](docs/GUIDE.md): a complete small game, the rules for writing a game that can go back, every option, function and event. [Packets](docs/PROTOCOL.md). [Notes for the next developer](docs/HANDOFF.md).

## When to use it

**A good choice for:**

- Fighting and action games for 2 to 4 players where your own character must react at once, even with a slow connection.
- Matches between computers, phones and browsers in the same game, over UDP, a relay or your own connection.

**Better with something else:**

- Games made for GX.games: GameMaker's own rollback saves the instances for you, and brings servers, rooms and invitations.
- Turn-based or slow games: sending each move with GameMaker's network functions is much less work.
- Games that use GameMaker's built-in physics, which can't be saved and replayed, or that change thousands of things each frame.

## GameMaker already has a rollback system. Why this one?

GameMaker's own is good, and if your game is for GX.games, use it. We read its manual on 2026-12-20:

| | GameMaker's `rollback_*` | GMRollback's `rollnet_*` |
|---|---|---|
| Plays online on | GX.games only. On another target, the manual's error list says "Multiplayer rollback is only supported in the operagx target" | every export with a connection: tested on Windows, macOS, Linux, HTML5, Android and iOS (see below) |
| Servers | GX's own, nothing to set up | yours, or none: UDP, relay, Steam... |
| Browsers | needs WebTransport. The manual lists Safari, Firefox and Internet Explorer on computers, and Chrome, Firefox and Safari on phones, as unsupported | WebSocket, which all of them have (we tested Edge) |
| Players | up to 4 | up to 8 (2 to 4 tested) |
| Finding each other | rooms, invitations by link, GX accounts, avatars, chat | not included: your lobby or matchmaker does it |
| The game's state | saved by itself: the instances of "managed" objects. Global variables and data outside of instances are not | you write it to a buffer. More work, but anything can be in it, and you can see and speed up what it costs |
| How you write the game | normal events and movement | one `step` function that moves everything |
| Sync test | Windows, macOS, GX.games; tells which variable differs | everywhere; tells which value differs |
| Mixed platforms in one match | everybody is in the same web build | programs and browsers together |
| Spectators | we found nothing in the manual | yes |
| Code | closed, inside the runtime | open GML |

So YoYo's system does not cover games on Steam, phones, a site of your own or your own servers, and this library does. The names `rollback_*` belong to the built-in functions, so ours are called `rollnet_*`; both can be in one project.

**Others we found:** *Good GameMaker Rollback* by Springroll Games (itch.io, MIT code, pay what you want, last release in August 2024): UDP between players, whose page says it is tested on Windows only. *Lockstep Rollback Netcode Demo* by Meseta (MIT): a demo to learn from. Both are worth a look. We used no code from them.

## Try it

Open `source/GMRollback_gml/GMRollback.yyp` and run it. **Spin island** shows two devices at once, with the packets flying between them: four robots jump over a bar that turns faster and faster, with up to 120 balls. Switch rollback off, or pull the cable out and plug it in again. **Robot boxing** shows both players' screens and switches rollback on and off: without it a punch comes 167 ms after the button, with it 33 ms (100 to 140 ms each way, 10% of the packets lost). **Lag lab** plays you against a computer player on two simulated devices at once, with buttons for lag, jitter and loss. **Sync test** has two mistakes to switch on, to see how they are found. **Host** and **Join** play over UDP port 7788, **Relay** through `node tools/relay/relay.mjs`.

![Spin island: two devices, one game, and the packets on their way between them](docs/pictures/island.jpg)

![The lag lab: the same match on two devices with a bad network](docs/pictures/lag_lab.png)

The game of the other pages, *Spark Keeper*, is made for this: carry the spark for points, dash into the carrier to shake it loose.

## Tests

The self-test has 48 parts: whole matches of 2, 3 and 4 devices in one program with a made-up network (up to 40% loss, 120 to 240 ms each way, doubled and reordered packets), leaving, broken links, frozen games, spectators, wrong versions, hundreds of damaged packets, the sync test, the state helpers, and a match over real UDP sockets. After every match all devices must have the same inputs, and the same state as a game that was played once from start to end without rollback.

| Where | Self-test (runtime 2024.14.4.268, VM) | Two real programs |
|---|---|---|
| Windows 10 | 563 right, 0 wrong (2027-01-01) | 3 matches over UDP: same checksums |
| macOS (Mac mini, Apple silicon) | 563 right, 0 wrong (2027-01-01) | 3 matches over UDP: same checksums |
| Linux (Ubuntu 24.04 VM) | 563 right, 0 wrong (2027-01-01) | |
| HTML5 (headless Edge) | 560 right, 0 wrong (2027-01-01) | browser with browser, and browser with the Windows program, through the relay: same checksums |
| Android emulator (arm64, Android 15) | 531 right, 0 wrong (2026-12-20) | |
| iOS simulator | 531 right, 0 wrong (2026-12-20) | |
| iPhone 13 (real phone, 2026-12-22) | 531 right, 0 wrong | |
| Pixel 9 (real phone, Android 17, 2026-12-22) | 531 right, 0 wrong | |

The library is the same in all of these. Robot boxing (2026-12-28) and Spin island (2027-01-01) and their checks ran on Windows, macOS, Linux and HTML5, not yet on phones.

**The Windows PC against the Mac**, over UDP on a home network, with 40 to 70 ms and 10% loss added each way: 1800 frames, 96 and 112 rollbacks, the same checksum on both.

Most simulated matches of the self-test also end with the same checksum on every platform. One of them ("bad network") unfolds differently in browsers (we have not found out why); both of its players still agree, and real matches between a browser and a Windows program ended the same on both.

The three matches of two programs run 1800 frames (30 s) each: on a good network; with 40 to 70 ms each way and 10% loss (ping 135 to 140 ms, about 120 rollbacks, at most 6 frames deep); and with 80 to 140 ms each way and 25% loss (ping 240 ms, at most 8 frames deep, the game waits about 120 times). The lag and loss are simulated in both programs, on top of the real network. In all of them both sides ended with the same checksum of the last state.

**Never tried:** phones other than an iPhone 13 and a Pixel 9; two programs on Linux, Android or iOS playing each other, or two phones over a network (on the phones only the self-test ran, its UDP match inside the phone); a match over the internet between two homes; Steam; more than 4 players; YYC builds; GX.games; consoles; the relay behind `wss://`; a game with physics (GameMaker's built-in physics can't be saved, so it can't be used with rollback).

## Is GML fast enough?

Yes, for small and middle-sized states. Measured in VM builds, microseconds:

| | Mac mini (M-series) | Windows PC (office-class) |
|---|---|---|
| The demo: play one frame | 15 | 33 |
| The demo's state, 160 bytes: save / load / checksum | 3 / 3 / 1 | 6 / 8 / 1 |
| One `rollnet_advance` with 180 ms ping, replays included (average) | 84 | 205 |
| 200 things × 10 numbers, by hand: save / load | 161 / 180 | 338 / 299 |
| the same with `rollnet_write_fields` | 461 / 468 | 989 / 975 |
| the same with `rollnet_write_value` | 1739 / 1935 | 3594 / 4134 |

A frame at 60 fps has 16 667. In the worst moment the library loads once and plays and saves 8 frames, so 200 busy things cost about 3 ms by hand, 9 ms with fields, and too much with `rollnet_write_value`. A native library would not help much: the time goes into reading the game's own variables, which only GML can do.

## Support

GMRollback is free, also in games that you sell (see the licence). If it helps your game, you can support Kaguva
on Ko-fi: https://ko-fi.com/kaguva. Tips pay for new extensions and test devices. They are never required.

## Licence

Free to use, also in games you sell: put "Uses GMRollback by Kaguva" in the credits. See [LICENSE](LICENSE) and [LICENSE-THIRD-PARTY.txt](LICENSE-THIRD-PARTY.txt).

The design owes a lot to [GGPO](https://github.com/pond3r/ggpo) by Tony Cannon (MIT). GMRollback is written new in GML and contains no GGPO code. GameMaker is a trademark of YoYo Games Ltd.; this project isn't made or approved by YoYo Games or Opera.
