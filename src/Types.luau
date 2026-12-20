--!strict
-- Shared types for RollKit.

-- One rarity tier. List them from most common to rarest.
export type RarityDef = {
	key: string, -- unique id, e.g. "Legendary"
	weight: number, -- relative chance (any scale: 75 / 21 / 4 or 0.75 / 0.21 / 0.04)
	luckPower: number?, -- with luck L the weight becomes weight * L ^ luckPower. Default 1. 0 = luck never boosts it
	label: string?, -- display name (optional, for your UI)
	color: Color3?, -- display colour (optional, for your UI)
}

-- "You're guaranteed at least this rarity within this many rolls."
export type PityRule = {
	rarity: string,
	rolls: number,
}

-- One booster in a luck chain (e.g. a clover): landing it multiplies the roll's luck by `mult`.
export type ChainStep = {
	key: string,
	mult: number,
	weight: number, -- how often it comes up compared to the other steps
	label: string?,
	color: Color3?,
}

export type ChainConfig = {
	chance: number, -- chance (0-1) that a roll, or each re-roll, lands on a booster
	max: number, -- most boosters one roll can chain
	steps: { ChainStep }, -- weakest first; each booster in a chain is rarer than the last
}

-- A fixed-odds table (e.g. a paid "jackpot" roll): chance is a relative weight, usually a percent.
export type OddsEntry = {
	rarity: string,
	chance: number,
}

export type Config = {
	rarities: { RarityDef },
	items: { any }?, -- anything: tables with a `rarity` field, or Instances with a "Rarity" attribute
	rarityOf: ((item: any) -> string)?, -- override how an item's rarity is read
	pity: { PityRule }?,
	chain: ChainConfig?,
}

-- Per-player pity counters: rolls since each pity rarity last came up. Plain data: save it as-is.
export type PityState = { [string]: number }

export type RollOptions = {
	luck: number?, -- luck multiplier, 1 = normal
	rng: Random?, -- pass Random.new(seed) for repeatable results
	pity: PityState?, -- this player's pity counters (updated in place)
	minRarity: string?, -- never roll below this rarity
	chain: boolean?, -- false = skip the luck chain for this roll
}

export type RollResult = {
	item: any,
	rarity: string,
	luck: number, -- the luck this roll really used (after chain boosts)
	chain: { ChainStep }, -- boosters landed before the item, in order
	pityHit: string?, -- the pity rule that forced this roll, if any
}

export type RarityChance = {
	rarity: string,
	chance: number, -- 0-1
	oneIn: number, -- "1 in N"
	items: number, -- how many items share it
}

-- One mutation (a "version" of an item). The first entry in a list is the plain, unmutated one.
export type MutationDef = {
	key: string,
	label: string?,
	chance: number, -- 1 in N (the first, plain entry uses 1)
	mult: number, -- value multiplier (1 = none)
	color: Color3?,
	material: Enum.Material?,
	tint: number?, -- 0-1: how far part colours blend toward `color`
	glow: boolean?, -- Highlight + PointLight
	sparkle: boolean?,
	rainbow: boolean?, -- cycling Highlight colour (call Mutations.startRainbow on the client)
	halo: boolean?,
	horns: boolean?,
	particles: string?, -- "snow" | "fire" | "bubbles" | "sparks" | "smoke" | "stars" | "void" | "feathers"
}

return {}
