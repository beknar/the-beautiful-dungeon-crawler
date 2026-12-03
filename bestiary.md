# Bestiary

Monster roster for **The Beautiful Dungeon Crawler**. See [`game-design-doc.md`](game-design-doc.md) §8 for combat rules and [`requirements.md`](requirements.md) MON-xx for requirements.

| | |
|---|---|
| Status | Draft 1: the roster. Base stats per tier are in `balance.md` §3. **Act I abilities, AI and loot are approved** ([below](#act-i-abilities-ai-and-loot-q-45), 2026-11-30). **Acts II–VI abilities, AI and loot are approved** (2026-12-01, [below](#acts-iivi-abilities-ai-and-loot-q-45)) and in the balance simulation (Q-45) |
| Source | [beknar/claude-ue5](https://github.com/beknar/claude-ue5): `docs/monsters.md` (107 creatures ranked by looks) and `docs/humanoid_enemies.md` (140 humanoid enemies). Those pages have a picture of every model |
| Asset location | `I:\game assets\3d epicgames media packs\VaultCache\FabLibrary` (Fab library cache, in Unreal format). The *Creatures Insects Pack* and *Humanoids Monsters Pack* exist only in Unity format |

> **Licensing gate (Q-33).** These are Fab packs, mostly stored as Unreal assets. **Cleared 2026-12-01 (Q-33):** claude-ue5's licence survey (`asset_survey/ue_only.json`) marks every pack used here as not UE-only, and the game ships them only compiled into its export, never as raw files. Before a model is brought into Godot, plan how to convert it (Q-56) (Unreal or Unity → FBX/glTF → Godot). claude-ue5 already has extraction scripts (`pipeline/blender_numpy/unity_extract.py`). Record every converted model in the asset manifest.

## How tiers are used

The source ranks each model by **how tough it looks** (1 = pushover, 5 = boss). This game keeps the tier as the monster's **role**. Its level and stats come from the floor (enemies are at most party level + 1, CMB-10).

| Tier | Source label | Role in this game *(proposed)* |
|---|---|---|
| 1 | Pushovers | Swarm and fodder. Low HP, comes in groups |
| 2 | Weak but unpleasant | Weak, but with a status effect (poison, slow) |
| 3 | An even fight | Standard enemy |
| 4 | Dangerous | Elite enemy or room guard |
| 5 | Bosses | Boss or miniboss |

**Size vs. the grid.** A tile is 5 ft (152 cm). Humanoids of 180–210 cm fit a corridor tile. Models taller than about 250 cm need tall rooms. Models over 300 cm, or several tiles long (Nasty, the elephants, the dragon), are **boss-arena only** (100 × 100 boss floors). Heights are in cm, measured in each model's reference pose.

**Variants.** The source renders each creature in four looks: original, *infernal*, *venom* and *frost*, all from one recolour material. These give cheap themed variants, for example frost in a cold-storage server room and venom in the lab. A **digital/glitch** variant for cyberspace would be new work (Q-51).

## Act key

**I** Sewers (floors 1–5) · **II** Lab (6–10) · **III** Datacenter (11–15) · **IV** Office (16–20) · **V** Prison (21–25) · **VI** Cyberspace (26–30). All act assignments are *(proposed)*.

## Bosses *(proposed)*

| Floor | Boss | Source # | Pack | Height | Why it fits |
|---|---|---|---|---|---|
| 5 | **Rock** | 101 | Creatures Mega Pack | 330 | A spined, long-clawed thing that grew too big for the sewer pipes |
| 10 | **Titan** | 102 | Creatures Mega Pack | 250 | The lab's experiment that got away, with massive clawed arms |
| 15 | **Nasty** | 104 | Creatures Mega Pack | 270 (6.7 m long) | A giant spider nesting in the cabling |
| 20 | **Devil** | 98 | Fantasy Enemies | 197 | The boss from hell, with spikes all over |
| 25 | **Troll** (the Warden) | 99 | Fantasy Enemies | 198 | Bristling with spikes and armour plates |
| 30 | **Fantasy Dragon** | 107 | Fantasy Animal | 308 (12 m wingspan) | The final guardian in cyberspace, where scale doesn't have to make sense |

**Quest minibosses** *(proposed)*:

| Quest | Miniboss |
|---|---|
| Rats Below the Granary | Rat King: the Rat (#1) at about 2.5× scale |
| The Commander's Sword (floor 1) | **The Commander**: Half Creature 02 (#13, the legless torso in a tactical vest) at about 1.4× scale. Was the Dark Knight before the quest moved to floor 1 (Q-18) |
| The Rival Thief | Ninja or Shadow Operative (humanoid) |
| The Manual of Techniques (tournaments) | Demon Brawler, Mutant Brawler, Ninja |
| Consecrate the Shrines (undead guards) | Wraith, Walker |
| Other tier-5 minibosses | Alfa (#95), Demon (#96), Befouler (#97), Spider (#100), Hunter (#103) |

## Creatures (from `monsters.md`)

Names are the source's. Where the same name appears in two packs (for example "Creature 02"), the pack tells them apart. Cartoon-zombie models use their names from `humanoid_enemies.md`. *Soldier Zombie* is never shortened to "Soldier", because that is a class name.

### Tier 1: pushovers

| # | Monster | Pack | Ht | Looks | Act |
|---|---|---|---|---|---|
| 1 | Rat | Cartoon Zombies | 50 | Knee-high cartoon rat | I |
| 2 | Half Creature 04 | Creeping Creatures | 94 | Legless torso dragging itself on its arms | I |
| 3 | Parasite Slider | Parasites | 88 | A man's upper body on a slug's tail | I |
| 4 | Man In Gut | Creeping Creatures | 251 | Hangs head down in a sack of gut. Trapped, doesn't fight | I (set dressing) |
| 5 | Half Creature 05 | Creeping Creatures | 96 | Legless, trailing innards, long clawed arms | I |
| 6 | Drinker Zombie | Cartoon Zombies | 188 | Skinny cartoon zombie in shorts | IV |
| 7 | Medic Zombie | Cartoon Zombies | 181 | Skinny, skull-faced, in a gown | II |
| 8 | Zombie Kid | Cartoon Zombies | 212 | A cartoon kid | Not used (child enemy, rating) |
| 9 | Chicken-Suit Zombie | Cartoon Zombies | 199 | Zombie in a chicken costume | IV |
| 10 | Soldier Zombie | Cartoon Zombies | 180 | Scrawny zombie in a helmet, unarmed | IV |
| 11 | Half Creature 01 | Creeping Creatures | 188 | Upper body over a trail of guts | I |
| 12 | Half Creature 03 | Creeping Creatures | 184 | Emaciated torso on a chain | V |
| 13 | Half Creature 02 | Creeping Creatures | 189 | Legless torso in a tactical vest | I |

### Tier 2: weak but unpleasant

| # | Monster | Pack | Ht | Looks | Act |
|---|---|---|---|---|---|
| 14 | Sufferer | 14 Orcs | 188 | Robed, barefoot, unarmed | V |
| 15 | Fat Zombie | Cartoon Zombies | 201 | Huge belly, cap, slow | IV |
| 16 | Hazmat Zombie (Mask) | Cartoon Zombies | 182 | Chubby, in a gas mask | II |
| 17 | Monster | Cartoon Zombies | 179 | Hunched ape-like cartoon brute | IV |
| 18 | Gunner Zombie | Cartoon Zombies | 178 | Stocky, big launcher | IV |
| 19 | Fat | Parasites | 185 | Tentacles bursting from the shoulder | II |
| 20 | Parasit | Parasites | 180 | A creature erupting from chest and head | II |
| 21 | Creature 01 | Sci-Fi Line | 188 | Skinned, swollen belly | II |
| 22 | Creature 03 | Sci-Fi Line | 185 | Skinned, split crested head | II |
| 23 | Creature 05 | Humanoids Creatures | 186 | Lean, long ridged skull | II |
| 24 | Monster Underwater 04 | Monsters Underwater | 200 | Lean fish-man with a fin crest | I |
| 25 | Orc 03 | 14 Orcs | 186 | Skinny orc in a spiked cage helmet | V |

### Tier 3: an even fight

| # | Monster | Pack | Ht | Looks | Act |
|---|---|---|---|---|---|
| 26 | Magur | 14 Orcs | 181 | Very fat, a little creature on his head | V |
| 27 | Azrak | 14 Orcs | 184 | Big-bellied, spiked mask | V |
| 28 | Alien Warrior 03 | Aliens Warrior | 183 | Human-looking alien in a long coat | III |
| 29 | Warrior 02 (leopard) | Animals Warrior | 185 | Hooded leopard-man | V |
| 30 | Kanit | 14 Orcs | 186 | Hooded orc, spiked bracers | V |
| 31 | Gnur | 14 Orcs | 184 | Robed orc, shoulder spikes | V |
| 32 | Dardan | 14 Orcs | 182 | Tusked, bone necklace | V |
| 33 | Costalmed | 14 Orcs | 189 | Heavy leg plates, shoulder guard | V |
| 34 | Orc 05 | 14 Orcs | 190 | Fat but armoured, masked | V |
| 35 | Orc 06 | 14 Orcs | 188 | Lean, spiked arm armour | V |
| 36 | Creature 02 | Sci-Fi Line | 188 | Muscular, one arm a long blade | II |
| 37 | Alien | Creatures Mega | 200 | Tall, gangly, small head | III |
| 38 | Devourer | Creatures Mega | 202 | Lanky, wide mouth, clawed | II |
| 39 | Insect | Creatures Mega | 182 | Man-sized winged insect | III |
| 40 | Creepy | Creatures Mega | 168 | Low flat crawler, toothy maw | I |
| 41 | Pangolin | Creatures Mega | 171 | Four-legged, spiked tail | I |
| 42 | Monster Underwater 02 | Monsters Underwater | 185 | Fish-man with a gaping toothy head | I |
| 43 | Monster Underwater 03 | Monsters Underwater | 179 | Hammerhead fish-man | I |
| 44 | Creature 03 | Humanoids Creatures | 189 | Spiny skin, crown of horns | II |
| 45 | Creature 02 | Humanoids Creatures | 208 | Tentacled head, vest and trousers | IV |
| 46 | Creature 07 | 10 Creatures | 188 | Lean demon, crested head | VI |
| 47 | Creature 02 | 10 Creatures | 186 | Lean demon, ram horns | VI |
| 48 | Creature 03 | 10 Creatures | 186 | Lean demon, crown of tendrils | VI |
| 49 | Tank | Cartoon Zombies | 180 | Zombie in a toy-like tank | IV |
| 50 | Monster 04 | Humanoids Monsters | 182 | Lean, ribbed belly, skull face | IV |
| 51 | Monster 05 | Humanoids Monsters | 181 | Grey, long flat skull | IV |
| 52 | Creature Insect 02 | Creatures Insects | 223 | Golden grasshopper-man | III |
| 53 | Creature Insect 05 | Creatures Insects | 218 | Pale-green mantis-man | III |
| 54 | Monster 03 | Humanoids Monsters | 193 | Toothy crested head, forearm spines | IV |
| 55 | Creature Insect 04 | Creatures Insects | 206 | Copper carapace, antlers | III |
| 56 | Monster 01 | Humanoids Monsters | 195 | Bulky, lumpy, curled horns | IV |
| 57 | Monster 02 | Humanoids Monsters | 192 | Crown of horns, spiked shoulders | IV |
| 58 | Creature Insect 01 | Creatures Insects | 213 | Blue armoured beetle-man | III |
| 59 | Creature Insect 03 | Creatures Insects | 186 | Dark carapace, blade arms | III |

### Tier 4: dangerous

| # | Monster | Pack | Ht | Looks | Act |
|---|---|---|---|---|---|
| 60 | Orc 01 | 14 Orcs | 186 | Armoured, tusks, skull on the belt | V |
| 61 | Orc 02 | 14 Orcs | 184 | Full spiked armour | V |
| 62 | Ursag | 14 Orcs | 197 | Antlered helm, fur and bone | V |
| 63 | Orc 04 | 14 Orcs | 239 | Shaman under a totem of skulls | V |
| 64 | Bear Warrior | Animals Warrior | 182 | Bear-man in a pelt | V |
| 65 | Bull Warrior | Animals Warrior | 196 | Bull-man in plate | V |
| 66 | Crocodile Warrior | Animals Warrior | 185 | Crocodile head, armour | V |
| 67 | Elephant Warrior | Animals Warrior | 187 | Elephant-man in full plate | V |
| 68 | Alien Warrior 05 | Aliens Warrior | 183 | Lean, crested head | III |
| 69 | Alien Warrior 01 | Aliens Warrior | 188 | Hunched, armour plates | III |
| 70 | Alien Warrior 02 | Aliens Warrior | 185 | Bulky, heavy armour | III |
| 71 | Alien Warrior 04 | Aliens Warrior | 185 | Long claw blades | III |
| 72 | Creature 01 | Humanoids Creatures | 228 | Huge horn-like shoulder growth | II |
| 73 | Creature 04 | Humanoids Creatures | 203 | Head swollen with tumours | II |
| 74 | Monster Underwater 01 | Monsters Underwater | 187 | Spear snout, spiny legs | I |
| 75 | Creature 08 | 10 Creatures | 191 | Broad, wide horned head | VI |
| 76 | Creature 10 | 10 Creatures | 190 | Skull face, ram horns | VI |
| 77 | Creature 01 | 10 Creatures | 192 | Horned, spiked shoulders | VI |
| 78 | Creature 09 | 10 Creatures | 186 | Tendrils and tusks | VI |
| 79 | Creature 06 | 10 Creatures | 206 | Huge fat horned bulk | VI |
| 80 | Creature 04 | 10 Creatures | 199 | Blade arm and hooked scythe | VI |
| 81 | Creature 05 | 10 Creatures | 184 | Two blade arms | VI |
| 82 | Exterminator | Creatures Mega | 202 | Hulking brute | V |
| 83 | Shell | Creatures Mega | 200 | Pale armoured brute, big claws | II |
| 84 | Bug | Creatures Mega | 200 | Blue armoured insect-man | III |
| 85 | Horned | Creatures Mega | 207 | Horned devil, long claws | VI |
| 86 | Mutant | Creatures Mega | 201 | One arm a long tentacle | II |
| 87 | Ripper Dog | Creatures Mega | 194 | Big snarling quilled hound | I |
| 88 | Daemon | Creatures Mega | 219 | Tall, bat-eared, clawed | III (a daemon process) |
| 89 | Troll | Creatures Mega | 201 | Heavily muscled, tusked | V |
| 90 | Executioner | Fantasy Enemies | 185 | Big armoured man | V |
| 91 | Monster Underwater 05 | Monsters Underwater | 184 | Crab claws, spiked shell | I |
| 92 | Monster For Capsule | Monster In Capsule | 201 | Horned, blade claws | II |
| 93 | Parasite Spider | Parasites | 199 | Human body on spider legs | II |
| 94 | Fantasy Animal (raptor) | Fantasy Animal | 205 | Saddled raptor | VI |

### Tier 5: bosses

| # | Monster | Pack | Ht | Looks | Use |
|---|---|---|---|---|---|
| 95 | Alfa | Parasites | 217 | Fanged hulk, scythe arm | Miniboss II |
| 96 | Demon | Fantasy Enemies | 202 | Horned, layered armour | Miniboss IV |
| 97 | Befouler | Fantasy Enemies | 200 | Giant horns, skulls on its back | Miniboss VI |
| 98 | Devil | Fantasy Enemies | 197 | Horned, spikes all over | **Boss F20** |
| 99 | Troll | Fantasy Enemies | 198 | Spikes and armour plates | **Boss F25** |
| 100 | Spider | Creatures Mega | 250 | Scythe legs, open ribcage | Miniboss III |
| 101 | Rock | Creatures Mega | 330 | Back spines, long claws | **Boss F5** |
| 102 | Titan | Creatures Mega | 250 | Massive clawed arms | **Boss F10** |
| 103 | Hunter | Creatures Mega | 253 | Giant hulk on its knuckles | Miniboss VI |
| 104 | Nasty | Creatures Mega | 270 | Giant spider, 6.7 m long | **Boss F15** |
| 105 | Fantasy Elephant | Fantasy Animal | 705 | 7 m armoured war elephant | VI arena only, optional |
| 106 | Fantasy Elephant with a tower | Fantasy Animal | 1070 | War elephant with a fortified tower | Not used (too large) |
| 107 | Fantasy Dragon | Fantasy Animal | 308 | 12 m wingspan | **Boss F30** |

## Humanoid enemies (from `humanoid_enemies.md`)

These are the 140 humanoids, grouped by proposed act. Some overlap with the creature list above, under different names. 38 of them are also on claude-ue5's `heroes.md`, so they could serve as NPCs instead (for example the Old Man, the Fixer or the factions).

| Act | Humanoid enemies *(proposed)* |
|---|---|
| I Sewers | Sea Captain, Deep-Sea Diver, Walker, Bloated Horror, Gut Crawler, Soldier Crawler, Tumour Crawler, Hooked Crawler, Squid-Face, Shell-Back, Hammerhead, Crested Fish-man, Crab Knight |
| II Lab | Medic Zombie, Hazmat Zombie, Stitched Brute, Lab Horror, Flayed Mechanic, Tentacle Mutant, Devourer, Gaunt, Shell, Host, Fat Host, Alfa, Slider, Horn-Growth Mutant, Pustule Mutant, Tumour Mutant, Lurker, Husk, Pale Stalker, Blister Mutant, Blade-Arm Mutant, Split-Head Mutant, Horned / Crowned / Fanged Abomination |
| III Datacenter | Cyber Hacker, Shadow Operative, Defender, Scrap Robot, Scrap Mutant, Cockroach Mutant, Beetle Warrior, Locust, Carapace Reaper, Antlered Insect, Mantis, Blue Bug, Daemon, Alien Agent, Alien Hunter, Alien Brute, Alien Warlord, Magma Alien |
| IV Office | Drinker Zombie, Fat Zombie, Chicken-Suit Zombie, Gunner Zombie, Soldier Zombie, Old Gangster, Masked Mercenary, Elite Soldier, Mutant Thug, Mutant Soldier, Tentacle-Head Soldier, Imp, Demon Lord |
| V Prison | Inmate, Escaped Convict, Death-Row Freak, Gas-Mask Lunatic, Riot Officer, Inquisitor, Marauder, Head Hunter, Wastelander, Masked Bandit, Savage Barbarian, Chained Crawler, Mutant Brawler, Orc Warrior, Orc Veteran, Orc Skirmisher, Orc Bruiser, Orc Raider, Orc Shaman, Pale Orc, Azrak, Costalmed, Dardan, Gnur, Kanit, Magur, Ursag, Sufferer, Armoured Troll, Spiked Troll, Flesh Troll, Stone Golem, Exterminator, Titan, Executioner, Bear Warrior, Minotaur, Crocodile Warrior, Elephant Warrior, Werewolf |
| VI Cyberspace | Cyber Hunter, Cyber Convict, Spire Guard, Dystopian Trooper, Dystopian General, Future Soldier, Future Heavy, Power Armour, Skull Valkyrie, Wraith, Ninja, Dark Knight, Demonic Warrior, Demon Brawler, Lava Devil, Befouler, Horned Fiend, Ram Fiend, Tendril Fiend, Scythe Fiend, Blade Fiend, Bloated Fiend, Crowned Fiend, Medusa Fiend, Skull Fiend, Horned Devil |
| Unassigned | Viking, Ulf, Skull Tribesman, Shaman (fantasy-tribal, a poor fit for a modern act). Zombie Kid (child enemy, excluded for rating) |

## Act I: abilities, AI and loot (Q-45)

Drafted and **approved 2026-11-30** for the floor-1 vertical slice and the rest of the sewers (floors 1–5). Stats come from the tier (`balance.md` §3); ability numbers are relative to the monster's own basic hit. Statuses are the ones in GDD §8.4.

**AI profiles** (one per monster, a data field):

| Profile | Behaviour |
|---|---|
| **swarm** | Spreads out to fill the open sides around the party. Attacks a random member it can reach |
| **brute** | Comes straight at the party. Attacks a random member it can reach |
| **ambusher** | Waits, unmoving, outside the light until the party passes, then makes its first attack from a side or the rear. After that it comes round to the party's front (Q-92) |
| **hunter** | Usually comes at the front, sometimes circles to a side or the rear (60/30/10 in the simulation). A quarter of the time it attacks the member with the lowest HP that it can reach, otherwise anyone (Q-92) |
| **guard** | Never leaves its room and holds the doorway. Doesn't give up the chase while the party is in its room |

**Loot.** The tables below are in `data/monsters.json` as each monster's `loot` (MON-02, built 2026-12-02; Q-104 lists how they're read). Every monster carries its share of the floor's food budget (40% of a floor's food comes from monsters, in proportion to tier, `balance.md` §5). The table lists only what comes on top of that. Gold purses (small, medium, large) get amounts when floors have a gold budget (Q-19). Crafting materials are the monster family parts of the crafting design (Q-44, GDD §11.9; named in the table since 2026-12-01). Equipment comes only from tier-4 monsters, minibosses, bosses and chests, all out of the floor's 6 pieces.

| # | Monster | Tier | Abilities | AI | Extra loot |
|---|---|---|---|---|---|
| 1 | Rat | 1 | **Gnaw:** 10% chance on hit of Bleeding (1 stack, 4 s). Comes in packs of 3–5 and runs away below 25% HP | swarm | — |
| 2 | Half Creature 04 | 1 | **Grab:** 15% chance on hit to Grapple the party for 2 s (it can't step). Moves at half speed | ambusher | — |
| 3 | Parasite Slider | 1 | Moves twice as fast. **Slime:** 20% chance on hit of Slowed for 2 s | hunter | — |
| 5 | Half Creature 05 | 1 | **Rake:** 20% chance on hit of Bleeding (1 stack, 4 s) | swarm | — |
| 11 | Half Creature 01 (the Gut Crawler) | 1 | **Burst:** when it dies, the row facing it is Poisoned (1% of max HP per turn, 2 turns) | brute | — |
| 13 | Half Creature 02 (the Soldier Crawler) | 1 | **Vest:** takes 10% less damage | brute | 25%: 5–10 Nails or Arrows. 10%: small gold |
| 24 | Monster Underwater 04 (the Crested Fish-man) | 2 | **Slime Slap:** 30% chance on hit of Slowed for 4 s. Lies in wait in water tiles | hunter | 10%: small gold. 10%: Ichor |
| 40 | Creepy | 3 | **Ambush Bite:** its first attack from hiding is a critical hit | ambusher | — |
| 41 | Pangolin | 3 | **Curl Up:** once per fight, below 50% HP, it curls up for 4 s: Shielded (−50% damage), no attacks. **Tail Spike:** 20% chance on hit of Bleeding (1 stack, 4 s) | brute | 10%: Chitin |
| 42 | Monster Underwater 02 | 3 | **Lamprey Bite:** 30% chance on hit of Bleeding (1 stack, 6 s) | hunter | 15%: small gold |
| 43 | Monster Underwater 03 (the Hammerhead) | 3 | **Headbutt:** every 12 s, a hit that Knocks the party Back 1 tile (a wall behind it means collision damage, GDD §8.4) | brute | 15%: small gold |
| 74 | Monster Underwater 01 | 4 | **Impale:** every 10 s it winds up for 1.5 s, then hits one front-row member for 2× damage plus 2 Bleeding stacks. **Spines:** Reflecting (melee) 15% | guard | 50%: equipment. 10%: Ki Seal (tier 1). Small gold |
| 87 | Ripper Dog | 4 | **Pounce:** starts a fight by leaping from up to 3 tiles away onto a side tile. **Quill Shake:** every 15 s, hits the whole party for half a basic hit, with a 20% chance each of Bleeding. Fast. Often hunts with 2–3 Rats | hunter | 10%: Fang |
| 91 | Monster Underwater 05 (the Crab Knight) | 4 | **Hard Shell:** takes 25% less melee damage (ranged and spells hit normally). **Pinch:** 25% chance on hit to Grapple the party for 3 s. Can't be Knocked Back or Pulled | guard | 50%: equipment. 10%: Ki Seal (tier 1). Medium gold |
| — | **The Commander** (miniboss, *The Commander's Sword*, floor 1) | 5 | **Sabre Lunge:** every 12 s it winds up for 1.5 s, then hits one front-row member for 2× damage plus 2 Bleeding stacks. **Call the Squad:** once, at 50% HP, 2 Half Creature 02 crawl in from the rear | brute | The Commander's Sword (GDD §12), a Ki Seal (tier 1), medium gold |
| 101 | Rock (floor-5 boss) | boss | Unchanged: the floor-boss kit (GDD §8.2a, Q-88) | — | 2 equipment pieces (at least one Uncommon), a Ki Seal (tier 1), large gold |

**Not drafted yet:** Man In Gut (#4) is set dressing and doesn't fight. The humanoid list's Act I names are mostly these models under other names. Sea Captain, Deep-Sea Diver, Walker and Bloated Horror may be separate models; they get entries once that's checked.

**In the balance simulation** since 2026-11-30 (`data/monsters.json`): floors 3–5 came out far harder than the targets in `balance.md` §4, mostly because hunters and ambushers attack the back row from the sides and rear and hunters go for the weakest member. Since then:
- hunters focus the weakest member only a quarter of the time and mostly come from the front;
- ambushers flank only for their first attack;
- on floors 3–5 the simulation draws hunter and ambusher types half as often (it has no encounter tables yet);
- the back row takes 75% of the damage from side and rear hits (CMB-15);
- floor 1–5 HP was recalibrated, and the bosses were retuned.

The careful party's Doctor also heals between fights, and floor 4–5 monster damage is ×0.9. Floors 3–5 now meet the falls target (Q-92, resolved 2026-12-01). Not simulated: Grappled (the simulated party never steps), walking speed, Rat packs, and The Commander. The prototype's `gut_crawler` record in `data/monsters.json` is a tier-3 placeholder; this draft makes the Gut Crawler tier 1.

## Acts II–VI: abilities, AI and loot (Q-45)

Drafted 2026-12-01 from the ideas in [beknar/claude-ue5](https://github.com/beknar/claude-ue5) (`docs/game-guide.md`, `monster_tiers.json`, the regional rosters). **Approved by the project lead 2026-12-01.** The types and abilities are in `data/monsters.json` and in the balance simulation, which was retuned for them (`balance.md`, finding 10).

**Where the ideas come from.**
- **Afflictions by family** (claude-ue5's Poison, Weaken and Slow):
  - spiders, insects, parasites and aliens **poison**;
  - big and heavy monsters **slow**;
  - most others **weaken**.
- **Monster roles** follow claude-ue5's:
  - **shooters**: half of its monster kinds have a ranged attack;
  - **medics** heal the most-hurt ally (30%, every 6 s);
  - armoured types cut melee damage;
  - pouncers and ambushers.
- **Loot** uses its **monster parts by family plus tier essences**, which feed crafting (Q-44, GDD §11.9).

**New abilities** (on top of Act I's):

| Ability | Effect | In the simulation |
|---|---|---|
| **Poisoned** (on hit) | Damage over time: a share of the monster's basic hit per second, for a few seconds. Skips armour, like every damage over time (GDD §8.4) | Yes (`poisoned`) |
| **Weakened** (on hit) | The member deals a share less damage while it lasts | Yes (`weakened`) |
| **Shoots** | Its basic attack reaches either row from any side, at a share of a basic hit. A party that keeps it ahead still can't hide the back row from it | Yes (`ranged`) |
| **Medic** | Every few seconds it heals the most-hurt ally below 70% HP instead of attacking. Kill it first | Yes (`medic`) |
| **Immune** | Can't be Stunned, Knocked Back, Pulled or Poisoned, as listed | Stunned only (`immune`); the rest wait for those effects in the game |

**AI profiles** are Act I's five (swarm, brute, ambusher, hunter, guard). Shooters and medics are guards: they hold back and let others close in.

**Filling the tier gaps.** Act III and Act VI have no tier-1 or tier-2 creatures, and Act IV has no tier-4. Those slots take the act's humanoids from the list above, marked *(humanoid)*:
- Act III: Locust, Scrap Robot, Cockroach Mutant, Cyber Hacker and Shadow Operative;
- Act IV: Elite Soldier and Mutant Soldier;
- Act VI: Cyber Convict, Dystopian Trooper and Wraith.

**Loot.** Act I's rules still hold. Food comes from the floor budget, and equipment only from tier-4 monsters, minibosses, bosses and chests. On top of that:
- **a family part:** 10% at tier 1, 25% at tier 2, 35% at tier 3 and 50% at tier 4;
- **a tier essence** from tier-4 monsters, 15%;
- **gold** by tier.

The family parts are **Ichor** (zombies and mutants), **Venom Sac** (parasites and spiders), **Chitin** (insects and shells), **Circuit Shard** (machines and cyberspace), **Fang** (orcs and beasts) and **Horn** (demons and horned brutes).
### Act II: Lab (floors 6–10)

| # | Monster | Tier | Abilities | AI | Extra loot |
|---|---|---|---|---|---|
| 7 | Medic Zombie | 1 | **Field Dressing:** every 6 s, heals the most-hurt ally below 70% HP for 30% of its max HP, instead of attacking | guard | 10%: Ichor |
| 16 | Hazmat Zombie | 2 | **Leaking Tank:** when it dies, the row facing it is Poisoned (1.5% of max HP per turn, 2 turns). Can't be Poisoned | brute | 25%: Ichor. 10%: small gold |
| 19 | Fat | 2 | **Tentacle Grip:** 25% chance on hit of Slowed for 3 s. Slow | brute | 25%: Venom Sac. 10%: small gold |
| 20 | Parasit | 2 | **Parasite Bite:** 25% chance on hit of Poisoned (10% of its hit per second, 4 s) | hunter | 25%: Venom Sac. 10%: small gold |
| 21 | Creature 01 (Sci-Fi Line) | 2 | **Burst:** when it dies, the row facing it is Poisoned (1% of max HP per turn, 2 turns) | brute | 25%: Ichor. 10%: small gold |
| 22 | Creature 03 (Sci-Fi Line) | 2 | **Psychic Shriek:** 20% chance on hit of Weakened (deals 20% less, 4 s) | hunter | 25%: Ichor. 10%: small gold |
| 23 | Creature 05 (Humanoids Creatures) | 2 | **Ambush:** its first attack from hiding is a critical hit | ambusher | 25%: Ichor. 10%: small gold |
| 36 | Creature 02 (Sci-Fi Line) | 3 | **Blade Arm:** 25% chance on hit of Bleeding (1 stack, 4 s) | hunter | 35%: Ichor. 15%: small gold |
| 38 | Devourer | 3 | **Devour:** every 12 s it winds up for 1 s, then hits one front-row member for 1.75× a basic hit, with Bleeding (1 stack, 4 s) | brute | 35%: Ichor. 15%: small gold |
| 44 | Creature 03 (Humanoids Creatures) | 3 | **Spines:** Reflecting (melee) 10% | guard | 35%: Ichor. 15%: small gold |
| 72 | Creature 01 (Humanoids Creatures) | 4 | **Gore:** every 12 s it winds up for 1.5 s, then hits one front-row member for 2× a basic hit, Knocking the party Back 1 tile | brute | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |
| 73 | Creature 04 (Humanoids Creatures) | 4 | **Tumour Spores:** 30% chance on hit of Poisoned (10% of its hit per second, 5 s). When it dies, the row facing it is Poisoned (2% of max HP per turn, 2 turns) | brute | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |
| 83 | Shell | 4 | **Hard Shell:** takes 25% less melee damage (ranged and spells hit normally). Can't be Knocked Back or Pulled | guard | 50%: equipment. 50%: Chitin. 15%: tier essence. Medium gold |
| 86 | Mutant | 4 | **Tentacle Lash:** every 10 s hits a member it can reach for 1.5× a basic hit, with Slowed for 3 s | hunter | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |
| 92 | Monster For Capsule | 4 | **Ambush:** 25% chance on hit of Bleeding (1 stack, 4 s). Its first attack from hiding is a critical hit | ambusher | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |
| 93 | Parasite Spider | 4 | **Venom Bite:** 40% chance on hit of Poisoned (10% of its hit per second, 5 s). Starts a fight by leaping onto a side tile. Fast | hunter | 50%: equipment. 50%: Venom Sac. 15%: tier essence. Medium gold |

### Act III: Datacenter (floors 11–15)

| # | Monster | Tier | Abilities | AI | Extra loot |
|---|---|---|---|---|---|
| — | Locust (humanoid) | 1 | **Sting:** 10% chance on hit of Poisoned (10% of its hit per second, 3 s). Runs away below 25% HP. Fast | swarm | 10%: Chitin |
| — | Scrap Robot (humanoid) | 1 | **Scrap Plating:** takes 15% less damage. Can't be Poisoned. Slow | brute | 10%: Circuit Shard |
| — | Cockroach Mutant (humanoid) | 2 | **Filth Bite:** 25% chance on hit of Poisoned (10% of its hit per second, 4 s) | swarm | 25%: Chitin. 10%: small gold |
| — | Cyber Hacker (humanoid) | 2 | **Malware:** shoots: its basic attack reaches either row, for 70% of a basic hit. 30% chance on hit of Weakened (deals 20% less, 5 s) | guard | 25%: Circuit Shard. 10%: small gold |
| — | Shadow Operative (humanoid) | 2 | **Ambush:** its first attack from hiding is a critical hit | ambusher | 10%: small gold. small gold |
| 28 | Alien Warrior 03 | 3 | **Plasma Pistol:** shoots: its basic attack reaches either row, for 80% of a basic hit | guard | 35%: Ichor. 15%: small gold |
| 37 | Alien | 3 | **Mind Spike:** 20% chance on hit of Weakened (deals 20% less, 4 s) | hunter | 35%: Ichor. 15%: small gold |
| 39 | Insect | 3 | **Stinger:** 20% chance on hit of Poisoned (10% of its hit per second, 4 s). Starts a fight by leaping onto a side tile. Fast | hunter | 35%: Venom Sac. 15%: small gold |
| 52 | Creature Insect 02 | 3 | **Leap:** starts a fight by leaping onto a side tile. Fast | hunter | 35%: Chitin. 15%: small gold |
| 53 | Creature Insect 05 | 3 | **Mantis Strike:** its first attack from hiding is a critical hit | ambusher | 35%: Chitin. 15%: small gold |
| 55 | Creature Insect 04 | 3 | **Antler Charge:** every 12 s hits a member it can reach for 1× a basic hit, Knocking the party Back 1 tile | brute | 35%: Chitin. 15%: small gold |
| 58 | Creature Insect 01 | 3 | **Carapace:** takes 20% less melee damage (ranged and spells hit normally) | brute | 35%: Chitin. 15%: small gold |
| 59 | Creature Insect 03 | 3 | **Blade Arms:** 30% chance on hit of Bleeding (1 stack, 4 s) | brute | 35%: Chitin. 15%: small gold |
| 68 | Alien Warrior 05 | 4 | **Disruptor:** shoots: its basic attack reaches either row, for 80% of a basic hit. 25% chance on hit of Weakened (deals 20% less, 5 s) | hunter | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |
| 69 | Alien Warrior 01 | 4 | **Armour Plates:** takes 25% less melee damage (ranged and spells hit normally) | guard | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |
| 70 | Alien Warrior 02 | 4 | **Plasma Rifle:** shoots: its basic attack reaches either row, for 80% of a basic hit. **Plasma Cannon:** every 12 s it winds up for 1.5 s, then hits the whole party for 0.75× a basic hit | guard | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |
| 71 | Alien Warrior 04 | 4 | **Claw Blades:** 40% chance on hit of Bleeding (2 stacks, 4 s) | hunter | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |
| 84 | Bug | 4 | **Acid Bite:** 30% chance on hit of Poisoned (10% of its hit per second, 5 s). Can't be Stunned | brute | 50%: equipment. 50%: Venom Sac. 15%: tier essence. Medium gold |
| 88 | Daemon | 4 | **Corrupt:** 40% chance on hit of Weakened (deals 25% less, 6 s). Its first attack from hiding is a critical hit | ambusher | 50%: equipment. 50%: Circuit Shard. 15%: tier essence. Medium gold |

### Act IV: Office (floors 16–20)

| # | Monster | Tier | Abilities | AI | Extra loot |
|---|---|---|---|---|---|
| 6 | Drinker Zombie | 1 | **Stale Breath:** 15% chance on hit of Weakened (deals 15% less, 4 s) | swarm | 10%: Ichor |
| 9 | Chicken-Suit Zombie | 1 | **Cowardly:** runs away below 25% HP | swarm | 10%: Ichor |
| 10 | Soldier Zombie | 1 | **Helmet:** takes 10% less damage | brute | 10%: Ichor |
| 15 | Fat Zombie | 2 | **Belly Bump:** 30% chance on hit of Slowed for 3 s. Slow | brute | 25%: Ichor. 10%: small gold |
| 17 | Monster | 2 | **Pummel:** every 15 s hits a member it can reach for 1× a basic hit, Knocking the party Back 1 tile | brute | 25%: Fang. 10%: small gold |
| 18 | Gunner Zombie | 2 | **Launcher:** shoots: its basic attack reaches either row, for 80% of a basic hit. **Rocket:** every 12 s it winds up for 1 s, then hits the whole party for 0.5× a basic hit | guard | 10%: small gold. small gold |
| 45 | Creature 02 (Humanoids Creatures) | 3 | **Mind Lash:** 25% chance on hit of Weakened (deals 25% less, 5 s) | hunter | 35%: Ichor. 15%: small gold |
| 49 | Tank | 3 | **Armour:** 30% chance on hit of Slowed for 3 s. Takes 40% less melee damage (ranged and spells hit normally). Can't be Knocked Back, Pulled or Stunned. Slow | brute | 35%: Circuit Shard. 15%: small gold |
| 50 | Monster 04 | 3 | **Ambush:** its first attack from hiding is a critical hit | ambusher | 35%: Fang. 15%: small gold |
| 51 | Monster 05 | 3 | **Drain:** 25% chance on hit of Weakened (deals 20% less, 4 s) | swarm | 35%: Horn. 15%: small gold |
| 54 | Monster 03 | 3 | **Forearm Spines:** 25% chance on hit of Bleeding (1 stack, 4 s) | hunter | 35%: Fang. 15%: small gold |
| 56 | Monster 01 | 3 | **Charge:** every 12 s hits a member it can reach for 1× a basic hit, Knocking the party Back 1 tile | brute | 35%: Horn. 15%: small gold |
| 57 | Monster 02 | 3 | **Spiked Shoulders:** Reflecting (melee) 10% | guard | 35%: Horn. 15%: small gold |
| — | Elite Soldier (humanoid) | 4 | **Rifle:** shoots: its basic attack reaches either row, for 90% of a basic hit. **Grenade:** every 12 s it winds up for 1 s, then hits the whole party for 0.6× a basic hit | guard | 50%: equipment. 15%: tier essence. Medium gold |
| — | Mutant Soldier (humanoid) | 4 | **Mutated Hide:** 25% chance on hit of Bleeding (1 stack, 4 s). Takes 15% less damage | brute | 50%: equipment. 50%: Ichor. 15%: tier essence. Medium gold |

### Act V: Prison (floors 21–25)

| # | Monster | Tier | Abilities | AI | Extra loot |
|---|---|---|---|---|---|
| 12 | Half Creature 03 | 1 | **Chain:** 20% chance on hit to Grapple the party for 2 s | swarm | 10%: Ichor |
| 14 | Sufferer | 2 | **Despair:** 20% chance on hit of Weakened (deals 20% less, 4 s). Runs away below 25% HP | swarm | 25%: Ichor. 10%: small gold |
| 25 | Orc 03 | 2 | **Cage Helmet:** takes 10% less damage | brute | 25%: Fang. 10%: small gold |
| 26 | Magur | 3 | **Little Healer:** every 8 s, heals the most-hurt ally below 70% HP for 20% of its max HP, instead of attacking | guard | 35%: Fang. 15%: small gold |
| 27 | Azrak | 3 | **Spiked Mask:** Reflecting (melee) 10% | brute | 35%: Fang. 15%: small gold |
| 29 | Warrior 02 (leopard) | 3 | **Pounce:** 20% chance on hit of Bleeding (1 stack, 4 s). Starts a fight by leaping onto a side tile. Fast | hunter | 35%: Fang. 15%: small gold |
| 30 | Kanit | 3 | **Ambush:** its first attack from hiding is a critical hit | ambusher | 35%: Fang. 15%: small gold |
| 31 | Gnur | 3 | **Hex:** 25% chance on hit of Weakened (deals 25% less, 5 s) | guard | 35%: Fang. 15%: small gold |
| 32 | Dardan | 3 | **Tusks:** 20% chance on hit of Bleeding (1 stack, 4 s) | brute | 35%: Fang. 15%: small gold |
| 33 | Costalmed | 3 | **Leg Plates:** takes 20% less melee damage (ranged and spells hit normally) | guard | 35%: Fang. 15%: small gold |
| 34 | Orc 05 | 3 | **Crush:** 25% chance on hit of Slowed for 3 s | brute | 35%: Fang. 15%: small gold |
| 35 | Orc 06 | 3 | **Arm Spikes:** 25% chance on hit of Bleeding (1 stack, 4 s) | hunter | 35%: Fang. 15%: small gold |
| 60 | Orc 01 | 4 | **Cleave:** every 10 s it winds up for 1.5 s, then hits one front-row member for 2× a basic hit | brute | 50%: equipment. 50%: Fang. 15%: tier essence. Medium gold |
| 61 | Orc 02 | 4 | **Spiked Plate:** takes 25% less melee damage (ranged and spells hit normally). Reflecting (melee) 10% | guard | 50%: equipment. 50%: Fang. 15%: tier essence. Medium gold |
| 62 | Ursag | 4 | **Antlered Charge:** every 12 s hits a member it can reach for 1.25× a basic hit, Knocking the party Back 1 tile | hunter | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 63 | Orc 04 | 4 | **Shaman:** every 6 s, heals the most-hurt ally below 70% HP for 30% of its max HP, instead of attacking. Shoots: its basic attack reaches either row, for 70% of a basic hit. 30% chance on hit of Weakened (deals 20% less, 5 s) | guard | 50%: equipment. 50%: Fang. 15%: tier essence. Medium gold |
| 64 | Bear Warrior | 4 | **Maul:** every 12 s it winds up for 1 s, then hits one front-row member for 2× a basic hit, with Bleeding (2 stacks, 4 s) | brute | 50%: equipment. 50%: Fang. 15%: tier essence. Medium gold |
| 65 | Bull Warrior | 4 | **Bull Rush:** every 10 s hits a member it can reach for 1.25× a basic hit, Knocking the party Back 1 tile | brute | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 66 | Crocodile Warrior | 4 | **Death Roll:** 30% chance on hit to Grapple the party for 3 s and 20% chance on hit of Bleeding (1 stack, 4 s) | guard | 50%: equipment. 50%: Fang. 15%: tier essence. Medium gold |
| 67 | Elephant Warrior | 4 | **Full Plate:** takes 30% less melee damage (ranged and spells hit normally). Can't be Knocked Back, Pulled or Stunned. Slow | guard | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 82 | Exterminator | 4 | **Sweep:** every 12 s it winds up for 1 s, then hits the whole party for 0.75× a basic hit | brute | 50%: equipment. 15%: tier essence. Medium gold |
| 89 | Troll (Creatures Mega) | 4 | **Thick Hide:** 25% chance on hit of Slowed for 3 s. Takes 15% less damage | brute | 50%: equipment. 50%: Fang. 15%: tier essence. Medium gold |
| 90 | Executioner | 4 | **Execute:** every 15 s it winds up for 2 s, then hits one front-row member for 2.5× a basic hit | guard | 50%: equipment. 15%: tier essence. Medium gold |

### Act VI: Cyberspace (floors 26–30)

| # | Monster | Tier | Abilities | AI | Extra loot |
|---|---|---|---|---|---|
| — | Cyber Convict (humanoid) | 1 | **Shock Collar:** 15% chance on hit of Weakened (deals 15% less, 4 s) | swarm | 10%: Circuit Shard |
| — | Dystopian Trooper (humanoid) | 2 | **Rifle:** shoots: its basic attack reaches either row, for 80% of a basic hit | guard | 25%: Circuit Shard. 10%: small gold |
| — | Wraith (humanoid) | 2 | **Chill Touch:** 25% chance on hit of Weakened (deals 20% less, 4 s). Its first attack from hiding is a critical hit | ambusher | 25%: Circuit Shard. 10%: small gold |
| 46 | Creature 07 (10 Creatures) | 3 | **Glitch Blink:** 20% chance on hit of Weakened (deals 20% less, 4 s). Starts a fight by leaping onto a side tile. Fast | hunter | 35%: Circuit Shard. 15%: small gold |
| 47 | Creature 02 (10 Creatures) | 3 | **Charge:** every 12 s hits a member it can reach for 1× a basic hit, Knocking the party Back 1 tile | brute | 35%: Horn. 15%: small gold |
| 48 | Creature 03 (10 Creatures) | 3 | **Tendrils:** 20% chance on hit to Grapple the party for 2 s and 20% chance on hit of Weakened (deals 20% less, 4 s) | hunter | 35%: Horn. 15%: small gold |
| 75 | Creature 08 (10 Creatures) | 4 | **Bulwark:** takes 25% less melee damage (ranged and spells hit normally) | guard | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 76 | Creature 10 (10 Creatures) | 4 | **Curse:** 35% chance on hit of Weakened (deals 30% less, 6 s) | hunter | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 77 | Creature 01 (10 Creatures) | 4 | **Spiked Shoulders:** Reflecting (melee) 15% | guard | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 78 | Creature 09 (10 Creatures) | 4 | **Corrupted Data:** 30% chance on hit of Poisoned (10% of its hit per second, 5 s) | hunter | 50%: equipment. 50%: Venom Sac. 15%: tier essence. Medium gold |
| 79 | Creature 06 (10 Creatures) | 4 | **Bulk:** 30% chance on hit of Slowed for 3 s. Takes 15% less damage. Slow | brute | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 80 | Creature 04 (10 Creatures) | 4 | **Reap:** every 10 s it winds up for 1.5 s, then hits one front-row member for 2× a basic hit, with Bleeding (2 stacks, 4 s) | brute | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 81 | Creature 05 (10 Creatures) | 4 | **Twin Blades:** 35% chance on hit of Bleeding (1 stack, 4 s). Its first attack from hiding is a critical hit | ambusher | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 85 | Horned | 4 | **Pounce:** 25% chance on hit of Bleeding (1 stack, 4 s). Starts a fight by leaping onto a side tile | hunter | 50%: equipment. 50%: Horn. 15%: tier essence. Medium gold |
| 94 | Fantasy Animal (raptor) | 4 | **Pounce:** starts a fight by leaping onto a side tile. Fast | hunter | 50%: equipment. 50%: Fang. 15%: tier essence. Medium gold |

### Minibosses and floor bosses

Floor bosses keep the floor-boss kit (GDD §8.2a, Q-88), with their own HP and damage tuning (`balance.md` §3). The minibosses aren't in the simulation yet, like The Commander.

| Monster | Role | Abilities | Loot |
|---|---|---|---|
| Alfa (#95) | Miniboss, Act II | **Scythe Arm:** every 12 s it winds up for 1.5 s, then hits one front-row member for 2.5× a basic hit plus 2 Bleeding stacks. **Brood:** once, at 50% HP, two Parasits burst out of it | Equipment, Faint essence, medium gold |
| Titan (#102) | Floor-10 boss | The floor-boss kit | 2 equipment pieces (at least one Uncommon), a tier-2 Ki Seal, large gold |
| Spider (#100) | Miniboss, Act III | **Web:** every 15 s, Grapples the party for 3 s. **Venom Bite:** 50% chance on hit of Poisoned (15% of its hit per second, 6 s) | Equipment, Venom Sac ×2, Bright essence |
| Nasty (#104) | Floor-15 boss | The floor-boss kit | As Titan, tier-3 Ki Seal |
| Demon (#96) | Miniboss, Act IV | **Hellfire:** every 12 s, hits the whole party for 0.75× a basic hit with a 50% chance each of Weakened (20%, 5 s). Takes 15% less damage | Equipment, Horn ×2, Bright essence |
| Devil (#98) | Floor-20 boss | The floor-boss kit | As Titan, tier-4 Ki Seal |
| Troll (#99, the Warden) | Floor-25 boss | The floor-boss kit | As Titan, tier-5 Ki Seal |
| Befouler (#97) | Miniboss, Act VI | **Plague:** every 10 s, Poisons the whole party (10% of its hit per second, 6 s). Shoots | Equipment, Circuit Shard ×2, Radiant essence |
| Hunter (#103) | Miniboss, Act VI | **Ground Slam:** every 12 s it winds up for 2 s, then hits the whole party for 1× a basic hit and Knocks it Back 1 tile. Can't be Stunned | Equipment, Horn ×2, Radiant essence |
| Fantasy Dragon (#107) | Floor-30 boss | The floor-boss kit | The final reward (GDD §10) |

**Encounter rules** from claude-ue5, for the floor generator (not simulated):
- **Caged monsters (Act V).** Prison cells hold caged monsters that fight only when the party opens the cell. Some cells hold prisoners who give a gift (a consumable or a crafting material) when freed.
- **Passive giants.** The Elephant Warrior and the optional Fantasy Elephant ignore the party until it strikes them.
- **Recolours.** The source's infernal, venom and frost variants can mark tougher versions of a monster. For example, venom recolours in the lab could poison on every hit.

**In the balance simulation** since 2026-12-01: every Act II–VI type above with an AI profile. With the abilities on, floors 11–30 first came out far harder than the targets: careful regular fights dealt 49–63% of party HP and downed a member in 8–38% of them. Floors 6–30 were then recalibrated: monster HP, monster damage and elite HP, and the bosses with `tools/boss_grid.gd`. The results are in `balance.md`, finding 10. Not simulated:
- Grappled;
- walking speed;
- the minibosses;
- the encounter rules.
## Gaps

- **No mimic model.** *The Mimic Hunt* needs a chest that moves and attacks (Q-52).
- **Nothing digital for cyberspace.** No model looks like a program or ICE. Cyberspace relies on demons and futuristic soldiers, plus a new glitch variant (Q-51).
- **Missing animations.** The fish-men (Monsters Underwater) and many UE4-mannequin models have no fighting clips of their own. claude-ue5 borrows the Fantasy Pack's clips, so Godot needs retargeting (Q-53).
- **Abilities, AI and loot:** approved for all six acts (above, Q-45, resolved 2026-12-01).
- **No drone models.** claude-ue5 has hovering Sentry, Grenadier and Bomber Drones that would suit the datacenter and cyberspace, but no drone is in the Fab library list here. The cyberspace shooters are Dystopian Troopers for now.
