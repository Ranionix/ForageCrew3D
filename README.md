# ForageCrew 3D

A 3D co-op island survival game made with **Godot 4.7**. Explore an island, collect resources, manage your hunger and health, and work together to survive.

> **Status: playable prototype in development.** The project currently includes online multiplayer testing through Steam. Gameplay systems and presentation are still being developed.

![ForageCrew 3D gameplay screenshot](docs/gameplay-screenshot.webp)

*In-game screenshot from the current playable prototype.*

## About the game

ForageCrew 3D is the 3D version of my browser game **Forage Crew**. It is designed for **2–8 players** sharing one island.

The current prototype focuses on a simple survival challenge: find resources, manage your needs, and survive for three days.

## Current features

- Online multiplayer through Steam lobbies
- Player movement, sprinting, and jumping
- Island environment with trees, rocks, and resource locations
- Collectible mushrooms, flowers, and Laetiporus
- Four inventory slots; items can be stored, retrieved, and dropped
- Consumables that restore hunger or health
- Hunger and health systems
- Day/night cycle and a three-day survival objective
- Player usernames and collection statistics
- End-of-round results and winner display
- A field guide that explains the basic gameplay

## Controls

| Action | Key |
|---|---|
| Move | `W` `A` `S` `D` or arrow keys |
| Look around | Mouse |
| Jump | `Space` |
| Sprint | `Shift` |
| Pick up / interact | `E` |
| Use held item / read the field guide | `F` |
| Drop held item | `G` |
| Select inventory slot | `1`–`4` |
| Open or close the in-game menu | `Esc` |

The mouse is captured while playing. Press `Esc` to open the menu and release the mouse. The menu does not pause the game world.

## How to run

1. Install **Godot 4.7** from the [official Godot website](https://godotengine.org/download).
2. Clone or download this repository.
3. Open Godot and import the project's `project.godot` file.
4. Start Steam normally and make sure you are signed in.
5. Press **F5** in Godot to run the project.
6. Use the online menu to host or join a game.

The project currently uses Steam's **Spacewar test app (App ID 480)** for multiplayer development. For reliable Steam detection, do not run Steam as administrator when launching the game.

## Development notes

This is an early prototype, not a finished release. Features such as crafting, enemy encounters, and player roles are not part of the current playable build and may change during development.

## Credits

Most assets are CC0 or otherwise included with their own license information. Check the relevant asset folders for details.

## Author

Made by **Mehranna Maboudi (RaniNix)**.

- Portfolio: [Mehranna Maboudi](https://mehrannamaboudi.netlify.app/)
- LinkedIn: [mehrannamaboudi](https://www.linkedin.com/in/mehrannamaboudi)
