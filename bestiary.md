# Bestiary

Monster roster for **The Beautiful Dungeon Crawler**. See [`game-design-doc.md`](game-design-doc.md) §8 for combat rules and [`requirements.md`](requirements.md) MON-xx for requirements.

| | |
|---|---|
| Status | Draft 1. Only the roster is drafted. Stats, AI and abilities are not designed yet (Q-45) |
| Source | [beknar/claude-ue5](https://github.com/beknar/claude-ue5): `docs/monsters.md` (107 creatures ranked by looks) and `docs/humanoid_enemies.md` (140 humanoid enemies). Those pages have a picture of every model |
| Asset location | `I:\game assets\3d epicgames media packs\VaultCache\FabLibrary` (Fab library cache, in Unreal format). The *Creatures Insects Pack* and *Humanoids Monsters Pack* exist only in Unity format |

> **Licensing gate (Q-33).** These are Fab packs, mostly stored as Unreal assets. Before a model is brought into Godot, check that its Fab license allows use outside Unreal Engine (some Fab content is restricted to Unreal Engine), and plan how to convert it (Unreal or Unity → FBX/glTF → Godot). claude-ue5 already has extraction scripts (`pipeline/blender_numpy/unity_extract.py`). Record every converted model in the asset manifest.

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
| The Commander's Sword | Dark Knight (humanoid) |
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

## Gaps

- **No mimic model.** *The Mimic Hunt* needs a chest that moves and attacks (Q-52).
- **Nothing digital for cyberspace.** No model looks like a program or ICE. Cyberspace relies on demons and futuristic soldiers, plus a new glitch variant (Q-51).
- **Missing animations.** The fish-men (Monsters Underwater) and many UE4-mannequin models have no fighting clips of their own. claude-ue5 borrows the Fantasy Pack's clips, so Godot needs retargeting (Q-53).
- **Stats.** No HP, damage, AC, abilities, AI behavior or loot table exists for any monster (Q-45).
