--!strict
-- Ready-made, play-tested tuning to start from. Copy any of these and change the numbers.
-- These are the values used in a live Roblox roll game; every table is plain data.

local Types = require(script.Parent.Types)

local Presets = {}

-- 7 tiers from 1 in ~1 to 1 in ~2,000,000. Luck boosts rarer tiers harder (luckPower), and never boosts Common.
Presets.RARITIES = {
	{ key = "Common", weight = 75, luckPower = 0, color = Color3.fromRGB(95, 215, 85) },
	{ key = "Rare", weight = 21, luckPower = 1, color = Color3.fromRGB(70, 150, 255) },
	{ key = "Legendary", weight = 4, luckPower = 1.25, color = Color3.fromRGB(255, 190, 40) },
	{ key = "Mythic", weight = 0.08, luckPower = 1.1, color = Color3.fromRGB(200, 80, 255) },
	{ key = "Secret", weight = 0.005, luckPower = 1.2, color = Color3.fromRGB(15, 15, 15) },
	{ key = "Godly", weight = 0.0005, luckPower = 1.3, color = Color3.fromRGB(255, 120, 0) },
	{ key = "Celestial", weight = 0.00005, luckPower = 1.4, color = Color3.fromRGB(80, 230, 255) },
} :: { Types.RarityDef }

-- Guaranteed rarities: Legendary within 50 rolls, Mythic within 1,000, Secret within 15,000.
Presets.PITY = {
	{ rarity = "Legendary", rolls = 50 },
	{ rarity = "Mythic", rolls = 1000 },
	{ rarity = "Secret", rolls = 15000 },
} :: { Types.PityRule }

-- Luck clovers: 1 in 12 rolls lands a clover first, then re-rolls with its luck. Up to 3 chain, each
-- rarer than the last (x2 then x4 then x8 = x64 luck).
Presets.CHAIN = {
	chance = 1 / 12,
	max = 3,
	steps = {
		{ key = "Common", mult = 2, weight = 50, color = Color3.fromRGB(215, 135, 60) },
		{ key = "Uncommon", mult = 4, weight = 25, color = Color3.fromRGB(95, 220, 55) },
		{ key = "Rare", mult = 6, weight = 13, color = Color3.fromRGB(45, 165, 255) },
		{ key = "Epic", mult = 8, weight = 7, color = Color3.fromRGB(170, 70, 255) },
		{ key = "Legendary", mult = 10, weight = 4, color = Color3.fromRGB(255, 200, 30) },
		{ key = "Mythic", mult = 12, weight = 1, color = Color3.fromRGB(255, 80, 200) },
	},
} :: Types.ChainConfig

-- A fixed-odds "jackpot" roll (percent). Luck alone makes the next tier up far likelier than the
-- top ones, so a premium roll reads better from a table like this. Show these odds to players.
Presets.JACKPOT_ODDS = {
	{ rarity = "Legendary", chance = 72 },
	{ rarity = "Mythic", chance = 25 },
	{ rarity = "Secret", chance = 2.5 },
	{ rarity = "Godly", chance = 0.4 },
	{ rarity = "Celestial", chance = 0.1 },
} :: { Types.OddsEntry }

-- 20 mutations, from Shiny (1 in 5, x1.25) to Primordial (1 in 1,000,000, x100).
Presets.MUTATIONS = {
	{ key = "Normal", chance = 1, mult = 1 },
	{ key = "Shiny", chance = 5, mult = 1.25, color = Color3.fromRGB(255, 250, 210), sparkle = true },
	{ key = "Golden", chance = 15, mult = 2, color = Color3.fromRGB(255, 200, 40), material = Enum.Material.Metal, tint = 0.55 },
	{ key = "Diamond", chance = 50, mult = 3, color = Color3.fromRGB(170, 240, 255), material = Enum.Material.Glass, tint = 0.6, sparkle = true },
	{ key = "Emerald", chance = 100, mult = 3.5, color = Color3.fromRGB(40, 220, 110), material = Enum.Material.Glass, tint = 0.55 },
	{ key = "Ruby", chance = 200, mult = 4, color = Color3.fromRGB(230, 30, 60), material = Enum.Material.Glass, tint = 0.55 },
	{ key = "Sapphire", chance = 350, mult = 4.5, color = Color3.fromRGB(40, 90, 255), material = Enum.Material.Glass, tint = 0.55 },
	{ key = "Frost", chance = 600, mult = 5, color = Color3.fromRGB(190, 235, 255), material = Enum.Material.Ice, tint = 0.5, particles = "snow" },
	{ key = "Inferno", chance = 1000, mult = 6, color = Color3.fromRGB(255, 110, 20), tint = 0.45, glow = true, particles = "fire" },
	{ key = "Toxic", chance = 1750, mult = 7, color = Color3.fromRGB(120, 255, 40), tint = 0.5, glow = true, particles = "bubbles" },
	{ key = "Thunder", chance = 3000, mult = 8, color = Color3.fromRGB(255, 240, 80), tint = 0.45, glow = true, particles = "sparks" },
	{ key = "Shadow", chance = 5000, mult = 10, color = Color3.fromRGB(20, 10, 30), tint = 0.8, particles = "smoke" },
	{ key = "Neon", chance = 8500, mult = 12, color = Color3.fromRGB(255, 60, 220), material = Enum.Material.Neon, tint = 0.35, glow = true },
	{ key = "Galaxy", chance = 15000, mult = 15, color = Color3.fromRGB(90, 40, 200), material = Enum.Material.ForceField, tint = 0.6, sparkle = true, particles = "stars" },
	{ key = "Rainbow", chance = 25000, mult = 20, color = Color3.fromRGB(255, 80, 80), tint = 0.45, rainbow = true, glow = true },
	{ key = "Void", chance = 50000, mult = 25, color = Color3.fromRGB(0, 0, 0), material = Enum.Material.ForceField, tint = 0.9, particles = "void" },
	{ key = "Angelic", chance = 100000, mult = 30, color = Color3.fromRGB(255, 255, 235), material = Enum.Material.Neon, tint = 0.4, glow = true, particles = "feathers", halo = true },
	{ key = "Demonic", chance = 200000, mult = 40, color = Color3.fromRGB(160, 0, 20), tint = 0.6, glow = true, particles = "fire", horns = true },
	{ key = "Celestial", chance = 500000, mult = 60, color = Color3.fromRGB(120, 200, 255), material = Enum.Material.ForceField, tint = 0.5, glow = true, sparkle = true, particles = "stars", halo = true },
	{ key = "Primordial", chance = 1000000, mult = 100, color = Color3.fromRGB(255, 170, 0), material = Enum.Material.Neon, tint = 0.5, glow = true, rainbow = true, particles = "void", halo = true },
} :: { Types.MutationDef }

return Presets
