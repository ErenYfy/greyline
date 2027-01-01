# Who builds what

Each system owns its files. Only its owner edits them. Systems meet at the types and functions listed here, so they can be built at the same time.

**Right before merging a pull request:** merge the newest `main` into it and run the type check and all specs again. Two pull requests that are both green can still break `main` together.

## Shared by everyone (base thread owns it, ask before changing)

- `src/shared/Items/Types.luau`: what an item is, and how a saved item looks. New items go in a new file next to it, plus one line in `Items/init.luau`.
- `src/shared/Net.luau`: remote names. Each system adds its own lines.
- `src/raid/*/init.*.luau`: start-up. Each system adds one `start()` line.
- `src/shared/Core`: small tools with specs.
- `src/client/Own.luau`: rays that pass through the player's own body and gun (`Own.ray()`), screens (`Own.screen(name, order?)`), and what Roblox itself shows. Use it instead of putting `LocalPlayer.Character` in a filter: that is nil while waiting or dead, and a list with a hole is an error.

## Systems

| System | Owns | Gives to others | Needs |
| --- | --- | --- | --- |
| Guns and movement | `shared/Guns`, `shared/View`, `shared/Movement`, `client/Gun*`, `client/Mover`, `server/GunServer` | `GunServer.onHit`, `.onShot`, `.shoot` (enemies), `.lower` (hands busy); `GunController.stow` (gun out of view), `.uid` and `.onHeld` (which gun is in the hands). A gun item's `durability` is its condition: 100 or none is new, 0 is scrap; `Guns/Wear` has the rules for heat, wear and jams. A part with a point `Light` or `Laser` is one (`Guns/Lamps`). `Movement.depth(character)` is how far down someone crouches | Items |
| Inventory, loot and saves | `shared/Inventory`, `server/InventoryServer`, `server/Saves`, `server/Loot` | `Inventory.SPECIAL` (slots for items with `special = true`: quest tools and surgery kits, kept after dying); `InventoryServer.person`, `.touched` (after you change an item), `.open` (something to search), `.collect` (an enemy takes things out of it), `.die`, `.extract`; `Saves.data` | Items |
| Raids and lobby | `shared/Raid`, `server/RaidFlow`, `server/Sleepers` (soldiers whose players lost the connection), `server/Rosters`, `server/Travel`, `server/Characters`, `server/Rig` (joints of a new body; `Rig.new` makes one for an enemy or mannequin), `client/RaidHud`, `client/LobbyScreen`, `src/hideout`, `hideout.project.json` | `RaidFlow.onStart`, `.onOut` (how it ended for someone), `.left` (seconds), `.sameSquad`, `.mateOf` (the same for somebody who is gone); `Characters.spawn`, `.remove`, `.moved`, `.onSpawn`, `.onPutBack` | Map parts tagged `PlayerSpawn` and `Extract`, `InventoryServer`, `Health` |
| Levels and quests | `shared/Progress`, `server/Progress`, `server/RaidProgress`, `hideout/server/QuestDesk`, `client/ProgressClient`, `client/QuestScreen`, `client/PlayerScreen` | `Quests.level`, `Quests.done` (pure, on `Saves.Data.progress`); `Quests.possible` (can it be finished on this map); `Progress.level`, `.addXp`, `.count` (something quests wait for), `.say`; `Progress/Record` (raid stats and bests, saved in `progress.record`); `QuestDesk.onTrust` (a finished quest earns trust with a trader) | `Health.onDeath`, `RaidFlow.onOut`, `Hands`, parts tagged `QuestSpot` |
| Calls to the squad | `shared/Raid/Calls`, `server/Calls`, `client/Calls` | `Calls.onCall` on the server says who called what | `RaidFlow.sameSquad` |
| Insurance and parcels | `shared/Economy`, `server/Post`, `server/RaidInsurance`, `hideout/server/InsuranceDesk`, `client/InsuranceScreen` | `Post.note(userId, note)`: a parcel or note to anyone, online or not; `Saves.onEntered`, `.onSettled`, `.message` | `Saves`, Marks in the stash |
| Player market | `shared/Economy/Market`, `hideout/server/MarketDesk`, `MarketStore`, `client/MarketScreen` | nothing; `Market.page` sorts, filters and counts a shelf for the page; `Data.offers` keeps a copy of every offer, `Data.deals` and `Data.ends` what is bought or sold and not settled on the shelf yet | `Post`, `Progress`, a data store |
| Time of day and weather | `shared/Sky`, `server/Weather`, `client/Rain` | `Weather.light()`, `.hearing()` for enemies; attributes `Rain`, `Fog`, `Wind` on Workspace; set `SkyHour` or `SkyKind` there to try things | the raid's record says which of the two times of day |
| The mining town by day and night | `shared/Sky/Town`, `server/TownLamps`, `client/TownSky`, `client/TownWet`, `client/Nearby` | attribute `Mist` = true on Workspace turns it on; `Weather.reach()` is how far enemies see through the mist; `SkyPictures` says where the pictures of the sky are (`tools/town_sky`); `Windows`, `Power` and `SkyPicture` are set by `Weather` | lamps come with the map in the folder `Lamps` |
| The town's main switch | `shared/Raid/Mains`, `server/Mains`, `client/Mains` | nothing; the switch and the electric doors are marks in `Map/Marks` (`MainsSwitch`, `MainsDoor`), see "The main switch" | `TownLamps.feed`, `Doors.wire`, `Doors.power`, `Ai.hear` |
| The army train, a way out that comes by itself | `shared/Raid/Train`, `server/Train`, `client/Train` | the way out `army_train` in `Raid/Extracts`; see "The army train" | `RaidFlow.train`, `Health.within`, `Ai.hear` |
| Danger behind the map's edge | `shared/Raid/Edge`, `server/Border` | nothing; `Map/Plan.border` says what waits on which side | `Grenades.burst`, `GunServer.shoot` |
| Doors and keys | `shared/Map/Doors`, `server/Doors`, `client/Doors`, `Items/Keys` | `Sketch:door(prop, x, y, z, turn, { key, ajar, swing })` puts one on the map; `Doors.push` opens it for enemies, and with who kicks it bursts it in; `Doors.onUse` runs when a player uses one, with how (`hand`, `eased`, `kick`, `burst`); `Doors.onBurst` when one flies open; models tagged `Door` with `Open`, `Locked`, `Material` | `Interact.onOffer` |
| Searching | `shared/Inventory/Search`, inside `InventoryServer` | `Search.time` (how long each thing takes), `Search.plain` (what is there to see at once: what a body wears), `Search.finding` and `.found` (the shape a player sees before it turns up); the request `search` (root, holder) goes through one pocket, rig or bag before the rest. One player searches one thing at a time. A bag taken along unsearched stays so on its new owner, who only sees what they found; `InventoryServer.person` always has everything. `InventoryServer.onFound(player)`, `.onChanged(root uid)` | the skill Searching |
| Furniture to search | `shared/Map/Furniture`, `shared/Map/Containers`, `server/Containers`, `client/Containers` | A new kind is a block in `Map/Furniture`: doors, drawers, lids, what opens in which order, where things stand; its grids are in `Inventory/Roots`, what lies in it in `LootRoll.furniture`. `Containers.onOpen(position)` for whoever hears it | A Model tagged `Container` with the attributes `Kind`, `Scale` (studs to a metre) and `Light`, its parts named like the leaves; `InventoryServer.open` with `visit` and `order`; sounds under `furniture/` |
| Quick keys and unknown items | `shared/Inventory/Quick`, `Examine`, `server/Habits`, `client/Habits` | `Habits.hidden(item)` (shows as "?") and `Habits.keyOf(id)` for any screen, `Habits.marker()` (what they look for); `InventoryServer.onExamined` | `Health.use`, `GrenadePick`, `Data.known`, `Data.keys`, `Data.wanted` |
| Squad mates | `server/Mates`, `client/Beside`, `shared/Economy/Belongings`, `InventoryServer` (`give`), `hideout/server/InsuranceDesk` (`giveBack`) | `Mates.near(player)`: who stands close enough to take something (`Calls.HAND`) | `RaidFlow.sameSquad`, `Saves.onSettled`, parcels. What a fallen mate went in with and you carry out is listed in `Data.theirs`; one press in the lobby makes it a parcel for them. Until their save has it, it waits in `Data.sending`, which is saved first, so nothing is there twice. Loot they picked up and free start gear don't count |
| Shooting your own squad | `shared/Raid/Blame`, counted in `server/RaidProgress` | `Blame.why(data.blame, now)`: why someone can't be in a squad. Nothing is counted between friends on Roblox | `RaidFlow.sameSquad` |
| Drifter runs | `shared/Raid/Standing`, `server/Drifters` | `Drifters.is(player)`, `.friend(model, kind)` (which enemies let them be), `.turn`; `Saves.borrow` (a raid with things that aren't yours); `Rosters.running`, `.drift` (into a raid that already runs). Set `TestDrifter` on Workspace to try it in Studio. The raid place needs 20 player places: 16 and 4 drifters | `RaidFlow`, `Ai/Kit`, parcels |
| Stamina, load and skills | `shared/Stamina`, `shared/Progress/Skills`, `server/Fitness` | Character attributes `LoadSpeed`, `LoadNoSprint`, `LoadShare`, `SkillLegs`, `SkillRecoil`, `SkillTreat`, `SkillHands`; `Mover.stamina`; `Fitness.train` | `Health`, `InventoryServer.onRound`, `Characters` |
| Health and damage | `shared/Health` (a new medical or food item needs a line in `Health/Using`, see "Hands without a gun"), `server/Health`, `client/Health` | `Health.add` (with `tough` for bosses), `.setArmor`, `.patch` (enemies), `.hit`, `.damage` and `.blast`, `.onHurt`, `.onDeath`, `.alive`, `.condition`; character attributes `HurtSpeed`, `HurtNoSprint`, `HurtShake`, `HandsBusy` (who has the hands: "health", "grenade" or "melee"). Bodies stay in `workspace.Bodies` | `GunServer.onHit`, `InventoryServer`, Items (`armor`, `medical`, `food`) |
| Grenades and melee | `shared/Grenades`, `shared/Melee`, `shared/HandSounds`, `shared/View/HandPose`, `server/Grenades`, `server/Melee`, `server/Hands`, `client/Grenades`, `client/Melee`, `client/ItemView`, `client/Ears`, `client/Sfx`, `client/HitSounds`, `client/Acts`, `shared/View/ActPose` | `Grenades.throw`, `.onBang`, `.smoked`, `.live` and `Melee.strike` (enemies); `Flash.exposure`; `Hands.take` and `.free` for anything else that needs both hands; `Hands.act(character, act)` for what others see an enemy's hands do ("pull <item>", "throw", "toss", "swing <weapon>", "heavy <weapon>", "treat <item>", "place <item>", "ready <weapon>" for a blade in the hand, "yield" with the hands in the air, nil when done); `Ears.group` for every sound in the world, `Ears.through` for what a headset does to a quiet one (`Sfx.at` uses it, rules in `shared/Hearing`); `ItemView.held` and `.world` | `Health.hit`, `Health.blast`, `InventoryServer`, `GunController.stow`, item models at `ServerStorage.Assets.Items.<id>` |
| Traders | `shared/Traders`, `shared/Items/Goods`, `server/TraderServer`, `client/TraderScreen`, `client/Keepers` (the traders as people), `Menu/Set.stall` (their stalls), `Set.portrait` (traders and quests have a hole they are seen through) | `TraderServer.trust` (quests), `Traders.value` (what an item is worth); money is the items `marks` and `crowns` in the stash (`Deals.has`) | `Saves.data`, `InventoryServer.touched`, `LootRoll.sort`, item prices |
| Your soldier | `shared/Wear/Looks`, `shared/Raid/Names`, `shared/Menu/CreateLayout`, `server/Soldiers`, `client/CreateScreen` | `Names.of(player)` is what a player is called everywhere but in squad invites; `Soldiers.look(player)` as text for `Wear.follow`, on the character as the attribute `Soldier`; `Looks` has every face, hair, beard and color. Made once, saved in `Data.soldier` | `Saves`, Roblox's text filter, models `Wear/head_*`, `hair_*` and `beard_*` (made by art/characters/tools in the project files) |
| Hideout | `shared/Hideout`, `shared/Items/Cases`, `hideout/server/HideoutDesk`, `client/HideoutScreen`, `client/HideoutPlace`, drawn by `tools/preview/hideout` | `Hideout.level(state, room)` on `Saves.Data.hideout`; rooms, costs and recipes are data in `Hideout/Rooms`; the place itself is data in `Hideout/Place`; a new room needs a short name and a picture in `HideoutLayout.TILES` | `Deals.pay` and `.receive`, `Inventory/Roots` (stash sizes), `InventoryServer.lobby` |
| AI | `shared/Ai`, `server/Ai` | `Ai.hear(position, loudness, by)` for any noise (`Senses.LOUDNESS` has the usual ones); who there is, with guns, gear and nature, is data in `Ai/Kinds`, who comes together, how often and where in `Ai/Bosses`, what makes each boss different in `Ai/Natures`, how many drifters each area gets over a raid in `Ai/Waves`. How they use a building is `Ai/Rooms`, with the doors, windows and stairs in `Ai/Places` | `Health`, `GunServer`, `InventoryServer.open`, tagged parts from the map (below) |
| Soldiers from outside | `server/Carry` (rough poses, for hits), `shared/View/Posture` (what those are), `client/Acts` (every move, on each screen), `shared/View/BodyPose`, `BodyMotion`, `CarryPose`, `shared/Gunsmith/Written`, `client/Look` | all moves of players and enemies; `Acts.steps(character)` counts the footfalls (`client/Footsteps`) | Character attributes `Holding`, `Crouched`, `CrouchDepth`, `Prone`, `Lean`, `Aside`, `Pitch`, `Low`, `Lamps` ("light", "laser" or "both"), `Reloading` (the kind of reload), `HandsBusy` |
| Who a shot meets on a slow connection | `shared/Guns/Rewind`, `server/Rewind`, `client/Aimed` | `Rewind.back(player, model, seen)` and `Rewind.cast(...)`: any new thing that hits bodies has to use these two instead of a plain raycast. `Rewind.add` is called by `Carry` | `Carry` |
| Sounds of the world | `shared/Sounds`, `shared/WorldSounds`, `shared/Guns/Sounds`, `client/GunSounds`, `client/Footsteps`, `client/Ambience`, `client/DoorSounds`, `client/MenuSounds`, `client/RaidSounds`, `client/LooseSounds` | `Sounds.takes("doors/wood_open")` with `Sfx.at` for anything in the world, `MenuSounds.play("menu/confirm")` for menus. Buttons and sheets click by themselves (`WorldSounds.click` picks which click by the action's name). A model tagged `Door` with the attributes `Material` ("wood", "metal", "glass"), `Open` and `Locked` sounds by itself; the remotes `DoorNo`, `MineClick` and `Thunder` do the rest | `Echo.place`, `Rain` and `Wind` on Workspace, attributes `Crouched`, `Prone`, `Holding`, `Reloading`, `NightVisionDown` and `VisorDown`, `InventoryClient`, `SheetView.hovered` |
| Sounds of places | `shared/AreaSounds`, `shared/Machines`, `client/Ambience`, `client/Hums` | Give a pad in `Map/Plan` a `sound` and that area has its background. Tag a part or model `Hum` with the attribute `Sound` ("generator", "water", "server", "vent", "heater", "lamp", "workbench") and it runs until `On` is false. `fan`, `scrubber`, `battery`, `still`, `washer`, `fridge`, `clock`, `fire` and `weir` work the same way; a part tagged `Fire` gets its sound by itself | `Sfx`, `Ears`, files in `ambience/` and `hideout/` |
| Effects | `shared/Effects`, `client/Effects`, `tools/effects` | On a client: `Pool.play(name, at, scale, tint)` for any burst from `Effects/Recipes`, `Marks.add` for a flat mark on a surface, `Effects.impact`. `gun.device` says what is on the muzzle | `GunFire` with the round and the device, `HitHeard` with the way of the blow, map parts tagged `MapLamp` and `Fire` |
| Things that react | `server/Breakables`, `server/Loose`, `shared/Map/Fragile`, `Loose`, `Tumble`, `Litter`, `shared/Guns/Pierce`, `Punch` | `GunServer.onHit` runs for everything a bullet touches, the board first and then whoever is behind it; `GunServer.onPath`, `Grenades.onPath` and `Melee.onMiss` give the way, for things rays don't hit. `Breakables.burst` shows and sounds something breaking | Map models tagged `Window`, `LampModel` and `Loose`, lights tagged `MapLamp` (one that is out loses the tag), short-lived parts tagged `Burst` |
| Things to say | `shared/Callouts`, `server/Callouts`, `client/Callouts`, `Menu/CalloutLayout` | the list on K; those in earshot read it. There are no voices in the game, not even cries (decided 24 Dec) | `Ai.hear`, `Health.alive` |
| Settings and keys | `shared/Settings`, `shared/Keys`, `client/Settings`, `client/SettingsScreen`, `client/Input`, `server/Preferences`, `Menu/SettingsLayout` | `Settings.look(zoom, aim)` (whoever zooms the view), `Input.grab` (every key goes to you first). A new key: the action in `client/Input`, plus a line in `Keys.ACTIONS` with its usual key and name. Write keys on screen as `[F]`; sheets and `Interact` show the player's own. `Input.latch(action, on)`: pressed once instead of held. A new setting: a line in `Settings.VIEW`, `MOUSE`, `VOLUME` or `SWITCHES` | `Saves.Data.settings` |
| Invites on every page | `Raid/SquadLayout.invite`, `Raid/LobbyLayout.invite`, `client/LobbyScreen` | `Pointer.onCovered` (whoever lies over every page takes the press first). The main menu and the squad list show invites themselves | `LobbyAsk` |
| Compass and introduction | `Raid/Compass`, `client/Compass`, `shared/Intro`, `client/IntroScreen` | No hints over the game: the main keys stand on the waiting screen (`HudLayout.KEYS`) | `RaidState`, Settings |
| How a raid ends | `shared/Raid/Story` (who hit whom), `shared/Raid/Haul` (what was brought out and its worth), `shared/Raid/EndLayout` (the moment itself), `shared/Raid/ResultLayout` (the pages after it, for every ending), `shared/Raid/Kills`, `shared/View/Fallen`, `shared/View/Ride`, `shared/View/Leave` (what is seen after each way out), `client/Ending`, `client/WayOut`, `client/Ride` | `HealthDied` carries the tale, `RaidResult.haul` the loot and `RaidResult.loss` what dying cost (`Haul.loss`, not after a drifter run). Dead: the body where it fell and the way the shot came, then the pages. Out: a bus leaves with you, you walk out through your own eyes, or the army train takes you along, then your soldier stands in the tunnel of the menu, and pages follow with the kills, the experience and the loot | On an `Extract` part `RideWay` (the points of its road, `View/Ride.write`) or `RideFrom` and `RideTo` (ground under the middle of the bus; the town's road is in `Map/Marks`), the model `Props/ride_bus`; without them no bus comes. `RideEye`: from where it is seen leaving. `WalkWay`: the points of a way out on foot; without it the screen only goes dark. Leaves of a way out with a key: `Doors.GATES` in `Map/Doors` |
| What a raid shows | `shared/Raid/HudLayout`, `shared/Raid/StatusLayout`, `client/RaidHud`, `client/Hud` | One sheet for all of it. A system never draws its own label: it says what there is (`Hud.gun`, `Health.using`, `Health.death`, `Interact.text`, `Grenades.label`) and `RaidHud` puts it into the view. Nothing shows while nothing is wrong | `Menu/Look` |
| Menus | `shared/Menu`, `client/InventoryScreen` (its tabs Health and Map are `Menu/HealthSheet` and `Menu/MapSheet`; Health has columns of its own in `InventoryLayout`), `client/MapPage`, `client/Interact` | `Interact.nearby`; the paper map of a place is data in `Map/Charts`, both maps are drawn with `Menu/Paper` (paper, frame, folds, kinds of lines; keep them under 350 and 500 pieces), chosen with the attribute `Chart` on Workspace; colours and ready-made pieces in `Menu/Look` (use them for every screen), what lobby pages share in `Menu/Page`; `InventoryScreen.pages` (opens another lobby page); `client/Mirror` shows your soldier, in the lobby from `ReplicatedStorage.Mannequins.<user id>` | Inventory |
| Mouse, finger, controller | `client/Pointer`, `Menu/Touch`, `Menu/Zoom` | Menus never ask the mouse: `Pointer.at`, `.onPage` (on a lobby page), `.onPressed`, `.onReleased`, `.onScrolled`, `.onTurned`, `.onBack`. On a small screen a page is bigger than the screen and moves with a swipe; a page with `turn` (the gunsmith) always fits and gets the swipe itself. Playing a raid with fingers is not built | `Input.device` |
| Gun building | `shared/Gunsmith`, `shared/Items/GunParts`, `shared/Menu/GunsmithLayout`, `client/GunsmithScreen`, `tools/gunsmith_data.py`, `tools/preview/gunsmith.*` | `Gunsmith.gun(item)` (what a gun does with its parts), `.factory(item, newUid)` (the parts it comes with), `.check`, `.swap`, `.spots`, `.choices`, `.layout`; `GunsmithLayout.loose(gun, owned)` (which of your parts fit, and where); `Inventory.fit` and the request `fit` | Items, Guns, Inventory, part models at `ServerStorage.Assets.GunParts.<id>` |
| Wearing gear | `shared/Wear`, `server/Wear`, `server/Uniforms`, `hideout/server/Mannequins` (you, dressed, for the stash screen), `client/Wear`, `client/Sleeves`, `shared/View/Sleeve`, `client/Vision`, `client/UniformScreen`, `shared/Items/Headwear`, `shared/Items/Bodywear`, `tools/wear`, `tools/upload`, `tools/preview/soldier.*` | `Wear.follow(character, person, uniform?)` dresses a player, enemy or body, `Wear.swing` (visor and night vision), `shared/Wear/HeadLight` (helmet lights, attribute `HeadLight` is the id of the one that is on; enemies notice it), `Rules.clash` (what can't be worn together), `Rules.armor` (a visor only protects when it is down), `Uniforms.of(player)`; attributes `NightVisionDown`, `VisorDown` | `Characters`, item models in `ServerStorage.Assets.Wear` (below) |
| Anti-cheat | `server/Guard`, `server/Aim`, `server/Walls`, `server/Near`, `shared/Suspicion`, `shared/SpeedGuard`, `shared/Sight`, `client/LootNear` | `Guard.note(player, kind, detail, share)` for anything odd; `Near.players(at, radius)` for who may hear about something; `Sight.reaches(from, at)` | `Saves.Data.watch`, `GunServer.onAsk` |
| Work for every player | `server/Turns` | `Turns.every(seconds, list, run)`: each of them gets a turn that often, a few in each frame, so a full server never does all of it at once | |
| Map | `shared/Map`, `server/Map`, `client/Grass`, `tools/map`, `docs/MAP.md`, `docs/halvard-map-plan.png` | tagged parts, listed in `docs/MAP.md`; `Map.start()` runs before anything that reads them | nothing |

## Small things about items and wounds

- `Items/Facts` says what an item does, one fact a line with its number, so two things can be held next to each other. The traders' page shows them, and so does the inspect window (`Menu/InspectLayout`; `Menu/Compare` picks what it is held next to, `client/Turntable` draws the item to turn).
- A gun takes one more cell in length with a big suppressor (`Inventory/Grown`: its model is half a stud or longer) and one more in height with a magazine bigger than its usual one. `Inventory.size` knows it, so never read `def.size` for an item that exists. A part that would push the gun onto something else is refused (`grow`). In an old save such a gun moves to a free place (`Inventory.repair`), then into a parcel.
- The picture of a gun shows what is on it. `Items/Pictures` has guns as they leave the factory, with their usual magazine in; `Inventory/Shown` says when that is wrong, and gives the gun as text (`Gunsmith/Written`) for the `gun` of a sheet element. `client/GunPicture` then draws it from the light models. Pass it wherever a layout shows a gun: `picture = item.id, gun = Shown.of(item)`.
- On the inventory screen: `Menu/InventoryMoves` turns every click into one request and says beforehand why it won't work, `Menu/Reasons` has the words for that. `Menu/ChoiceLayout` is the right-click menu, `Menu/SplitLayout` asks how many of a stack. The stash is packed by hand: Eren wants no filters, search or Sort button over it. Holding something at the end of a column scrolls it.
- `Progress/Needs` knows what the running quests still want. Those tiles have a gold left edge, and the inspect window says which quest. `Progress/Wanted` does the same with a pale edge for what the next level of every station still takes, and for kinds players put on their own list ("Look for more"). The raid server works it out when they arrive, because nobody can look at their hideout from there. `Items/Uses` says what a thing is good for at any time: swaps, recipes and stations. It reads them from the lists, so nothing has to be written twice.
- Every fallen player leaves a `soldier_tag` with their name and level in the slot `tag` of the body (`Saves.die`). It can only be taken; a higher level is worth more.
- A heavy wound stays fresh for three minutes after it was closed (`Body.close`). Running can open it again as a light bleed (`Health.strain`).
- The comma twice drops the backpack.
- Injuries stay after a raid (`Health/Injuries`, `server/Injuries`, `hideout/server/CareDesk`): what is badly hurt heals slowly by itself, faster with a medical room (`Home.help(player, "mend")`), or at once for Marks in the lobby. Energy and water go home the same way: they fill up by 4 a minute, somebody who died has 70, nobody starts a raid with less than 50, and below `LOW` the lobby says so and offers a meal with the treatment. In a raid a lost stomach burns both five times as fast (`EMPTY` in `Health/Body`). Not up to level 5 and not for drifter runs. `ON` at the top of `Health/Injuries` turns all of it off.
- A grenade can be laid as a tripwire ("Set as tripwire" in the right-click menu, in a raid): `Grenades/Tripwire` finds the wire's two ends, `server/Tripwires` keeps it and sets it off, `client/Tripwires` draws it and offers to cut it.
- Aiming over a sill, a wall or a crate rests the gun on it, a bipod also on the ground (`Guns/Rest`): less kick, less shaking.
- Nothing on the screen gives away what lies in total darkness: `client/Dim` says whether any light falls on a thing, and `client/Interact` asks it.
- What a blow does once it lands is `shared/View/Contact` (air, a person, something hard): where in the swing the weapon is then, how it shakes and what the view does. `client/Melee` looks in the same fan as the server which of them it is; damage stays the server's.
- A blast and a flash go through `shared/Effects/Daze`, drawn by `client/Grenades/Senses`: a shove away from the blast and a few seconds of swimming sight close by, a tremble up to 380 studs. A flash may only ever be one rise and one slow way back, however many go off (`tests/daze`): flicker can hurt people. The setting "Stun grenades" makes it dark instead of white. Inside smoke (`Cloud.inside`) eight sheets of it hang in front of the eyes.
- What a shot feels like is `shared/View/Recoil` (how much, per shot) and `shared/View/Kickback` (how it arrives, rattles and finds back; the view and the gun). `GunController` and the preview films go by the same steps. What a hit does to you is `shared/View/Struck`: every part of the body has one line (how the view snaps, how far you sink, what the gun does), and with the setting "Being hit" turned down the knock goes into the gun instead of the view. One hit after the other leaves the gun hanging no lower than one does for long, so whoever is hit first can still shoot back. Being shot at is `Effects/Strain` (close misses, bullets into the wall within `BESIDE` studs, shaking hands, heartbeat); it settles over about 16 s and has its own setting, "Under fire". Sounds of your own wounds are in `client/Hurt`, from `hurt/`; without uploads the old hit sounds play. What sets a pistol, a shotgun or a machine gun apart beyond its round and weight is one line per kind in `shared/Guns/Feel`, as shares of the usual rifle; how much gun there is to move about (`Sway.heft`) comes from the time it takes to aim. The moves of a gun worked by hand are in `View/Cycles`. The lit mark in a sight is `shared/View/Reticle`, drawn by `client/SightGlass` on whatever mesh of the gun is called Lens or Glass. A sight with `least` in `Gunsmith/Numbers` can be turned: with the eye at it the mouse wheel goes from there to `zoom` (`Guns/Scope`), or in one throw if it has a `lever`. It stays as it was left, per gun.
- Roblox starts and stops a body at once, so `client/Mover` asks the controls which way they want and walks there itself with `Movement.glide`: speeds, slower sideways and backwards, how fast it builds up and stops are all at the top of `shared/Movement`. `shared/View/Tread` counts the player's own steps; the camera (`GunController`), the gun (`View/Sway`) and the footsteps all go by it. To walk from a script set `Mover.steer`.
- The wheel sets the walking pace, with the crouch key held the height of the crouch. Steps are as loud as the real speed (`Senses.steps`, for enemies and players alike). `LoadShare` also makes leaning, getting up and climbing slower, jumps lower and steps louder; above 0.7 of it walking and getting up cost breath (`Stamina`).
- What is slower than a step is `shared/View/Heave`: getting down and up go through keys (eyes, tilt, how far the gun sinks), crawling goes in pulls (`surge` is the speed within one, on average 1), a run that stops throws the head forward, a lean and the bag come after the body, a deep drop ends on a knee. While `firm` is false a hand is on the ground: no shooting or aiming. `plants` says when the left hand is down there (`FreeHand.reach("plant")`). The setting for bobbing turns the tilting off, never the height. `tests/heave` checks that the view always comes back level; `tools/preview/weight.luau` films it with a gun.
- `tests/legs` runs the real `client/Mover` in a world of boxes: `moving.spec` checks it, `tools/preview/legs.luau` films it.
- The jump key gets over what is right in front (`shared/Climb`, `client/Mover`): up to 3.6 studs in one flowing vault at a run, up to the chest from a walk, and up to the head (5.6) as a slow pull-up. It costs breath by height and load. Both the enemies (`Ai`) and `client/Footsteps` hear it through `Climb.noise`, from how the body really rises. Landings too, by how fast they came down (`Climb.landed`, `Senses.landing`). The climber's client also says where the hand goes (`Climb` message, checked by `Climb.write`), only so that others see it: `View/ClimbPose` puts the hands on the edge and the feet over it. Not with a broken leg, too much weight or something in the hands. The body is carried by the player's own client like any walking; `SpeedGuard` and `Walls` still check it.
- After dying, R watches the squad through their eyes (`client/Watching`, `RaidFlow.watchNext`), never anyone else.

## Awards and boards

`Progress/Awards` reads each award off the record, the level and the quests, so nothing extra is saved and a new one also counts the past. `Progress/Boards` lists the record boards of all players; `hideout/server/BoardDesk` writes down whoever comes through the lobby and reads the best every three minutes. Somebody who once looked very much like a cheater (`Suspicion`, worst 100) isn't written down.

## The main switch

At night the mining town's mains are off: every street lamp and two in three hanging lamps are dead (`Sky/Town.burns`). Whoever throws the main switch in the signal box brings them back for the rest of the raid, the near ones first (`Raid/Mains.after`), and a lamp that was shot out stays dead. `server/Mains` tells everyone, makes the noise enemies come for, and lets go of the electric locks, each with a bell that enemies hear too. A lit street shows players to enemies (`Ai/Glow`), so the switch is a choice. By day the lamps burn anyway and it only opens the doors. Somebody without power at the electric door reads that the switch is in the signal box, and whoever throws it reads which lock opens.

What it looks like comes with the map: a model tagged `MainsBoard` with the pieces `Lever` (turns around the X of its pivot, by the attribute `Down` in degrees), `LampRed` and `LampGreen`, and beside each electric door a model tagged `MainsLock` with the same two lamps. The door itself is an ordinary `DoorPoint` within 5 studs of its `MainsDoor` mark. Without the models everything still works, unseen.

## The army train

In half of the raids a train rolls into the station between minute 10 and 18, waits four minutes and leaves with everyone on board. `Raid/Train` decides when, once at the start of the raid, and says where it is at any moment, so server and clients agree without messages. The list of ways out names it in every raid and never says whether it comes. The server puts the time it stops on the way out's part (`Comes`) 45 seconds before, when its horn is heard, and the time it leaves (`Leaves`) 20 seconds before, when it whistles: a cheat learns nothing that others don't hear. While it stands everyone is told, and enemies keep hearing it. Whoever is inside the part when it leaves is out (`RaidFlow`), and whoever is in its way while it moves dies.

The model comes with the map, tagged `ArmyTrain`, standing where it will stop: its invisible blocks in a folder `Solid`, and one model for each piece that moves (listed on top of `client/Train`). A map without the model has no such way out. `server/Train` takes it out of the world until it is needed. Each client moves its own copy.

## The supply crate

`shared/Raid/Supply` says when it comes (down 5 to 9 minutes into the raid and at least two before the army train, sometimes a second one after that has left), finds open, level ground and works out the way down. The new town is built too close together for that, so it has its own landing places with the words for them (`SupplySpot` in `Map/Marks`), and each is used once before any comes again. `server/Supply` tells everyone where it falls, and after landing there is a solid box to search (`LootRoll` place "supply"), red smoke and a burning flare next to it and enemies who heard it (less far in the town, `supplyTown`, or all of them would leave their posts). `client/Supply` draws `supply_crate`, `supply_chute` and, once somebody looked in, `supply_crate_open`. Sounds: `raid/supply_plane`, `raid/supply_land`. Each player is told the place and which way it is from them (`Supply.from`).

## The town's quiet minutes

Only in the new town (`Mist`). What is far away comes out of the clock all clients share (`shared/Afar`), so everybody hears and sees the same and the server does nothing: the time is cut into slots of 100 seconds, and a fixed throw of the dice says what each brings: shelling behind the hills in the west and north-west (a soft glow in the mist, the blow 4 to 9 seconds later), a flare over the army's fence in the north when it is dark, a helicopter, lorries, a siren. By day that is one of them in about three minutes. `client/Afar` draws and plays them through a sound group without its bright half, which steps back for some seconds after every shot (`Ears.calm`). None of it is a gun, none of it flickers. Three sheds have loose sheet metal that moves in the wind.

Crows (`shared/Crows`) sit in 14 places (`Map/Alive`). They fly up when a player or an enemy comes too close, walking sooner than creeping, or when somebody shoots nearby, always away from whoever it was; they never do it for nothing, so the rule is the same as for the dogs at night. `server/Crows` looks twice a second and writes two attributes per flock; the birds are the clients'. Enemies hear it when a player is the reason (`Senses.LOUDNESS.crows`). They come back after 3 to 5 minutes when nobody is within 45 studs, and are gone at night and in heavy rain. Without the model `Crow` in ReplicatedStorage there are none.

## From the lobby into a raid and back

1. The leader starts. `Rosters` puts the squad on the list of the raid that is filling up now, also from other lobby servers. It leaves after 30 seconds or when it's full. When none is filling up, a raid that left less than five minutes ago and has only one squad in it takes them too (`Queue.follow`; its server writes down who is left, `Rosters.standing`): with few people online two squads would hardly ever meet otherwise. They start as far from everybody as the map allows, and with no enemy near.
2. `Travel` sends them to the raid place with the raid's id. The raid server lets in only who is on that raid's list, once.
3. `RaidFlow` waits for everyone (45 seconds at most), puts squads on the map and starts the 35 minutes.
4. Out, dead or out of time: the gear is saved, the result shows, and they go back to the lobby server they came from. Their squad is still there.

Whoever loses the connection in the middle of a raid can come back until its time is up (`server/Sleepers`; `RETURN` in `Raid/Rules` turns it off). Their soldier stays at the last place the server saw them get to (`Characters.stood`), hurt as it was, and can be shot and searched. The save says at once that they died, and `Data.away` says where they were. The raid server has what takes that back (`Saves.rest`): the save from before and what they carried. When they are back, `Saves` puts both in place before anything else sees the save. The lobby asks before their gear is loaded (`hideout/server/Returning`, `Raid/ReturnLayout`), so nothing can change in between: that is why nobody can end up with their things twice. Killed meanwhile, or given up: then the save stays as it is. A raid with no place for them any more (its server crashed) counts that in `Data.away.refused`, and after two the lobby says it is over.

When the last player goes, Roblox closes the server and its memory is gone. So the save keeps a copy of what takes the death back (`Saves.Keep`), and the server writes down as its last act which soldiers still stood (`Rosters.close`, `waits` in `Raid/Queue`). Only those can go back. The next server of that raid claims it (`Rosters.claim`, one server at a time) and goes on with it until the old end: same place, same wounds, same things, but nothing left to find, no crate, no bosses. Each soldier gets that once per raid, so pulling the plug is never a way to more loot. A server that crashes writes nothing, and one that quits with somebody still in it writes that the raid is over, so then nobody can go back: others may have their things.

 Drifters can't come back. `tests/returning.spec` plays all of it, and `tests/journey` pulls the plug at random and counts every item.

On a bad day of Roblox's (`tests/baddays.spec` has one test for each):

- **Storage is down.** What a raid decided goes through `save` in `Saves`, which sends it again until it is stored. `Saves.settle` keeps people on the raid server until then, because the last one to leave takes the server with them. Nobody starts a raid with a save that can't be stored (`Lobby.start`).
- **The server closes meanwhile.** A last save that isn't stored after 8 seconds is also put into the memory stores (`server/Spare`), and only the very next session takes it from there.
- **A raid's server closes or crashes.** Everybody has what they went in with (`Data.raid` stays set, so the lobby can say so). Whoever got out before with something of theirs keeps it: `handOver` in `Saves` takes it out of the other save.
- **A trip fails**, or Roblox never says another word about it: `Travel` tries five times. Whoever the raid sends back takes the reason along (`Travel.Why`). One line for people who wait goes out with `Travel.tell`.
- **Another version.** Things this server doesn't know wait in `Data.unknown` until a server does. Raise `VERSION` in `Saves` when a save changes so that older servers would break it. A save that can't be repaired is closed untouched.

Places on the map: a `PlayerSpawn` part lies on the ground and faces where people should look (attribute `Group` joins several into one place). An `Extract` part is the zone to stand in; its attribute `Id` is one from `Raid/Extracts`, which says what it asks for. One with `together` opens only while everyone of a squad who is still alive stands there, two at least, and lets them all out at once.

What a player sees of it: three questions (`Raid/GoLayout`: who, where and when, ready; what follows from the choices is in `Raid/Going`), the page that counts down, the loading screen (`src/first`), and in the raid the wait for the others and a few words on where one is (`Raid/HudLayout`). The last four share the pieces of `Raid/ArriveLayout`. The places on the map of step two are data in `Raid/Grounds`, drawn on `Map/Valley` (its height lines, woods and trees come from `tools/map/valley.py`; a name that would lie on houses or roads gets a `label` of its own): only one marked `open` can be gone to, and `NOW` is the one the raid place holds. When another one is built, the server has to learn which place a raid is for.

The game is two places: the lobby (`Hideout.rbxl`, the start place) and the raid (`Raid.rbxl`). They find each other by name: the raid's name has "raid" in it, the lobby's doesn't (`shared/Raid/Places`). Until both are published, and in Studio, nobody travels: the raid place gives everyone a new life instead.

`server/RaidLog` writes one line into the server's log whenever somebody goes in, comes back, gets out, dies, loses the connection or is still inside at the end, with all they carry. The game's owner reads it in the game: F9, Log, Server. Look there first when somebody says that gear is gone.

## Quests

Quests are data in `shared/Progress/QuestList`; three daily ones and a weekly one are worked out from the date in `Daily`. Never change the `id` of a quest: it is in people's saves. Kills, ways out and things left behind count at once, so dying doesn't undo them. Handing in and rewards happen in the lobby, from and into the stash.

The quest page (`Progress/QuestLayout`) is a table of all quests with the chosen one beside it. Its trader looks out of a frame: the page has a hole there (`Page.start`), and `Set.face` places the camera so that their head and shoulders fill it. `Quests.where` is the place in the table.

A quest is only offered where it can be finished. `shared/Map/Here` says which parts of the map there are, from attributes on Workspace: `Places` ("station_street,miners_flats"), without it `Chart`, without both the old town. `Foes` names kinds of enemies that live somewhere on this map besides those `Zones` lists, and `At_<part>` (a CFrame) where a part was moved to. Spots, zones and ways out each say in `part` what they belong to. Lobby and raid need the same attributes. What comes after a hidden quest is hidden too.

`shared/Progress/Spots` holds the places for leaving, photographing and finding things; `RaidProgress` lays an invisible `QuestSpot` part at each. A thing to `fetch` is no loot: only the one with the quest sees it (`client/Finds`), it counts once they get out alive, and it is lost when they die. One that lies in furniture (`inside`) shows once that is open. Move the furniture and the spot has to move with it.

All quests can be finished in the new town (`Places` = "station_street,miners_flats,station"), and `tests/progress.spec` keeps it that way. The old town has only those that need no place. When the town changes, check that people can still walk to every spot and mark.

Kills can ask for a sort of gun (`Guns/Sorts`), a distance in metres (`far` at least, `near` at most), a suppressor (`quiet`), the dark (`night`, from the raid's own hour), a zone (`zone` for who is hit, `from` for who shoots) and who it was: miners are known by their uniform. With `once` all of them have to happen in one raid, or the count starts again.

A `build` task is a gun to measure: `Gunsmith/Measure` works out the numbers, the same ones the gunsmith's page shows, and `Progress/Orders` compares them. The player picks which gun of the stash goes (`Orders.all`, the cheapest first) and is asked once more; one that is worn never goes. The gunsmith's page shows the order over the numbers while a gun of that sort is on the bench. `tests/smith.luau` proves that each order can be built from parts that are for sale.

Shop goods that wait for a quest stand in `quests` in `Traders/People`. One of the listed quests is enough, so list one from each map.

`lune run tools/career` plays the first ten hours of three sorts of players with the real loot, prices, quests, levels and hideout, and prints how they go. Run it after changing any of those; `tests/career.spec` keeps the wide bounds.

## Pages of the lobby

A page is a module with `solve(width, height, notes)` (a sheet, from `Page.start` and `Page.finish` in `Menu/Page`) and `click(action)`. Add it to `PAGES` in `client/LobbyScreen` and its tab to `Look.pages` or `Look.more`. It can also have `soldier` (the view of your soldier behind the page, a `Set.Shot`; with `true` after it the place stays empty, dim behind the page: `Page.VEIL`), `open` (returns why it can't open now), `close`, `grab` (a click on nothing) and `turn` (a swipe). The action "back" is taken care of.

## What enemies read from the map

Parts with these CollectionService tags, invisible and without collision. Without them a raid has no enemies.

The new town brings none of them: they are data in `shared/Map/Marks`, with its ways out and where squads start, and `server/Marks` lays them when the map has that part. If a map brings parts with one of these tags itself, or an `Extract` with the same `Id`, ours are left out. The new town is small, so enemies appear closer (`Waves.SMALL`) and bosses are rarer (`Bosses.SMALL`) and never next to a start. Each area gets its first drifters at its own moment in the first minutes (`calm`), and they go after a noise only within `pull` studs. A raid takes four squads and 10 players (`Raid/Rules`): with more, half of them are dead within two minutes. `Raid/Spawns.assign` draws four of thirteen starts, as far apart as the draw allows. Whoever has had no enemy within 90 studs for two to three and a half minutes hears some come past (`Ai/Visits`): the nearest group of drifters takes its round by the next house, without knowing of anybody. All of this comes from whole simulated raids (`tools/raids` in the project's files).

- `EnemySpawn`: a group can appear here, with about 10 studs free around it. Attributes `Zone` (name), `Danger` (0 to 1: better shots and gear, 0.3 if left out), `Kind` (who the place is for, drifters if left out).
  - A boss's `Kind` is the `place` in `Ai/Bosses`: `foreman`, `dispatcher`, `brandt`, `ferryman`. He only comes when the map has his place. Set `built = true` there in the same pull request, a test compares it with the map.
  - `lookout`: a place for one, high up at a window or a railing no higher than 3.6 studs. It needs no free space around it. At most three of them are used in a raid.
  - The Undertaker and the cordon soldiers use the places of the drifters.
- `EnemyPatrol`: a place worth walking to, with the same `Zone`. Order doesn't matter.
- `PlayerSpawn`: the first enemies stay away from here.

Every `Zone` for drifters needs its numbers in `Ai/Waves` (how many at the start, at most at once, and over a full raid), a test compares them with the map. One player alone meets about half.

Cover needs no marks. Neither do doors, windows and stairs: `Sketch.wall` and `Shell` write them into `sketch.openings` by themselves; one cut in another way is added with `Sketch.opening`. Enemies see through parts with a transparency above 0.2.

## How hard enemies are

`lune run tools/fights [times] [new|usual|good] [row]` plays fights with the real rules and prints how often the players win: one player and a squad of three, each with starting, middle and top gear (in brackets: how many of them live). Run it after changing `Ai/Kinds`, armor, rounds or health. The aim: starting gear beats a lone Drifter most times and a boss almost never; a squad of three with middle gear beats most bosses about every second time.

## Storage cases and boxes

An item with `keeps` is a storage case: it only takes what has one of those fields, and holds things only while it lies in the stash (`carry = true` is the exception). An item with `pack` is a closed box; the request `unpack` puts what is in it in its place. On the inventory screen any bag or case that isn't worn opens with "Open" in its menu; that is only on the screen, nothing is asked from the server.

## Trophies

An item with `trophy = true` belongs to one boss: he always has it (`carries` or `wears` in `Ai/Kinds`), it is in no crate and no shop sells it. It needs a price, because traders buy it.

## How an enemy gives itself away

The attribute `Mood` (`shared/Ai/Mood`) says where its eyes are: `calm` (down at the road), `wary` (heard something or lost someone: the head sweeps left and right), `on` (has seen someone and stays on them). `View/BodyMotion` turns the head. A miner's cap lamp (`helmet_miner` in `Wear/HeadLight`) is always on and follows the head, or whoever he has seen; `client/Lamps` draws it with a shaft in the mist, makes it blink when he is hit and die with him.

Drifters shoot one round at a time (`tap` in `Ai/Kinds`): first they look at you for a second or more, then the first round goes past on purpose (the barrel really points there), then they correct. That is only for somebody who is surprised: once a round has gone either way between them and a squad (`Mind.inFight`), nobody in it misses on purpose and all of them react in 0.6 of the time. `lune run tools/duels` prints how long a player lives who does nothing; `tests/duels.spec` holds the limits.

## What the dead have on them

What is in an enemy's pockets and backpack is `pockets` in `Ai/Kinds`: weights by sort of thing (LootRoll's sorts, with "other" split up into `key`, `tool` and `valuable`), by item id, or `round` for loose rounds of their own gun. `Ai/Pockets` picks from every item with a price, so a new one turns up by itself. Things only one kind has are `carries`; `Kinds.dressed` gives somebody in certain clothes (a miner's) other pockets. A dead player leaves everything but what is in `Inventory.KEPT` (secure box, blade, armband, special slots); the armband is still seen on the arm (`stays`).

## What enemies shout

An enemy's model has the attribute `Voice`: a word and a number that goes up with every shout, such as `surrender 3`. It makes no sound; the game has no voices. The words are `contact` (tells friends where someone is), `there` (the same on first sight, pointing at them), `go` (waves on a friend who goes round), `surrender` (badly hurt, hands up, gives up for some seconds), `flee` (runs away), `charge` (the Foreman goes in, his guards shoot), `call` (the Dispatcher asks for help on the radio), `rage` (one Brandt brother saw the other die) and `down` (a friend was shot, or lies there dead). How often a kind of enemy loses its courage is `breaks` in `Ai/Kinds`; guards and the boss never do.

The Moles hunt in their own way (`Ai/Stalk`, nature `stalk`): they follow a noise in silence, stand still while somebody looks their way, slip out of sight when that lasts, and strike from behind, or when the hands are busy looting, healing or loading. A lamp in the face sends them off at once. What somebody is doing comes from `World.sight`; on the server that reads `HandsBusy`, `Reloading`, `Searching` (set by `InventoryServer`) and the lamps. Nobody of them comes until the map has an `EnemySpawn` with the `Kind` `mole` and `built` is set in `Ai/Bosses`.

## What sort of people they are

`Ai/Builds` says what enemies have put on their guns. A kind in `Ai/Kinds` names its `builds`; each build is a list of steps, and of every step the first part that fits this gun goes on. `Gunsmith` decides what fits, so a build works for any gun. The parts are real: they change recoil, aiming and light for the enemy as for a player (`Builds.used`), and they drop with the gun. A new gun or part needs nothing here.

`Ai/Characters` has one table for each sort of person: `ordinary` drifters, `clumsy` miners, `trained` soldiers of the cordon and `firm` for everybody with a name and whoever is paid by one. It says how often somebody freezes, what a friend's death does to him, whether he changes his place behind cover, when he loads, how long he searches. A kind in `Ai/Kinds` names its `character`; a `Look` can name another one, so that whoever wears a miner's clothes fights like a miner. How well they shoot is still `skills`; a character only bends it a little.

While they wait, the attribute `Idle` says what they do with themselves: `look`, `lean` (a wall is right behind them), `talk` (two face each other), `gun` (looks it over), `crouch` or `road` (watches the longest view). It is nil as soon as there is something else to do. `View/Reflex` shows it.

What a squad does together in peace is in `Ai/Outings`. The first of them picks a place from `World.haunts` (`server/Ai/Haunts`: parts tagged `Fire`, up to the size of a drum, and all furniture of `Map/Containers`) and the others come along. At a fire they stand in a ring with their hands over it (`Idle` = `warm`), from three on one of them stands 12 studs away with his back to it. At a cupboard one searches (`search`, which opens its doors with `Containers.rummage` and takes nothing) and the second watches the room. Fires draw them at night, cupboards by day. Two on their round walk side by side, each looks to his own side, at night with the light. A noise ends all of it, and with both hands busy the gun hangs from its sling until then. `Marks` puts flames into the two drums of the new town; `Lit` says that the map has a light there already.

At night a fire is a camp: from three people on some sit, one eats, and all but two may sleep (`BodyPose.SEAT`). The guard walks round it, brings his gun up now and then and shines about (`order.lights`), and after 30 to 60 seconds somebody from the fire takes over. Who sleeps sees nothing and wakes from loud noises only; who has just looked into the flames sees worse for five seconds. As soon as they know of you they leave the light of the fire (`Fights`, `outOfLight`). A gun flash in the dark gives you away (`Mind.flash`) and they fire blind at it for a moment.

At night from two people on they also go to bed (`Outings`, kind `bed`). `Map/Marks.bed` has every bed of the new town: the part is solid (the town's files only draw beds) and the attribute `Side` says on which side one gets in, 0 for a bed nobody can reach. Up to two lie down, one always stays awake in the same room, shines through the doors and after 70 to 120 seconds goes to the bed, wakes the other and has it. For the game a sleeper's root stays anchored beside the bed in the collision group `Debris`; the joints put the body into the bed (`BodyPose.bed`, `Posture` and `Reflex`, attributes `Bed` and `Laid`), so what one sees is also what one hits. Who dies there falls from the bed (`Bodies`, `rise`). Groups in the new town are mostly one or two people, so at night up to two areas begin with a group of three for it (`Waves.CAMPS`).

Nobody stands and stares. An enemy who sees you while the barrel points into a sill or a table (`Body.shut`) gets up, goes to where eyes and gun are both free, and shoots at what is in front of you if there is no such place (`Fights.unblock`). Who lost you by a step of his own takes it back. With nothing left to load he runs or gives up (`Instincts.empty`), a boss looks for better cover. A dying body falls to where a whole body has room: `Collapse.aim` looks in 16 directions and `guide` leads head and chest there for the first 0.9 seconds.

Two groups of enemies run into each other in about 6 of 10 raids (`Ai/Clashes`, carried out by `server/Ai/Director`): two or three soldiers of the cordon, as many as the people they find, set out for a group 120 to 330 studs from the nearest player. Once between minute 5 and 11, in 3 of 10 raids again between 15 and 24, and two minutes away from everything else that has called `Beats.add` (`server/Beats`). They fight like anybody else. Only soldiers and ordinary people of the town are each other's enemies (`Kinds.rivals`); others come to such a fight from 90 studs at most and otherwise only prick up their ears (`Mind.listens`), or one shot would empty the town. The last one of those who were found runs for the next group, the patrol searches the dead (`squad.strips`), walks to the nearest gap in the fence and is gone once no player can see it. What the dead leave is battered and half used up (`Kit.spent`).

The Foreman counts his people (`Ai/Rollcall`). Shortly after he comes, and then about every minute and a half, he walks to the hanging rail (a part tagged `Iron`) and strikes it three times with his ram (`Idle` = `strike`, event `IronStruck`, drawn and heard by `client/Irons`, audible 520 studs away). Every guard answers with a knock (order `here`), so who listens knows how many there are. The first time in a raid that they know of somebody, one of them runs to the rail (`Rollcall.alarm`: whoever is nearest within 60 studs, a guard before him) and strikes it five times, fast. The last guard walks 42 to 68 studs away on his own as long as nobody is dead. If one died without being found, his answer is missing: five fast strokes, all lamps go out, the guards look for him and nobody walks alone again. Alone he strikes and nobody answers. In a fight he waits out of sight (`Natures.away`) until he charges, and holds his fire beyond `Kinds.reach` (90 studs), because he has a shotgun. `Fights.keepApart` stops a step only when it would end next to a target that is already close, otherwise nobody could charge.

Whoever has a gun comes no closer than 12 studs to somebody they see and backs off below 8 (`Fights`, `keepApart`). A blade comes to arm's length, 3.3 studs, for the blow, and stays 5 studs off and goes round between two (`Natures`, `duel`); such steps go straight there without a path (`order.near`). A shotgun holds its fire beyond 105 studs (`Gunner.reach`).

`Page.finish` draws the strip with all pages along the bottom; its tabs send the action `go`, which `client/LobbyScreen` handles for every page.

## Guns and rounds

A gun's numbers aren't tuned. `Guns/Figures` has the real figures (weight, fire rate, bullet speed, accuracy, magazine), `Guns/Points` where its parts are, and `Guns/Make` turns them into recoil, handling, heat and reload with the same rules for every gun. To change how a gun plays, fix its figure or the rule. The item in `Items/Guns` comes from the same table, so a gun with figures, points and fitting data is in the game once `Guns/init` lists it. How it's held and reloaded is per kind (`View/Holds`, `View/Reloads`), never per gun.

Guns without a magazine (shotguns, the revolver, the coach gun, the clip-loaded rifle) keep their rounds in the gun item itself: `gun.inside` and the item's `holds`. A reload is then a chain of steps, open, round or clip, close, and `GunState.finishReload` starts the next one; `GunState.stop` closes the gun early, which firing does too. `Inventory/GunLoad.finish` moves the real rounds for each step. Bolt and pump guns set `gun.action`; `View/Cycles` says when the hand works it after a shot, inside the time the fire rate allows. A shell with `pellets` sends off that many bullets.

How long a reload takes is worked out, too. `Guns/Loading` makes a gun's times from its feed, where the well is (behind the grip, in it, or ahead) and whether the magazine is hooked in; `gun.reloadTime` is for a magazine of the usual weight, and the one that goes in makes it longer or shorter: `state.hefts`, one for every spare, counted by `GunLoad.heft` on the server and sent along, so both sides plan the same end. Others see a reload's real length in the attribute `ReloadTime`. A second press within `GunState.HURRY` turns "loaded" into "fast": the old magazine is handed to `GunServer.onUse` and lies on the ground. `Wear.kind` says how a gun jams (dud, case, feed, stuck) from its cause; `Wear.roll` draws when and which ahead of time, on the server only.

`Items/Ammo` has every round. Its price follows from what it does. After a change to a gun's price, a round, armor or a helmet, look at who wins between players: `lune run tools/gear measure <folder>`, then `lune run tools/gear show <folder>`. What to keep: the best kit loses to a cheap rifle with armor-piercing rounds that shoots first about every second time nearby, and nearly never to plain rounds; hollow points are best against bare bodies, plain ones against light armor, piercing ones against plates. SUB rounds are slower than sound, which makes a silenced gun quieter still (`Ballistics.loud`).

How fast a bullet slows down belongs to its caliber (`Make.rounds`, `gun.drag`): small light ones lose their force soonest, and below the speed of sound there is much less to lose. A round's damage and penetration both follow its speed.

How a gun behaves in the hands is one line for its kind and one for how its action works (`Guns/Feel`, `works` in `Guns/Drills`), so a new gun needs only the right `works`. Which way it wanders in a burst comes from its id. `Guns/Steady` says how still the sights stand: stance, tired legs and held breath (the run key while aiming); how fast the arms tire goes by the gun's weight and whether it lies on something.

## How traders pick their stock

Worn gear needs a reason to be picked: `tests/gear.spec` fails when a helmet, armor, rig, bag, headset or pair of goggles is beaten in everything (weight, size, protection, space, what fits on it) by one that costs no more. Colours of one model count as one. What the shop says about an item is in `Items/Facts`.

There is no stock list. `Traders/People` says which kinds of item each trader sells and buys, and up to which price at each level. A new item with a price and a sort is on the right shelf at once; a new kind needs one line there. Swaps are listed by hand in the same file. `tests/traders.spec` fails if a new price lets anyone earn by buying at one trader and selling at another, and `tests/hideout.spec` when a swap and a recipe one after the other do.

A trader's next level takes three things at once (`Traders.level`): the player's own level, trust, which only quests give, and what was traded with them (`traded` in the record: bought, sold and swapped). So nobody buys their way to the best guns.

What lies where is in `Inventory/LootRoll`: a place has sorts (`LootRoll.heap`, finer than the sort on a tile) and single things by id in `also`. How rare something is follows from its price among its own sort (`LootRoll.rarity`: common, uncommon, rare, very rare); nothing too big for a drawer is looked for there. `lune run tools/loot` prints what each container and a raid through a street is worth, and in how many raids each thing turns up; add `weapon=2` or `bin=9` to try another number of them. In the new town only keys that fit one of its doors or ways out are found (`LootRoll.keys`, set by `server/Loot` from the map), in furniture and in pockets.

The Tinker repairs guns and armor for Marks (`Traders.repair`). Prices, loot, quests and trust are held together by `tests/economy.spec`: when it fails after a new item, look at the price first.

Gear from the free start kit has `issued` set. Traders don't take it, so nobody can earn by dying.

## The hideout

Nothing runs in the background: `Hideout.pass` works out fuel, water and Crowns from the clock when somebody looks, so it goes on during raids and while the player is away. A finished stash level gives the stash another id (`@stash_2` and so on), with everything still in it. `tests/hideout.spec` fails if anything can be made for less than a trader pays for it, also through swaps.

Every station, what its levels cost and what they need first (other stations, skills, trust with a trader) is in `Hideout/Rooms`; what can be made is in `Hideout/Recipes`. A station changes something outside the hideout with one line in its `helps`: the server asks `Home.help(player, "thirst")` and gets a factor, 1 without the station. `Hideout/Extras` has the stations that do something of their own: workouts, errands, the hatch, gun wall, gear stands and trophies. What lies on a wall or a stand is saved with the hideout, so it is safe and takes no room in the stash.

It is a real place, on each player's own screen only: one open hall, with more behind its east wall. `Hideout/Place` gives every station at every level as sketches, like a map area (`docs/MAP.md`): `Spots` says where they are and how high the ground is, stairs included (keep that in step with the boxes), `Stations` dresses the six big ones, `Corners` the small ones and `Shell` the shelter itself. The shelter has three looks: `Place.stage` picks one from all levels together. A station with `behind` isn't shown or named before that other one is finished. `client/HideoutPlace` builds it all with `Map/Builder`, puts the lamps out when the power is off and moves the camera: from above, into a room, or walking. `client/HideoutShow` hangs your own guns and trophies up (`Hideout/Pegs`). There is no character: `Hideout/Walk` keeps you out of walls and machines, on the stairs and off the edges with plain maths. `Hideout/HideoutLayout` draws what lies on top. To change a station, edit its level, run `hideoutplace.spec` (it walks to every station) and draw it with `tools/map/hideout.luau`.

Secure containers have no price, so they are never loot, for sale or insured. Everyone gets the small one; the Broker swaps the bigger ones after a quest.

## Worn item models

`shared/Wear/Fit` places all worn gear with one rule: every layer (uniform, armor, rig, pack) is pushed out by what is under it. The measurements in `shared/Wear/Shapes` come from the Blender files. After a worn item is added or changed, run `python tools/wear/shapes.py <folder with the items>`, then `python tools/wear/far.py <folder with the items> <out of tools/upload/export.py> src/shared/Wear/Far.luau`, and then StyLua.

A model goes in `ServerStorage.Assets.Wear.<item id>`, one MeshPart per piece with the names in `Shapes`, facing -Z. Rigs and packs are cut in `_Front`, `_Middle` and `_Back` pieces (`tools/wear/gear.py`), so straps can stretch while pouches keep their shape. The upload tool (below) writes exactly these pieces. In Studio the client warns about a model that is missing pieces or has the wrong size.

The player's own arms wear the same meshes: `client/Sleeves` puts the uniform's arm pieces, gloves too, on the two plain blocks of each arm, where `shared/View/Sleeve` says. `tools/preview/render.py` draws them when it gets a uniform's .blend.

To see gear on the soldier without Studio: `tools/preview/soldier.luau`, then `tools/preview/soldier.py`.

While night vision or a thermal sight is on, `client/Vision` changes `Lighting.Ambient`, `OutdoorAmbient` and `ExposureCompensation` on that screen, on top of whatever `Weather` sets, and puts them back after. Nothing else on a client should set those.

## Sound files

Footsteps have their own recordings for each pace, `steps/concrete_walk_1` and `steps/concrete_run_1` (`client/Steps`); a ground without them uses `steps/concrete_1` for both. Every sound is asked for by the name of its file, such as `steps/wood` or `guns/bastion/shot`; `_1`, `_2` at the end are takes. After uploading, the ids go in `shared/Sounds/Ids.luau` and nowhere else. A name without an id is silent. A new gun names its set from `shared/Guns/Sounds`, where each set says which real guns it is for.

A kind in `Map/Loose` names what it sounds like (`sound`) and how it rolls (`rolls`). `Health/Using` names the sound of eating or using something, and `WorldSounds.item` picks what an item sounds like in the hand from what it is, so new ones only need those. Changes in the hideout are heard through `Hideout/Heard`, whoever makes them.

## Effects

An effect is a recipe: plain data in `Effects/Recipes`, made of a few lines of particles and maybe a light. To add one, write the recipe and call `Pool.play` with its name. How a muzzle looks follows from the powder, the barrel and the part on its end (`Effects/Muzzle`), and how a hit looks follows from the material and the energy left (`Effects/Impacts`), so a new gun or surface needs nothing. A new Roblox material needs one line in `Impacts`.

Everything is drawn by each player's own device and used again: spots, marks, cases and streaks are never made per shot. How much is drawn follows `Speed` like everything else. Smoke that people hide in, flashes and fire have `vital = true` and are never thinned out, so a slow device gives no better view.

`python tools/effects/pictures.py <folder>` draws every picture. After uploading, their ids go in `Effects/Ids.luau` under the names of the files. Until then particles use Roblox's own smoke and fire, and there are no marks. `tools/effects/preview.py` draws the recipes on the real map without Studio.

## Things that react

The server decides what is broken and changes the map itself, so everyone sees the same and whoever joins later finds it that way. Nothing extra is sent: a `Burst` part stays for three seconds and tells the screens what to show and play (`client/Effects/Bursts`).

- **Windows.** Rays pass through panes, so sight and bullets do too. `Fragile.crossing` works out whether a bullet, grenade or blow went through one, and the window is swapped for its `_broken` twin.
- **Lamps.** Hitting a lamp's model within a few studs of its light puts it out for the raid. Enemies see people by `Ai/Glow`: the sky, half of it under a roof, or the nearest lamp that still works.
- **Thin walls.** `Pierce` says what a round has left after a material: wood and plaster by their thickness, sheet metal once, stone and steel over 0.7 studs stop it. `Punch` finds where it comes out. Server and screens use the same two, so holes are where the bullet went. People always stop it.
- **Loose things.** Anything listed in `Map/Loose` sleeps until a bullet, a blast, a blow or a boot sends it off, and is anchored again when it lies still. `Litter` puts them on tables and next to bins and sofas in every area; places are in its list.
- **Rain and water.** `shared/Effects/Downpour` says how rain is made up (three rings of streaks, each about one pixel thin) and finds the edges of roofs; `client/Rain` lets every streak and splash look for a roof first. `client/TownWet` lays a dark shining film over the town's street near the player, `client/WetLights` mirrors the nearest lamps in it. `client/Effects/Panes` lays running drops on the nearest whole windows, `Water` splashes around whoever wades.

## Getting models ready for upload

The whole way from the repository to a private place is in `docs/UPLOAD.md`. What keeps the age rating down is in `docs/RATING.md`; read it before adding blood, items, signs or texts.

`tools/upload/export.py` saves every model as the game needs it: worn gear, items, guns, gun parts and the map's props, each in a folder named like its place in `ServerStorage.Assets`, with a `manifest.json` of meshes, sizes and textures. It reads each file back and refuses broken ones. `tools/upload/check.luau` then compares the manifest with the game's lists. A texture sharper than anyone can see is saved at half, a quarter and so on (`SHARP` says how many pixels a stud is worth on each shelf). Neither uploads anything.

## Guns and their parts

A gun item is bare: `Inventory.new("ar556_sentry", uid)` has no barrel parts, stock or magazine and doesn't fire. Call `Gunsmith.factory(item, newUid)` for one as it leaves the shop. Never read a gun's numbers from `Guns.get` when you have the item: `Gunsmith.gun(item)` counts the parts.

Files in `shared/Gunsmith/Data` are generated by `tools/gunsmith_data.py` from the part list and the `rig.json` of each model. When there are new models, run `tools/measure_parts.py` first (it measures rails, stock ends and scope rings) and then this one; parts without a model stay out of the game. What each part does is in `shared/Gunsmith/Numbers`, by hand.

Where a part sits comes from its slot. `part.place` is only for guns it was measured on (`placeOn`): never use a spot from one gun on another. Sights share a rail through `slot.rail` and `part.foot`: `Fit` slides them along to make room and says "room" when it's full. A slot with `ring` holds a scope by its tube and leaves off the base it comes with; `instead` names the old pad a new one replaces. Points that are missing or wrong in a gun's `rig.json` go in `tools/mended_points.json`. A gun with `tube` set has no stock tube, so `Build.layout` adds `tube_rifle_std` (a model without an item) under stocks that need one. Slings and pressure switches change numbers but aren't shown.

In the lobby everything can be changed. In a raid a part takes a few seconds, and barrels, handguards and the like need the lobby.

To see the screen without Studio: `tools/preview/gunsmith.luau`, then `tools/preview/gunsmith.py`.

Saved builds: `Shared/Gunsmith/Builds` (`of`, `plan`, `put`), saved in `Data.builds`,
asked for over `GunBuilds` (server/Builds). They hold kinds of parts, never items, and
leave the magazine alone. `Traders/PartShop` says which trader sells a part.

## Keeping it fast

- `Speed` has three levels of how much is drawn, from weak phones to good computers. `client/Speed` watches the frame rate and changes the level by itself; anything that can draw more or less asks `Speed.now()`.
- Every lamp of the map is made switched off. `client/Nearby` lights the ones near the camera and gives only the nearest few shadows. It also leaves out pieces of other soldiers that are too small to see, and scopes bring them back.
- Soldiers less than about 16 pixels tall (255 studs) wear the same gear in one colour a piece (`Wear/Far`, worked out from the pictures by `tools/wear/far.py`). `Wear.plain` takes the pictures off, so they needn't be in memory: a well dressed soldier has up to 16 MB of them. They stay on for 20 seconds after somebody was close or in a scope.
- `Speed.pace` says how often a body is moved (`client/Acts`): in every frame close by and through a scope, less often far away, 12 times a second behind the camera.
- Pages are laid out in every frame, but `SheetView` only sets what changed since the last one (`Sheet.change`). So a layout has to be quick: keep what never changes, like the packed goods in `TraderLayout`.
- On the server nothing that runs again and again may look at all of the town for every player: put things that stay where they are in `Core/Cells` and ask for the near ones (loot, doors, lamps).
- Never listen to `workspace.DescendantAdded` or look through all of the world: the map streams in by the thousands. Use tags.
- What is well beyond 768 studs is taken away again (`StreamOutBehavior`), so walking across the map doesn't fill the memory. Whatever a client changed on a part has to be undone when it goes.
- The server only has the trunks of trees (tag `Tree`). `client/Trees` draws the tree on them: whole nearby, the light `<prop>_far` model further away. A new kind of tree needs both.
- Guns in other hands and on the ground (`client/Lying` draws what lies about) are the light models (`GunsLite`, `GunPartsLite`), your own is the full one. `Pieces.of` takes the full one where there is no light one.
- All models are in `ServerStorage.Assets`, because what is in ReplicatedStorage is sent to everyone before they can play. `Shelf.start(first)` puts out what every client needs at once; the rest moves to `ReplicatedStorage.Assets` when a client asks. Never look in those folders yourself: `Models.find(shelf, id)` (`shared/Models`) finds one on the server, and on a client `Models.with({ "Guns/<id>" }, act)` (`client/Models`) runs `act` when it has come. `client/Ahead` asks early for all that the player carries.
- Inventory pictures are uploaded at 96 pixels for a cell, 192 at least (`tools/upload/plan.py`): pictures on the screen stay in memory at full size.
- The loading screen is in `src/first` (ReplicatedFirst), so keep that folder small. `client/Arriving` lists what has to be there before the game shows; each step has a longest time. `client/Leaving` keeps the same screen up between two places. To see it without Studio: `tools/preview/loading.luau`.
- `lune run tools/speed/join.luau <out>/manifest.json` estimates how long joining takes and how much memory a full raid needs.
- Shadows are only thrown by things at least one stud wide and high.
- A low level may never show more than a high one. Leaves, walls and all that a head could be behind (`Speed.slight`) are drawn on every level, the mist ends at the same place, and the lamp nearest to the camera always throws shadows, or it would shine through the wall at who stands behind it.
- `client/Clutter` leaves out of the town the cloth in furniture that is still shut (parts named `...Folds` and `...Packing`), furniture behind the mist, and slight things that are only a few pixels big. New cloth in furniture needs one of those names.
- `tools/speed/town.luau` and then `tools/speed/town.py` count what the views of a finished copy cost at each level, its lamps at night, and the download before one can play. Walls hide nothing there, so compare the numbers only with each other.
- `lune run tools/speed/count.luau <out>/manifest.json` counts triangles, meshes, textures and lamps of a full raid, with the manifest of `tools/upload/export.py`. Run it after adding an area.

## Checking the hands

`python tools/holds/touch.py <claude-items> <out>` puts every gun, grenade, melee weapon and item to use in the poses of the game's own code, in first person and on the soldier, and measures how far each hand is from the real model. `holds.md` lists the poses and items where a hand floats or only touches with its edge. `tools/holds/draw.py` draws any of them. Run it after changing `View/Holds`, `GunPose`, `CarryPose`, `HandPose`, `UsePose` or `ActPose`.

No hand is placed by eye. `Guns/Grips` has the underside, the magazine and the bolt or charging handle of every gun, measured on its model, and the poses put the hands there. After a new gun or a changed model run `python tools/holds/grips.py <claude-items>` (after `tools/gun_points.luau`). `tests/holds.spec.luau` fails when a gun isn't measured or a hand is off it in any pose.

## Cheats

The server decides everything. What can't be is refused or undone on the spot, and told to `Guard`, which adds it to a score that halves every ten minutes. Score, counts and the last 20 notes stay in the save (`Data.watch`), and passing 10, 30 and 100 puts a line starting with `[Guard]` in the server log.

- **Put back:** too fast, in the air, through walls (`Characters`). After a pause in the connection people may catch up on 3 seconds of walking, and the way is looked at with pathfinding.
- **Refused:** things further than 9 studs away or behind a wall; shots faster than the gun, without rounds, or with the muzzle behind a wall. A muzzle far beside the line of fire shoots from the head.
- **Only written down:** hits on someone they weren't looking at, bursts without recoil, nearly only heads from afar, values our client never sends.
- **Kicked:** a message only the server sends, or thousands of messages at once. Nothing else, because a bad connection can look like anything above. Nobody is banned.

A new message goes in `NAMES` in `Net`, and in `FROM_CLIENT` if clients send it; without that the sender gets kicked. Don't use `FireAllClients` for something that happens in one place: a cheat shows everything a client is told. `Near` says who is close.

What stays possible: Roblox sends every body within streaming distance, so a cheat can show people through walls, and careful help with aiming looks like a good player.

## Gun moves

`Guns/Drills` says how each real gun is worked: which reload it needs, how far its action goes back, whether it stays open when empty and whether the handle goes along. A new gun needs one line there and no new moves. `View/Reloads` has the moves of each kind of reload (loaded, fast, empty, one for each kind of jam, a look at the magazine or at a jammed port, or open, round, clip and close) as shares of its time: where each hand is, what moves, what is heard. The hands go between named places, which `View/GunPose` finds on the gun; `View/GunParts` moves its bolt, slide, pump, cylinder, barrels and feed cover (with the sight on it, `sight` and `rail` in `Drills`). `weighed` adds to every magazine the stop at the edge of the well and how the gun gives way; `fast` is made from `loaded` and is the same second for second until the old magazine is out, so don't write one by hand. A gun whose magazine would be off the screen is held out and up while it is changed.

To see a gun's moves without Studio: `python tools/preview/moves.py <claude-items> <out> <gun id>:draw,fire,loaded,fast,empty,jam,look,check,away` films them with the game's own code and the real model, with sound when `--sounds <guns/parts>` is given; `--every 6` writes single pictures instead. After that run `touch.py`, above.

`Guns/SoundLeads` says how long into each recording its click comes, so a sound is started early enough to land on the move. Run `python tools/sounds/leads.py <guns/parts/handling>` after changing a recording. `client/RoundInHand` shows the round or clip that goes in next.

## Notes of the private test place

While Workspace has the attribute `TestNotes` (only the build for a private test sets it, never the project files), both places write down what a tester won't: errors and warnings on server and client, what didn't load, frames and memory every minute, START, trips and loading, who went in with what, who died where to what. F8 marks "something is wrong here" with place, time and direction. `shared/Notes` is the rules, `server/TestNotes` keeps the book, `server/RaidNotes` adds what only a raid knows, `client/TestNotes` is the tester's half.

Nobody's name or number is in a line: the game's owner is "owner", others are "friend 1" and so on, and `Notes.clean` takes names and ids out of error texts. Once a minute the lines go into the data store `TestNotes_1`, one entry for each server; nothing leaves Roblox. `tools/notes/page.py` makes one page out of them. New lines: `TestNotes.add(player, kind, text)`.

## Hands without a gun

`Health/Using` has one line per medical item, food, drink and quest tool: the kind of move, which mesh of the model comes off, turns or is eaten, what cloth goes round the arm, and what comes out of a bag. `View/UsePose` has the moves (`Forearm`: round it, tightened on it, pressed along it, into it, stitching; `Mouth`: to the mouth, piece by piece out of a pack; `Things`: out of a bag, set down, a photo; `Wrap`: the roll that goes round, which bags, splints and stitching end in) and finds the lid, roll or rod on the model itself. The server says which zone is treated: for a leg the player's own shin is pulled up in front (`Common.lay`, `Sleeves.shin`), for the right arm the whole move is mirrored, everything else is done on the left forearm. `client/Health/Treating` plays them for as long as the server says, with the sway and steps of the gun. What others see of it is `ActPose.use`.

Every move first makes a plan of its times and only then poses. Its `beats` are the moments something is felt and heard: a jolt of the hands and a short sound out of `hands/`. So a sound can't drift from its move: change the plan, and both change. Weight comes from `Ease.land` (sets off slowly, arrives with speed, goes a bit too far, settles) and `Common.notches` (small moves with a stop in between). As long as not every sound of an item is uploaded, its one long recording plays instead.

Throws and swings (`View/HandPose`) run through their keys without stopping at them; only the pulling of the pin comes to rest at each. Their `head` leans the view, and `client/Arms` does that, with the sway of the arms, for everything held without a gun.

The left hand also leaves the gun by itself: `FreeHand.reach(kind, place, item?, done?)` pushes a door, rattles a locked one, turns the real key, picks something up or searches (`View/ReachPose`). `done` runs when the hand is there, and `FreeHand.linger` keeps it on something that moves. `FreeHand.own` sends it to the helmet (night vision, visor, lamp) or to a switch on the gun, and what was asked for happens when it is there. It is only for the eyes, except that doors and locks wait for the hand before the server is asked.

A tap on F pushes a door open or shut; F held eases it at `Map/Doors.SLOW`, quietly, for as long as it's held, so it can stand open a crack or at any other angle. Meshes named `Handle...` in a door's model, with their pivot on the axis, turn down first.

With the sprint key down F kicks a shut door (`Map/Doors.KICK`, `View/KickPose`). An unlocked one flies open and throws whoever stands right behind it off his aim. A door with a key holds, unless its `DoorPoint` has `Weak`; a few that a raid finds shut are barred, have no key, and give after three to five kicks. Metal and electric locks (`Mains`) never give. A locked door only offers the kick once it has been tried by hand. Half of the doors the map leaves wide open are found shut in a raid, and some stand open a crack (`Doors.found`; a `DoorPoint` with `Stays`, and everything in `Doors.STAY`, is left as built). Enemies don't see through a shut door unless it is glass. In a fight they kick doors in too, and one of a squad fires a short burst through thin wood where he last saw somebody.

Film any of them with `python tools/preview/moves.py <claude-items> <out> water_bottle:use grenade_frag:throw melee_k4:quick,back,heavy key_depot_desk:unlock`.

## Soldier moves

What others see of a player or enemy. The server only poses bodies roughly, so that hits land; nothing about moves is sent. Each screen works them out from what it sees: `View/BodyMotion` keeps the steps, the planted feet and what blends, `View/BodyPose` turns that into the joints of a plain R15 body, with the hands on the gun or item. `client/Acts` puts them on with `Motor6D.Transform` after Roblox's own animations, which are off. A foot on the ground moves back exactly as fast as the body moves on, so it doesn't slide. Reloads are the ones from `View/Reloads`, with the same timing. Items in the hands come from `View/ActPose`. Someone who calls the squad waves or talks into the radio.

`View/Reflex` bends that pose by what a body does without being told to: a jerk where a bullet hit, a duck when one cracks past, a hunch and a hand on the wound when hurt, and small moves while nothing goes on (from one leg to the other, a tug at the strap, a look at the gun). The feet stay where they are and the hands on the gun, and the pose that is shot at knows nothing of it. On a calm walk a free hand and the shoulders go against the legs, by `swing`, `roll` and `give` of the stance; who goes from calm to anything else starts for a moment. Behind a corner enemies step out only as far as they must and lean the rest (`Cover.lean`, the attribute `Lean`); that is part of the pose that is shot at. How a kind stands and carries its gun while all is calm is in `View/Stance`: drifters let it hang from one hand, miners have it over the shoulder, the Cordon holds it upright in front of the chest, the Foreman has it on his hip, the Moles keep it at the side with one hand ahead of them. `Ai/Kinds` says who has which (`stance`), the attribute `Stance` tells the screens. As soon as something is wrong everybody holds it like anyone else. It reads `Hurt`, `Wound` and `Limp` (below 0 the left leg) from `Health/Shown`, and `Startled` from `server/Ai`.

`Health/Collapse` says how somebody goes down, by where the last hit was, which way it went, how hard, and how fast they ran: which joints hold a moment longer and how fast each part sets off. `server/Health/Bodies` hands that to the physics. A body feels only a part of the gravity (`PULL`) until it lies there, or it would be on the floor in under half a second, and its hips and knees open slowly after `OPENS`, so nobody ends as a heap.

Films without Studio: `python tools/preview/soldiers.py <claude-items> <out> <name> ar556_sentry:helmet_pasgt+vest_plate:walk,sprint,aim,fire,empty ...`, one soldier for every line. The acts are listed in `soldiers.luau`. `crowd.py` films several enemies in peace as they think for themselves; `reflex.luau` writes the same frames for hits, limps and calm moves; `falls.luau` and `falls.py` let bodies fall with MuJoCo in place of Roblox's physics.

## Rules

- Put rules and maths in `src/shared` with no Roblox services, and write specs for them. Services stay in thin files.
- Every remote is checked with `Validate` and `RateLimiter` before it does anything.
- No tuning per item. If an item needs a special case, a point on its model is wrong.
- No crosshair, dot or hit marker, in any stance. The gun itself shows where it points.
- No running count of rounds on screen. X takes a look at the magazine and says about how full it is (`Guns/Check`). Held, it draws the bolt back a little and says whether there is a round in the chamber (`chamber` in `View/Reloads`); revolvers and break-open guns show both at once.
- Recordings are dry. Echo comes only from `client/Echo` (indoors) and the far-off takes.
- No stand-in models, and no uploads to Roblox until Eren says so.
- Server files can be tested with fake players: see `tests/server.luau`.
- `tests/buildings.luau` puts the raid server into a real area of the map, with its walls, stairs and doors. `tests/buildings.spec.luau` checks that enemies get into every room and never hang; a doorway they use needs 4.2 studs free of furniture.
- `tests/crowd.luau` plays whole raids at random and counts every item. New remotes go in its `REMOTES` list, new places in its map.
- Run `lune run tests/run`, StyLua, Selene and the type check before every push.

## What players and enemies hear

One table says how far a noise carries: `Senses.LOUDNESS` in `shared/Ai/Senses`. An enemy with usual ears notices it up
to that many studs; a player's sound ends at twice that (`Senses.carries`), and in wind or rain it drowns a good deal
earlier. Something new that makes a noise gets a line there, `Ai.hear` on the server and `Sfx.at` with
`Senses.carries(...)` on the screen, so nobody hears what the others can't.

- **Ground** (`Senses.ground`): glass, iron stairs, metal and gravel carry further, carpet and grass less. Only the
  distance changes, because the recordings are louder there already.
- **Hands**: reloading, treating, searching, drawing a gun, lying down, goggles and a kicked bottle are heard by both.
  All of them are quieter than walking.
- **Walls** (`shared/Muffling`) are counted for both sides. Each takes high tones and three tenths of the distance.
- **Where from** (`client/Walls`): left and right is Roblox's; behind is a little duller; a storey below booms; above
  has its own recordings; in a house, heard from the street, it rings like a room.
- **Shots**: enemies come from as far as the gun is big. Behind a silencer an enemy hears half of what a player does.
- **Measure it**: `lune run tools/hearing` prints the numbers; hearing.py in the project folder (design/feel/hearing)
  measures them against the recordings of wind and rain.

Roblox's own acoustic simulation for `Sound` is a Studio beta (31 Dec 2026). Keep it off, or every wall counts twice.

## Two players on a slow connection

Everybody sees the others late: by the way there and back, and about a tenth of a second that Roblox needs to draw them smoothly. So with every shot and blow the client says who it aimed at and where its screen drew that body (`client/Aimed`). `server/Rewind` keeps half a second of how each body stood and looks that place up in what it saw itself. The bullet then flies against the bodies as they stood in that picture. Rules, all in `shared/Guns/Rewind`:

- Never more than 0.35 s back, whatever the client says, and only to places where the body really was. And no further than the shooter's own connection explains, plus 0.12 s for lost packets (`Rewind.SLACK`), so on a good connection a lie is worth very little.
- Shots that had to wait longer than 0.2 s because they came in a bunch don't fire once the shooter's head is behind something, so nobody can empty a gun out of cover. The dead can still have fired, but not finish a reload.
- Whoever is behind something by now is only hit by a picture at most 0.2 s old.
- New poses (leaning, crouching, lying down) go through the history at the speed the other screens draw them, not at once as in `Carry`.
- The root part stops nothing: it stays upright over somebody who lies down.
- Enemies shoot at what the server has, so for them it is 0 s.

`lune run tools/corners [trials] [part]` plays the fight at a corner: one waits, the other comes, with the times people need to see and to aim. Part 1 is the same kit on both sides, 2 going back into cover, 3 kit against kit, 4 how many hits each round needs for each armor. Hits to death are within one or two of Tarkov's own numbers in the same model; don't change damage because a fight feels short, look at who sees whom first.

Two more rules in `GunServer`: a shot that comes at most 0.15 s after its shooter died still goes if it was on its way (`GunServer.fall`), so the faster connection doesn't win every time. And rounds that arrive in a bunch after a lost packet wait until the gun can fire again, for at most 0.6 s, instead of being thrown away.

`lune run tools/versus [shots] [now|then] [clean|wall|burst|duel]` measures all of this with the real server code; `now` leaves the looking back out.

How late Roblox really draws the others isn't known yet (`Rewind.DRAWN` is a guess, only used when a shot can't say it itself). With the attribute `LogRewind` on Workspace the server prints one `GLFEEL looked back` line for each player and minute, without names.

How far one sees in the town depends on the weather (`far` in `shared/Sky`): 380 studs when it's clear, 280 overcast, 230 usually, 165 in rain, 115 in fog. Enemies see a bit less than half of that. The attribute `SkyFar` on Workspace sets it for a try.
