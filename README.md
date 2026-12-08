# Roma: Sandbox of the Republic

[Progress](#progress) · [Screenshots](#screenshots) · [Before and after](#before-and-after) · [Features](#features) · [Play it](#play-it) · [Controls](#controls) · [History](#history) · [Project layout](#project-layout)

**An open-ended life simulation set in the late Roman Republic, made with Godot 4.**

You are born into a social class and live in a small district of Rome that notices and remembers what you do.
There is no win state: climb, trade, scheme or steal. The world supplies rules and consequences; you supply the goals.

> **Early prototype.** Only the Poor Citizen can be played for now, all art is drawn by the code itself, and many numbers
> are still being tuned.

## Progress

**Current version: 0.6** (early prototype) · last updated December 2026

| Status | Area |
|---|---|
| Done | A first playable district: daily life, reputation, favours and patronage, work |
| Done | A first pass at trade: stalls, wholesale, credit and loans |
| Done | A new look: interface, portraits, the town, day and night |
| **Being worked on** | **A deeper economy:** supply chains, where money comes from, the cost of living |
| Coming | More people, with fuller lives and relationships |
| Coming | Crime and the law courts |
| Coming | Politics: offices, elections and the Senate |
| Coming | Family and aging |
| Coming | More of Rome, finished art and sound |

The order may change as the game is playtested.

Smaller features, such as games and other things to do, will be added from time to time throughout the project.

---

![The district: Forum, Senate House, great houses, tenements, market and the Tiber](docs/screenshots/overview_v06.png)

---

## Screenshots

| The morning bread line | A grain boat being unloaded |
|---|---|
| ![People queuing at the bakery counter](docs/screenshots/bread_line_v06.png) | ![Porters carrying grain from a boat to the grain store](docs/screenshots/grain_boat_v06.png) |

| Lamps in the tenements after dark | Knucklebones behind the tenements |
|---|---|
| ![Tenement windows lit at night](docs/screenshots/night.png) | ![A game of knucklebones with four players](docs/screenshots/knucklebones.png) |

| Fishing in the Tiber | Your bag |
|---|---|
| ![Reeling in a fish](docs/screenshots/fishing.png) | ![The bag, with fishing gear, bread, fish and vegetables](docs/screenshots/bag.png) |

![Asking the merchant for work](docs/screenshots/talk_v06.png)

*Asking the merchant for work.*

---

## Before and after

| Before | Now |
|---|---|
| ![The district as it first looked](docs/screenshots/before/overview.png) | ![The district now](docs/screenshots/overview_v06.png) |
| ![A conversation as it first looked](docs/screenshots/before/talk.png) | ![A conversation now](docs/screenshots/talk_v06.png) |

---

## Features

### A living district
- **21 named people** with homes, jobs, money, hunger and daily routines that vary from day to day.
- A Forum, Senate House, great houses, tenements, bakery, market and river port.
- **Day and night:** the light follows the clock, and lamps are lit indoors after dark.
- People react to your standing: awe, respect, equality, scorn, or not seeing you at all.
- Hunger brings beggars, unrest and protests.

### Reputation and memory
- Crimes are **seen and heard**. Steal a loaf and word spreads at home, at the counter and in the street.
- People treat you by what they know of you, and some will refuse to trade.
- **Their faces show it:** each person has a portrait that looks warm, plain or cold toward you.
- Memories fade with time.

### Favours and patronage
- Neighbours ask for a loaf, a few coins or a hand. **Saying no costs nothing;** breaking a promise does.
- Those you help owe you one: ask them to keep quiet, or to speak well of you.
- Join a great man's **morning reception** until he knows your face, then become his client.

### Work
- Carry crates yourself, or let the hours pass for the same pay.
- Doing it yourself brings events on the road: robbers, tips, messages, tempting offers.
- Your employer's trust in you rises and falls with how you work.

### Economy
- **Bread needs grain.** Boats bring it up the Tiber, fewer in winter. No grain, no bread.
- **Households budget:** bread and rent come first, then something put by. Only what is left goes on fish, vegetables, wine, cloth and household wares, so the poor rarely get past the basics.
- **Sellers learn their trade:** the baker and the stall keepers order by what sold and who left empty-handed.
- **The grain dealer plans ahead,** laying in stock before winter. Bread is dearer when the store runs low.
- **Great men give dinners:** their servants and hired porters buy the food, and the guests walk over in the evening.
- Prices follow supply and demand, and stall keepers can only stock what they can afford.
- **Money comes from somewhere:** wages from real purses, rent to your landlord, estate income for the great.
- Day work is not there every day.
- Save up to buy goods wholesale, sell them on, offer credit, own a stall, lend and borrow.

### Miscellaneous
- **Knucklebones:** men gather behind the tenements in the afternoon. Throw for a shared pool; four different faces is Venus, and takes it.
- **Fishing:** buy a line and hook, bait it, strike when the float goes under, and pull without snapping the line. Eat or sell the catch.
- **A bag:** what you buy and catch goes in it. Eat from it when you are hungry; fresh food goes off after a day.
- **Easier to use:** your own card and the city's, messages that stay out of the way, and number keys to pick a reply.

---

## Play it

1. Download **[Godot 4.7](https://godotengine.org/download)** (the standard version, not .NET). No installation needed.
2. Get the code: `git clone https://github.com/deefra/roma.git`, or **Code → Download ZIP**.
3. In Godot's Project Manager choose **Import** and select `project.godot`.
4. Press **F5** to play.

---

## Controls

| Key | Action |
|---|---|
| **WASD** / arrows | Move |
| **Shift** | Run (you may drop a crate) |
| **E** | Talk, give, or close a conversation; fish at the water's edge |
| **1**–**9** | Pick a reply |
| **Tab** | Open your bag |
| **F** | Eat a loaf you are carrying |
| **R** | Rest or sleep |
| **T** | Grab a loaf from the bakery counter |
| **I** | See what people are doing and what they know about you |
| **L** | Speak in the Senate (high standing only) |
| **Mouse wheel**, **+** / **−** | Zoom (**0** resets) |
| **Esc** | Menu: save, load, new life |

<details>
<summary><b>Playtesting tools</b></summary>

| Key | Tool |
|---|---|
| **`** (left of 1) | Dev panel: speed up time, jump around the map, change money, hunger and standing, force events, stock or empty stalls, bring a grain boat |
| **F1** | Ledger window: every store and stall, everyone's money, and a log of what happens |

To hide the dev panel, set `"dev_tools": false` in `data/settings.json`.

</details>

---

## History

All people are **fictional**; the world around them aims to be accurate: money in asses, the calendar from before
Julius Caesar's reform, patrons and clients, legal orders and census classes.

Where something is uncertain it is marked `VERIFY` in the data files, and where it is deliberately simpler than
real life it is marked `SIMPLIFIED`.

---

## Project layout

| Folder | What is in it |
|---|---|
| `data/` | All content as JSON: people, jobs, routines, goods, laws, dialogue, map and the numbers to tune |
| `scripts/core/` | Loading content, game state, clock, saving |
| `scripts/systems/` | The rules: economy, standing, memory, patronage, laws |
| `scripts/world/` | The map, the people on it and their daily life |
| `scripts/game/` | Connects it all: input, conversations, time, menus |
| `scripts/ui/` | The cards on screen, dialogue box, portraits, bag, opening screen |

Keys starting with `_` in the data files are notes for people; the game ignores them. A mistake in a data file is
listed on the opening screen.

<details>
<summary><b>Where saves are stored</b></summary>

- Windows: `%APPDATA%\Godot\app_userdata\RomanGame\saves\`
- Linux: `~/.local/share/godot/app_userdata/RomanGame/saves/`
- macOS: `~/Library/Application Support/Godot/app_userdata/RomanGame/saves/`

</details>

Code comments sometimes mention a design document, research notes and tests. These are not part of this repository.

---

## License

Code and data are released under the [MIT License](LICENSE).
