# The packets of GMRollback

For people who write a server, a relay that looks inside, or a program in another language. All numbers are little-endian. The code is `GMRollback_packets`.

Every packet starts with 6 bytes:

| | |
|---|---|
| u8 | 183 |
| u8 | 16 + kind (16: version 1 of the format) |
| u32 | the sender's session number, made by chance for each session. Packets with another number than the one from the hello are from an older match and are dropped |

## 1 Hello

Every 100 ms until the other side has answered with our number.

| | |
|---|---|
| u32 | the other side's session number if we already heard it, else 0 |
| u32 | CRC of `match_id` |
| u32 | CRC of number of players, `fps`, the kind of input and `game_version` |
| u8 | the sender's first player; 255: a spectator |
| u8 | 1: the sender is connected and needs no answer |
| u32 | the sender's seed (player 0's counts) |
| u8 + bytes | `info`, UTF-8 |

A side is connected when it gets a hello with its own session number in it. If that last hello is lost, the first input packet does the same.

## 2 Input

After every frame, to every other player's device, and at least every 100 ms.

| | |
|---|---|
| u32 | number of this packet to this peer, from 1. Older ones than the newest are dropped, gaps count as lost |
| u16 | the sender's clock, ms |
| u16 | the last clock value from the other side |
| u16 | ms since that one arrived (65535: none yet). Ping = now − echo − held |
| s32 | the sender's next frame |
| s16 | how many frames the sender thinks it is ahead, × 16 |
| per player: u8, s32 | 1 if this player is gone, and the last input frame the sender has of them (or their last one that counts) |
| s32, u32 | the frame and the checksum of the sender's last certain state (−1: none) |
| s32 | the frame of the first input that follows |
| runs | u8 how many frames (1 to 255), then one input for each player of the sender |

The inputs start after the last one the other side has confirmed (in its own "last input frame" for these players), so nothing needs to be sent again on purpose. A packet stops at 1100 bytes; the rest follows in the next one.

**When somebody leaves**, devices may have different last inputs from them. Each one tells its number; everybody takes the lowest, replays from there with blank inputs, and counts frames as certain only when all remaining devices say the same number.

## 3 Bye

u32 CRC of `match_id`, u8 reason. `Left`: the sender goes. Any other reason: the receiver is out of the match.

## 4 Watch, 5 Watch confirmed

From a player to a spectator, the same head (number, clocks), then: s32 the sender's next frame; per player s32 the last input that counts (−2: still there); s32 and u32 frame and checksum; s32 the first frame; then runs of u8 how many and one input for each player. Only certain frames are sent.

The spectator answers with the same head and s32 the last frame it has.
