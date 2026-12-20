--!strict
--[[
	RollKit: weighted rarity rolls for Roblox RNG / "roll for ..." games.

	  - rarity tiers with luck that favours the rarer ones (luckPower)
	  - pity ("Legendary guaranteed within 50 rolls"), as plain data you can save
	  - luck chains (land a clover, re-roll with x2, chain up to x64)
	  - fixed-odds rolls for premium / jackpot rolls
	  - exact "1 in N" odds for your UI, and a simulator to balance with
	  - mutations (Shiny ... Primordial) with multipliers and model effects

	RollKit never touches DataStores or remotes. Roll on the SERVER; send results to clients.
]]

local Format = require(script.Format)
local Mutations = require(script.Mutations)
local Presets = require(script.Presets)
local Types = require(script.Types)

export type RarityDef = Types.RarityDef
export type PityRule = Types.PityRule
export type ChainStep = Types.ChainStep
export type ChainConfig = Types.ChainConfig
export type OddsEntry = Types.OddsEntry
export type Config = Types.Config
export type PityState = Types.PityState
export type RollOptions = Types.RollOptions
export type RollResult = Types.RollResult
export type RarityChance = Types.RarityChance
export type MutationDef = Types.MutationDef
export type MutationSet = Mutations.MutationSet

type RarityInfo = { def: RarityDef, order: number }

local Roller = {}
Roller.__index = Roller

export type Roller = typeof(setmetatable(
	{} :: {
		_rarities: { RarityDef },
		_info: { [string]: RarityInfo },
		_rarityOf: (any) -> string,
		_byRarity: { [string]: { any } },
		_pity: { PityRule },
		_chain: ChainConfig?,
		_rng: Random,
	},
	Roller
))

local function defaultRarityOf(item: any): string
	local r: any = nil
	if typeof(item) == "Instance" then
		r = item:GetAttribute("Rarity")
	elseif type(item) == "table" then
		r = item.rarity
	end
	return if type(r) == "string" then r else ""
end

local function oneIn(p: number): number
	return if p > 0 then math.max(1, math.floor(1 / p + 0.5)) else math.huge
end

local function pickFrom(list: { any }, rng: Random): any
	return list[rng:NextInteger(1, #list)]
end

local function new(config: Config): Roller
	assert(type(config) == "table", "RollKit.new: expected a config table")
	assert(type(config.rarities) == "table" and #config.rarities > 0, "RollKit.new: config.rarities must list at least one rarity")
	local info: { [string]: RarityInfo } = {}
	for i, def in config.rarities do
		assert(type(def.key) == "string", `RollKit.new: rarity #{i} has no key`)
		assert(info[def.key] == nil, `RollKit.new: rarity "{def.key}" is listed twice`)
		assert(type(def.weight) == "number" and def.weight >= 0, `RollKit.new: rarity "{def.key}" needs a weight of 0 or more`)
		info[def.key] = { def = def, order = i }
	end
	local pity = table.clone(config.pity or {})
	for _, rule in pity do
		assert(info[rule.rarity], `RollKit.new: pity rarity "{rule.rarity}" isn't in config.rarities`)
		assert(type(rule.rolls) == "number" and rule.rolls >= 1, `RollKit.new: pity for "{rule.rarity}" needs rolls >= 1`)
	end
	table.sort(pity, function(a, b) return info[a.rarity].order > info[b.rarity].order end) -- rarest first
	local chain = config.chain
	if chain then
		assert(chain.chance >= 0 and chain.chance < 1, "RollKit.new: chain.chance must be 0 or more and below 1")
		assert(chain.max >= 0, "RollKit.new: chain.max must be 0 or more")
		assert(#chain.steps > 0, "RollKit.new: chain.steps is empty")
		for _, s in chain.steps do
			assert(s.mult >= 1 and s.weight > 0, `RollKit.new: chain step "{s.key}" needs mult >= 1 and weight > 0`)
		end
	end
	local self = setmetatable({
		_rarities = config.rarities,
		_info = info,
		_rarityOf = config.rarityOf or defaultRarityOf,
		_byRarity = {},
		_pity = pity,
		_chain = chain,
		_rng = Random.new(),
	}, Roller)
	self:setItems(config.items or {})
	return self
end

-- Replace the rollable items (e.g. after adding new ones). Items with an unknown rarity are skipped.
function Roller.setItems(self: Roller, items: { any })
	local by: { [string]: { any } } = {}
	local unknown: { [string]: number } = {}
	for _, item in items do
		local key = self._rarityOf(item)
		if self._info[key] == nil then
			unknown[key] = (unknown[key] or 0) + 1
			continue
		end
		local list = by[key]
		if not list then
			list = {}
			by[key] = list
		end
		table.insert(list, item)
	end
	for key, n in unknown do
		warn(`RollKit: skipped {n} item(s) with unknown rarity "{key}"`)
	end
	self._byRarity = by
end

-- the items of one rarity (empty if none)
function Roller.itemsOf(self: Roller, rarity: string): { any }
	return self._byRarity[rarity] or {}
end

-- the rarity definition for a key
function Roller.rarity(self: Roller, key: string): RarityDef?
	local i = self._info[key]
	return i and i.def
end

-- a rarity's weight after luck: weight * luck ^ luckPower
function Roller.weightOf(self: Roller, rarity: string, luck: number?): number
	local i = self._info[rarity]
	if not i then return 0 end
	return i.def.weight * math.max(luck or 1, 1) ^ (i.def.luckPower or 1)
end

-- weighted pick among rarities that have items and are at least minOrder
local function pickRarity(self: Roller, rng: Random, luck: number, minOrder: number): string?
	local total = 0
	local first: string? = nil
	for _, def in self._rarities do
		if self._info[def.key].order >= minOrder and self._byRarity[def.key] then
			first = first or def.key
			total += self:weightOf(def.key, luck)
		end
	end
	if total <= 0 then return first end -- every eligible weight is 0 (e.g. pity into a 0-weight tier)
	local r = rng:NextNumber() * total
	local last: string? = nil
	for _, def in self._rarities do
		if self._info[def.key].order >= minOrder and self._byRarity[def.key] then
			local w = self:weightOf(def.key, luck)
			if w > 0 then
				last = def.key
				r -= w
				if r < 0 then return def.key end
			end
		end
	end
	return last
end

-- a weighted chain step rarer than step index `above` (nil if there is none)
local function pickStep(steps: { ChainStep }, rng: Random, above: number): (ChainStep?, number)
	local total = 0
	for i, s in steps do
		if i > above then total += s.weight end
	end
	if total <= 0 then return nil, above end
	local r = rng:NextNumber() * total
	local lastIndex = above
	for i, s in steps do
		if i > above then
			lastIndex = i
			r -= s.weight
			if r < 0 then return s, i end
		end
	end
	return steps[lastIndex], lastIndex
end

function Roller._countPity(self: Roller, state: PityState, rarity: string)
	local got = self._info[rarity].order
	for _, rule in self._pity do
		if got >= self._info[rule.rarity].order then
			state[rule.rarity] = 0
		else
			state[rule.rarity] = (state[rule.rarity] or 0) + 1
		end
	end
end

-- Roll one item. Returns nil only if there are no items at all.
function Roller.roll(self: Roller, options: RollOptions?): RollResult?
	local opts: RollOptions = options or {}
	local rng = opts.rng or self._rng
	local luck = math.max(opts.luck or 1, 1)

	-- luck chain: the roll may land boosters first; each multiplies luck and is rarer than the last
	local chain: { ChainStep } = {}
	local cfg = self._chain
	if cfg and opts.chain ~= false then
		local above = 0
		while #chain < cfg.max and rng:NextNumber() < cfg.chance do
			local step, index = pickStep(cfg.steps, rng, above)
			if not step then break end
			table.insert(chain, step)
			luck *= step.mult
			above = index
		end
	end

	local baseMin = 1
	if opts.minRarity then
		local i = self._info[opts.minRarity]
		assert(i, `RollKit: unknown minRarity "{opts.minRarity}"`)
		baseMin = i.order
	end
	local minOrder = baseMin
	local pityState = opts.pity
	local pityHit: string? = nil
	if pityState then
		for _, rule in self._pity do -- rarest first
			local order = self._info[rule.rarity].order
			if order > minOrder and (pityState[rule.rarity] or 0) + 1 >= rule.rolls then
				minOrder = order
				pityHit = rule.rarity
				break
			end
		end
	end

	local rarity = pickRarity(self, rng, luck, minOrder) or pickRarity(self, rng, luck, baseMin) or pickRarity(self, rng, luck, 1)
	if not rarity then return nil end
	if pityHit and self._info[rarity].order < self._info[pityHit].order then pityHit = nil end -- that tier had no items
	if pityState then self:_countPity(pityState, rarity) end
	return { item = pickFrom(self._byRarity[rarity], rng), rarity = rarity, luck = luck, chain = chain, pityHit = pityHit }
end

-- Roll from a fixed-odds table instead of weights + luck (premium / jackpot rolls).
-- Rarities with no items are skipped and the others share their chance. Pity counters still update.
function Roller.rollWithOdds(self: Roller, odds: { OddsEntry }, options: RollOptions?): RollResult?
	local opts: RollOptions = options or {}
	local rng = opts.rng or self._rng
	local total = 0
	for _, o in odds do
		assert(self._info[o.rarity], `RollKit: unknown rarity "{o.rarity}" in the odds table`)
		if o.chance > 0 and self._byRarity[o.rarity] then total += o.chance end
	end
	if total <= 0 then return nil end
	local r = rng:NextNumber() * total
	local chosen: string? = nil
	for _, o in odds do
		if o.chance > 0 and self._byRarity[o.rarity] then
			chosen = o.rarity
			r -= o.chance
			if r < 0 then break end
		end
	end
	local rarity = chosen :: string
	if opts.pity then self:_countPity(opts.pity, rarity) end
	return { item = pickFrom(self._byRarity[rarity], rng), rarity = rarity, luck = math.max(opts.luck or 1, 1), chain = {}, pityHit = nil }
end

-- The chance of each rarity (that has items) at this luck, without luck chains.
function Roller.rarityChances(self: Roller, luck: number?): { RarityChance }
	local total = 0
	for _, def in self._rarities do
		if self._byRarity[def.key] then total += self:weightOf(def.key, luck) end
	end
	local out: { RarityChance } = {}
	for _, def in self._rarities do
		local list = self._byRarity[def.key]
		if list then
			local p = if total > 0 then self:weightOf(def.key, luck) / total else 0
			table.insert(out, { rarity = def.key, chance = p, oneIn = oneIn(p), items = #list })
		end
	end
	return out
end

-- "1 in N" for this exact item at this luck (math.huge if it can't be rolled), without luck chains.
function Roller.oddsOf(self: Roller, item: any, luck: number?): number
	local key = self._rarityOf(item)
	local list = self._byRarity[key]
	if not list or not table.find(list, item) then return math.huge end
	for _, c in self:rarityChances(luck) do
		if c.rarity == key then return oneIn(c.chance / #list) end
	end
	return math.huge
end

-- "1 in N" for landing this chain step (e.g. a clover) on a roll
function Roller.chainOdds(self: Roller, stepKey: string): number
	local cfg = self._chain
	if not cfg then return math.huge end
	local total = 0
	local weight = 0
	for _, s in cfg.steps do
		total += s.weight
		if s.key == stepKey then weight = s.weight end
	end
	if total <= 0 then return math.huge end
	return oneIn(cfg.chance * weight / total)
end

-- Pity progress for a player's UI: rolls left until each guarantee.
function Roller.pityProgress(self: Roller, state: PityState): { { rarity: string, rolls: number, done: number, left: number } }
	local out = {}
	for _, rule in self._pity do
		local done = math.min(state[rule.rarity] or 0, rule.rolls)
		table.insert(out, { rarity = rule.rarity, rolls = rule.rolls, done = done, left = rule.rolls - done })
	end
	return out
end

-- Balance helper: roll `count` times and count each rarity. Pass options.pity = {} to include pity.
function Roller.simulate(self: Roller, count: number, options: RollOptions?): { [string]: number }
	local counts: { [string]: number } = {}
	for _ = 1, count do
		local res = self:roll(options)
		if res then counts[res.rarity] = (counts[res.rarity] or 0) + 1 end
	end
	return counts
end

local RollKit = {
	VERSION = "0.1.0",
	new = new,
	Format = Format,
	Mutations = Mutations,
	Presets = Presets,
}

return RollKit
