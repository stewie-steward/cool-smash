# Cool Smash

Two samurai, one net, one ball. Volleyball with your body, your katana or your bow.

**Play in the browser:** https://stewie-steward.github.io/cool-smash/ (test version; keyboard, gamepad or touch)

The ball must come down on the other side. At most three touches per side; the walls give the ball back. A round goes to 9 with two ahead, two rounds win.

- **Classic:** no button. The spot of your body that meets the ball sets its direction. High in the air it flies faster.
- **Katana:** rising, level and falling cut. The outer third of the blade hits hardest. After a miss you are open for a moment.
- **Archer:** hold to draw, aim, let go. Three arrows until the ball changes sides.
- **Three Arts:** one round of each.

| | Left player | Right player | Gamepad |
|---|---|---|---|
| Run | A D | arrows left, right | stick or cross |
| Jump (hold = higher) | W | arrow up | A |
| Down | S | arrow down | stick down |
| Cut, draw the bow | Space | Enter | X or right trigger |

Alone against the computer both sets of keys work. Touch: the left thumb runs, buttons on the right jump and act, the top right button pauses.

Esc or P: pause. K: sliders for speed and feel. R after a point: watch it again. The menu has a leaderboard and replay codes; `?demo` shows every picture of the game.

## Multiplayer
Two players against each other, each on their own phone, tablet or computer. It works when the game is opened from the play hub: host or join a room there, the host picks the art (Classic, Katana, Archer or Three Arts).

- The same match as alone: a round to 9 with two ahead, two rounds win. Everybody has the side they play on; a small YOU stands behind your fighter until you move.
- All the keys work on both sides, so A D W S and the arrows both move your fighter. Touch and gamepad as usual.
- Your fighter answers at once, also on a slow line. The other fighter is shown a moment late, and a ball that is touched over there can jump a little.
- After a hit only the ball stops for a moment, the fighters run on.
- There is no pause, no slider page and no replay in a match, and it does not count for the leaderboard.
- If somebody loses the connection the match waits. After 20 seconds the other player may end it and wins. Leaving (the cross at the top right, or Esc) gives the match to the other player.

## Build
Open the folder with Godot 4.8 (standard edition). Rules are in `rules/`, everything you see is in `view/`, tests are in `tests/`.

Made with Godot Engine; licences of the engine and its parts: `THIRD-PARTY.txt`.

## Development

This repository is a mirror: the game is developed elsewhere and published here as full source, so changes made directly here are not kept.

Godot 4.8, standard edition (GDScript). The browser version on the `gh-pages` branch is the `Web` export preset:

```sh
godot --headless --export-release Web build/web/index.html
```
