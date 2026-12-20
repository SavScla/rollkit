# RollKit

Weighted rarity rolls for Roblox RNG and "roll for ..." games, in one small Luau module with no dependencies.

- **Rarity tiers with luck** that favours rarer tiers (and never boosts Common)
- **Pity**: "Legendary guaranteed within 50 rolls", stored as plain data you can save
- **Luck chains**: land a clover, re-roll with x2 luck, chain up to x64
- **Fixed-odds rolls** for premium or "jackpot" rolls
- **Exact "1 in N" odds** for your UI, plus a simulator to balance with
- **Mutations** (Shiny, Golden ... Primordial): 1-in-N chances, value multipliers, and model effects (tint, material, glow, halo, horns, particles)
- **Presets** taken from a live game: 7 rarities from 1 in 1 to 1 in 2,000,000, pity, clovers, jackpot odds and 20 mutations

RollKit only does the maths and the looks. It never touches DataStores or remotes, so it fits into any game.

## Install

**Wally**

```toml
[dependencies]
RollKit = "savscla/rollkit@0.1.0"
```

**Manually:** copy the `src` folder into `ReplicatedStorage` as a ModuleScript named `RollKit` (`init.luau` is the module, the other files are its children). Or build it with Rojo: `rojo build -o RollKit.rbxm`.

## Quick start

```lua
local RollKit = require(ReplicatedStorage.Packages.RollKit)

local roller = RollKit.new({
	rarities = RollKit.Presets.RARITIES, -- or your own, see below
	items = ReplicatedStorage.Items:GetChildren(), -- Models with a "Rarity" attribute
	pity = RollKit.Presets.PITY,
	chain = RollKit.Presets.CHAIN,
})

local pity = {} -- one per player; save it with their data
local result = roller:roll({ luck = 2, pity = pity })

print(result.item, result.rarity, RollKit.Format.odds(roller:oddsOf(result.item)))
--> Model  Legendary  1 in 75
```

Roll on the **server** only. A full example with a rate-limited RemoteFunction is in [`examples/RollService.server.luau`](examples/RollService.server.luau).

## Rarities and luck

```lua
local roller = RollKit.new({
	rarities = {
		{ key = "Common", weight = 70, luckPower = 0 }, -- luck never boosts Common
		{ key = "Rare", weight = 25 }, -- luckPower defaults to 1
		{ key = "Epic", weight = 5, luckPower = 1.5 }, -- rarer tiers gain more from luck
	},
	items = {
		{ name = "Slime", rarity = "Common" },
		{ name = "Dragon", rarity = "Epic" },
	},
})
```

- List rarities from most common to rarest. Weights are relative, so `70 / 25 / 5` and `0.7 / 0.25 / 0.05` mean the same.
- With luck `L`, each weight becomes `weight * L ^ luckPower`. A rarity is picked first, then an item inside it evenly.
- Items can be anything: tables with a `rarity` field, Instances with a `Rarity` attribute, or your own type with `rarityOf = function(item) return ... end`.
- Rarities with no items are skipped. Call `roller:setItems(list)` after adding items.

## Rolling

```lua
roller:roll({
	luck = 5, -- default 1
	pity = playerPity, -- counters, updated in place
	minRarity = "Rare", -- never roll below this
	rng = Random.new(seed), -- repeatable results
	chain = false, -- skip the luck chain this time
})
--> { item, rarity, luck, chain = { steps landed }, pityHit = "Legendary" or nil }

roller:rollWithOdds(RollKit.Presets.JACKPOT_ODDS, { pity = playerPity })
-- fixed percent table, e.g. 72% Legendary, 25% Mythic, 2.5% Secret, 0.4% Godly, 0.1% Celestial
```

**Pity** rules say "at least this rarity within N rolls". The counters are a plain table (`{ Legendary = 12, Mythic = 340 }`), so save them with the player. Getting a rarity resets its counter and every lower one. `roller:pityProgress(pity)` gives rolls left for your UI.

**Luck chains** (clovers): each roll has a `chance` to land a booster first. Its `mult` multiplies the roll's luck, and the roll tries again, up to `max` boosters. Every booster in a chain is rarer than the last.

## Odds for your UI

```lua
roller:rarityChances(luck) --> { { rarity, chance, oneIn, items }, ... }
roller:oddsOf(item, luck) --> 2001711  ("1 in 2,001,711")
roller:chainOdds("Mythic") --> 1200
roller:simulate(100000, { luck = 10 }) --> { Common = 61234, Rare = 30201, ... }
```

Odds ignore luck chains, which are random. Show players real odds: Roblox requires it for paid random items.

## Mutations

```lua
local mutations = RollKit.Mutations.new() -- the 20 presets, or pass your own list

local m = mutations:roll(nil, result.luck) --> { key = "Golden", mult = 2, ... }
mutations:multFor("Golden", "Dragon") --> 2.08 (each item has its own fixed strength)
mutations:multText("Golden", "Dragon") --> "x2.08"
mutations:oddsOf("Primordial") --> 1000000

-- client: show it
local model = item:Clone()
mutations:apply(model, m.key) -- pass true as a 3rd argument to skip lights/particles
local stop = RollKit.Mutations.startRainbow(model) -- rainbow ones; stops on its own when the model is destroyed
```

A mutation list starts with the plain version (`chance = 1`), then rarer ones. Each has a `chance` (1 in N), a `mult`, and optional looks: `color`, `material`, `tint`, `glow`, `sparkle`, `rainbow`, `halo`, `horns`, `particles` (`snow`, `fire`, `bubbles`, `sparks`, `smoke`, `stars`, `void`, `feathers`). Rarer mutations are checked first; luck multiplies every chance by `luck ^ 0.5` (change it with `Mutations.new(list, { luckPower = 1 })`).

## Text helpers

```lua
RollKit.Format.short(4750000) --> "4.75M"   (rounds down: 999,999 is "999K")
RollKit.Format.odds(2001711) --> "1 in 2,001,711"
RollKit.Format.percent(0.0004) --> "0.04%"
RollKit.Format.commas(1234567) --> "1,234,567"
```

## Tests

`tests/RollKit.spec.luau` needs no framework. In Studio's command bar, with both in place:

```lua
local r = require(game.ReplicatedStorage.RollKitTests)(require(game.ReplicatedStorage.RollKit))
print(r.passed, "passed", #r.failures, "failed") for _, f in r.failures do warn(f) end
```

## Contributing

Issues and pull requests are welcome. Please run the tests and keep the module dependency-free.

## License

MIT. See [LICENSE](LICENSE).

Made by [SavScla](https://github.com/SavScla).
