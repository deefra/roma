# Roma: Sandbox of the Republic

An open-ended life simulation set in the late Roman Republic, made with Godot 4. You create a character born into a
social class and live in a small district of Rome that reacts to who you are and what you do. There is no win state:
climb from poverty to the Senate, trade, scheme, or steal. The world supplies rules and consequences; you supply the goals.

All people in the game are fictional, but the world aims to be historically accurate (money in asses, a pre-Julian
calendar, patrons and clients, the legal orders and census classes). Uncertain facts are marked `VERIFY` in the data files.

## Status: an early prototype (the vertical slice, plus favours and work)

This is an early prototype. Before building out each system, the project proves the core idea in one small district:
a thin version of several systems working together.

- **Living people:** 19 named townspeople with homes, jobs, money, hunger and daily routines that vary from day to day.
- **A real bread market:** the baker bakes before dawn and delivers to a counter in batches; prices follow scarcity;
  when bread runs out, people go hungry.
- **Witnesses and memory:** crimes are seen and heard, remembered, and spread as gossip; people treat you accordingly.
- **Patronage:** become the client of a great man by calling on him at his morning reception.
- **One political hook:** as a senator, push a grain law and watch what it does to the district: hunger, unrest,
  blame, and angry people at the Forum.

Since the slice, the game has been given more to do, first for one character:

- **Only the Poor Citizen can be played for now.** The Patrician, Equestrian and Plebeian are listed on the opening
  screen as "to be added".
- **Favours:** people of your own standing call out to you (a gold "?") when they have a real need: a loaf, a few
  coins, a hand at work. Press E to listen; walking on costs nothing. Promises you make are remembered, and a
  broken promise spreads. Those you help owe you one, and you can call it in ("say nothing of this", "speak for me").
- **From visitor to client:** a great man comes to know your face by your attending his morning reception,
  by what his clients say of you, and by services such as walking him to the Forum. Only once he has noticed you
  can you offer yourself as his client.
- **Work worth doing:** carry crates for the merchant yourself, or let the hours pass. Doing it yourself brings road
  events and chances to be asked for favours, and the merchant's trust in you (never shown, but you can read it
  in how he treats you) rises and falls with how you work.

And then an economy to take part in (still early, and its numbers are guesses):

- **Goods and stalls:** bread, vegetables, cloth and wares each have a stall, a keeper, a stock and a price that
  follows supply and demand. Keepers pay for their stock out of their own pockets, so a poor keeper's stall runs short
  (the I key says so).
- **The river and the wholesaler:** Publius at the warehouse sells goods that came up the Tiber, by the lot only.
  Carry a lot to a keeper and sell it in bulk for a profit; the starting capital is deliberately hard to scrape together.
- **Credit:** a keeper short of goods and coin may ask you to leave your goods with him and pay you more, later.
  An unpaid debt stays on his account until he pays it.
- **Your own stall:** buy a stall's business and its keeper stays on to mind it for a wage. Its takings go into a till
  you empty when you visit, and the morning's stock is paid for out of it.
- **Loans:** lend a short keeper coin at interest, or borrow from Publius against the stalls you own. Fail to pay and
  he takes your tills, stops dealing with you, and people hear of it; you never lose the stall itself.

The economy is now being built in depth:

- **Bread needs grain.** Boats bring grain up the Tiber to a dealer, fewer in winter. The baker buys from the store
  and a porter carries the sacks over; no grain means no bread, and a thin store means dear bread.
- **Money comes from somewhere.** Wages and gifts come out of real purses, great men draw income from their estates
  and rent from their tenants, and people passing through buy at the stalls.
- **Rent.** You and the other tenants pay it every day. What you cannot pay is owed.

The random events and favours are a first slice to get a feeling for the gameplay; they will be tuned and
expanded later.

Art is placeholder shapes for now; visual style comes after the core mechanics work.

## Running it locally

1. Download **Godot 4.7** (the standard version, not .NET) from [godotengine.org](https://godotengine.org/download).
   It is a single program; no installation is needed.
2. Get the code: `git clone https://github.com/deefra/roma.git`, or use **Code > Download ZIP** on this page and unzip it.
3. Start Godot. In the Project Manager choose **Import**, select the `project.godot` file in the downloaded folder,
   and open the project. The first import takes a few seconds.
4. Press **F5** (or the play button at the top right) to play.

## Controls
- WASD / arrow keys: move (Shift to run; running with a crate in your arms may drop it)
- E: talk to the person nearest you (also closes a conversation)
- L: speak in the Senate for a measure (only if your standing is 60 or higher)
- T: grab a loaf from the bakery counter (only while the bakery is open; the prompt says how many people can see you)
- I: show what everyone is doing, how hungry they are, and what they know about you
- F: eat a loaf you are carrying (buy one "to take away" at the bread counter; you can give it to a hungry neighbour)
- R: rest: wait an hour, wait until midday, or sleep until dawn. Time races by while the town carries on.
  (Not while on a shift.)
- Mouse wheel, or + and -: zoom in and out (0 for the normal view)
- ` (the key left of 1): dev tools panel for playtesting (see below)
- F1: the developer's ledger, a second window with every store and stall, everyone's money and a log of what happens
- Esc: game menu with Save, Load and Start a new life (also closes a conversation). "Continue saved life" on the opening screen loads too.
  Saving and loading deliberately use no function keys: inside the Godot editor, F5 runs the project and F9 pauses it.

## What's in the slice
- Character creator with four social stations (Patrician, Equestrian, Plebeian, Poor Citizen; only the last can be
  played for now). Each sets a legal order (patrician or plebeian) and a census class separately.
- A small Rome: Forum, Senate House, noble houses, tenements, bakery and market.
- NPCs react differently depending on your standing compared to theirs:
  awe, respect, equals, dismissive, or ignored. Nobles' attendants (their retinue) push away people of low standing.
- A Roman calendar (pre-Julian months). One game day lasts 20 real minutes.
- Money in asses, the everyday Roman coin (large sums also shown in sesterces, HS).
- 19 named people (four of them enslaved) who live by a daily routine: home, work, buying bread, the Forum.
  They earn, spend, get hungry and eat. Enslaved people are fed by their household.
  Routines vary from day to day, each person has a habit (early riser, lingers at the Forum...),
  and people stop in the street to talk (speech bubble). That is when gossip spreads in the street.
- A real bread market: in the small hours the baker bakes for the expected demand, then carries it out to the
  counter in front of the bakery in three batches (about hours 5, 9 and 13). Syrus sells there all day; the price follows scarcity;
  when it sells out, people go hungry, and hungry people raise unrest.
- Work looks like work: Quintus the Merchant stands outside the market (ask him for work; while he is away, Tertius at the stall of wares hires in his name); sellers stand behind market stalls and fetch goods from the market; porters and
  labourers carry crates to houses, the bakery and the workshop; the cobbler and the bakers work mostly indoors.
- People who run out of bread fetch more in their free time, not only at their usual shopping hours.
- A bread line at the counter: customers queue and are served one at a time, then carry their bread home.
  If the counter runs empty, the line goes home until the next batch. You queue too: walk up to the line and
  press E (or talk to Syrus); at the front the conversation with Syrus opens by itself; you move up with it, and moving away
  leaves it. Dawdle at the front and the next customer is called. If bread sells out, the line goes home empty-handed.
- Stealing: grab a loaf at the bakery. Anyone with a clear view sees it, and the shouting is heard nearby.
  Whoever catches you (Syrus or the baker) demands payment. Syrus tells the baker when he brings more bread. People remember, tell each other (at home, at the bakery counter,
  in the street), and treat you worse; sellers refuse to trade with known thieves. Memories fade after 30 days.
- Morning crowds: some townspeople are clients of a great man (drawn at random for each new game), and others
  call now and then. They gather at his shut door around dawn; at about 6:30 he opens and receives them in his
  doorway; after the reception the crowd breaks up and goes to buy bread and work.
- Patron and client: join a great man's morning reception. Offer yourself as
  a client, greet your patron each morning (sometimes he gives a small gift). Being his client raises your
  standing and softens how lesser people judge you, until he hears you are a thief.
- Work shifts for coin, in two ways. **By hand:** a crate is taken at the merchant's post and carried to a building he
  names (a gold arrow shows where), and you go back for the next; eight crates make a shift, and you go back to the
  post for your pay (paid in proportion if the hours run out). Running with a crate may drop it; a dropped crate comes
  off your pay and costs you his trust, as does arriving late or giving up the shift (Esc menu). A full shift with
  nothing lost or late earns it. A merchant who trusts you little offers work less often, or not at all that day;
  trust comes back by itself over a few days. **Let the hours pass:** your character carries the crates by itself while
  time runs faster, for the same pay, but nothing special happens and nobody asks you for anything. You cannot rest
  or save in the middle of a shift by hand.
- On the road with a crate things can happen: a ragged man offers you coin to hand over the crate and say you were
  robbed (the merchant trusts you less, and if anyone sees it, word gets round), a desperate man grabs the crate, a
  servant at a great house asks you to carry word to another great house, a cook gives you a tip, or you overhear
  talk at a door. Closing the box means walking on. The events are in `data/work_events.json`.
- Favours people ask of you: a loaf (buy one "to take away" at the counter; F eats one, E gives one), a loan of a few
  coins (the borrower pays you back in person a few days later), or an hour's help at work. Someone who has walked
  up to you to ask stays beside you; walk away fast and they give up. A gold ring over someone's head means you
  promised them something. The status panel lists your open promises.
- Great men and "knows you": how well each great man knows you is never shown as a number; it shows in his
  greeting (a face in the crowd, a known face, noticed). A client is also asked things by his patron at his
  reception: to walk with him to the Forum, or to be at his door tomorrow.
- Markets for more than bread, the wholesaler, credit, owning a stall and loans: see the status section above.
  The status panel lists what you carry to sell, what is owed to you, what you owe,
  and your stalls with their tills.
- Beggars increase as bread gets expensive.
- Laws: as a senator, speak for the Grain Monopoly Act (you profit, the bakery gets half the grain for 10 days, bread
  runs short and dear) or fund a Public Grain Dole (more grain, cheaper bread, people love you).
  People remember who pushed a law: the nobles and anyone at the Forum hear at once, and gossip carries it.
  Under the monopoly, hungry people blame you most (colder greetings, harsh words, sellers may refuse you);
  the baker, short of grain, blames you too. Nobles don't care either way. People who got cheap grain like you.
- Unrest follows hunger: it builds while people go hungry or a hated law is in force, and calms once they eat.
  Hungry people with free time who can't get bread go to the Forum to protest (a red "!"), never instead of work.
  Protesters who blame you for a law follow you when they see you and shout at you; walk away to shake them off.

## Dev tools (for playtesting)
Press ` (left of 1), or pick "Dev tools" in the Esc menu. The panel does not stop time. It can:
- speed time up (x1, x5, x20, x60) or skip ahead an hour, a day, or to a set hour; the town keeps living while it skips
- jump to any building, the Forum, or any named person
- change your money, hunger, standing and favour, or drop your patron; make great men notice or forget you; carry 3 loaves; make the nearest person ask you for a favour
- work: start a shift by hand, move the merchants' trust in you, make road events always happen, or show any one of them now (needs a shift by hand and a crate in your arms)
- add a day's fresh bread to the counter, end law effects, calm unrest, allow a new law, feed everyone
- economy: restock or empty the stalls, make goods scarce or plentiful, change keepers' money, run a buying round, give yourself a lot of goods, own every stall, put coins in the tills, or make debts fall due
- make everyone buy bread, work, spend downtime at the Forum or go home, until you press Normal routines
- show who knows what about you (and their opinion), make everyone forget, or make everyone hear of a theft

- grain: bring a boat, empty or fill the store, make the baker buy or bake now

To hide it from real players, set `"dev_tools": false` in `data/settings.json`.

## Files
- `data/`: all content as JSON: people, jobs, daily routines, stations, prices, laws, dialogue, calendar, map,
  and `society.json` (witnesses, gossip, opinions, patronage: the numbers to tune after playtesting).
  Keys starting with `_` (`_note`, `_verify`, `_simplified`) are notes for humans; the game ignores them.
  If you make a mistake in a data file, the opening screen lists the problem.
- `scripts/core/`: loading and checking content, character records, game state, clock, saving
- `scripts/systems/`: game rules (standing, production and grain boats, the stalls, rent and incomes, credit, stall ownership, loans, survival, laws, memory and opinion)
- `scripts/world/`: the map, the people on it, and `town_life.gd`, the district's daily life, with its parts:
  routines, the bread counter, protests, witnesses and gossip, favours asked of you, the patron's asks, and the
  player's work shifts and road events
- `scripts/ui/`: HUD, dialogue box, character creator
- `scripts/game/main.gd`: connects everything; with its parts for time, people on the map, keys, menus, the text
  on screen, the camera, conversations (`talk/`), the player at the bakery, protesters following the player,
  the Senate menu, and the dev tools
- `data/text.json`: what the game says outside conversations (menus, messages, the status block)
- `main.tscn`: the game scene

Saves are stored in Godot's user folder: `%APPDATA%\Godot\app_userdata\RomanGame\saves\` on Windows,
`~/.local/share/godot/app_userdata/RomanGame/saves/` on Linux, and
`~/Library/Application Support/Godot/app_userdata/RomanGame/saves/` on macOS.

## A note on the code

Comments and data notes sometimes refer to sections of a design document (`GAME_DESIGN.md`), research notes and an
automated test. These are kept private and are not part of this repository.

## License

The code and data are released under the [MIT License](LICENSE).
