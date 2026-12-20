--!strict
-- RollKit tests. No test framework needed: require this ModuleScript and call it with RollKit.
--   local results = require(path.to.RollKit.spec)(require(path.to.RollKit))
--   print(results.passed, "passed", #results.failures, "failed")

return function(RollKit: any): { passed: number, failures: { string } }
	local passed = 0
	local failures: { string } = {}

	local function test(name: string, fn: () -> ())
		local ok, err = pcall(fn)
		if ok then
			passed += 1
		else
			table.insert(failures, name .. ": " .. tostring(err))
		end
	end

	local function near(a: number, b: number, tolerance: number, what: string)
		assert(math.abs(a - b) <= tolerance, `{what}: expected ~{b}, got {a}`)
	end

	local Presets = RollKit.Presets
	local function items(perRarity: { [string]: number })
		local list = {}
		for rarity, n in perRarity do
			for i = 1, n do table.insert(list, { name = rarity .. i, rarity = rarity }) end
		end
		return list
	end
	local ALL = items({ Common = 4, Rare = 3, Legendary = 2, Mythic = 2, Secret = 1, Godly = 1, Celestial = 1 })

	test("rejects bad configs", function()
		assert(not pcall(RollKit.new, {}), "no rarities")
		assert(not pcall(RollKit.new, { rarities = { { key = "A", weight = -1 } } }), "negative weight")
		assert(not pcall(RollKit.new, { rarities = { { key = "A", weight = 1 }, { key = "A", weight = 1 } } }), "duplicate key")
		assert(not pcall(RollKit.new, { rarities = Presets.RARITIES, pity = { { rarity = "Nope", rolls = 5 } } }), "unknown pity rarity")
	end)

	test("luck boosts rare tiers and never Common", function()
		local r = RollKit.new({ rarities = Presets.RARITIES, items = ALL })
		assert(r:weightOf("Common", 1000) == 75, "Common weight changed with luck")
		near(r:weightOf("Rare", 10), 210, 1e-9, "Rare at x10")
		assert(r:weightOf("Celestial", 100) / r:weightOf("Celestial", 1) > r:weightOf("Rare", 100) / r:weightOf("Rare", 1), "rarer tiers should gain more from luck")
	end)

	test("rarity chances add up to 1 and match the weights", function()
		local r = RollKit.new({ rarities = Presets.RARITIES, items = ALL })
		local sum = 0
		for _, c in r:rarityChances(1) do sum += c.chance end
		near(sum, 1, 1e-9, "sum")
		local total = 75 + 21 + 4 + 0.08 + 0.005 + 0.0005 + 0.00005
		near(r:rarityChances(1)[1].chance, 75 / total, 1e-12, "Common chance")
		assert(r:oddsOf(ALL[1]) >= 1, "odds")
	end)

	test("exact odds of one item", function()
		local list = items({ Common = 1, Rare = 1, Celestial = 1 })
		local r = RollKit.new({ rarities = Presets.RARITIES, items = list })
		local celestial
		for _, it in list do if it.rarity == "Celestial" then celestial = it end end
		assert(r:oddsOf(celestial) == math.floor((75 + 21 + 0.00005) / 0.00005 + 0.5), "Celestial odds")
		assert(r:oddsOf({ rarity = "Celestial" }) == math.huge, "an item that isn't in the pool can't be rolled")
	end)

	test("simulated rolls match the chances", function()
		local r = RollKit.new({ rarities = { { key = "A", weight = 3 }, { key = "B", weight = 1 } }, items = items({ A = 1, B = 1 }) })
		local counts = r:simulate(40000, { rng = Random.new(7) })
		near(counts.A / 40000, 0.75, 0.01, "A share")
	end)

	test("same seed gives the same rolls", function()
		local r = RollKit.new({ rarities = Presets.RARITIES, items = ALL, chain = Presets.CHAIN })
		local a, b = Random.new(42), Random.new(42)
		for _ = 1, 200 do
			local x, y = r:roll({ rng = a, luck = 50 }), r:roll({ rng = b, luck = 50 })
			assert(x and y and x.item == y.item and x.luck == y.luck, "rolls differ")
		end
	end)

	test("pity forces the rarity on the last roll and resets", function()
		local rarities = { { key = "Common", weight = 1 }, { key = "Legendary", weight = 0 } }
		local r = RollKit.new({ rarities = rarities, items = items({ Common = 1, Legendary = 1 }), pity = { { rarity = "Legendary", rolls = 10 } } })
		local state = {}
		for i = 1, 9 do
			local res = r:roll({ pity = state })
			assert(res and res.rarity == "Common", "roll " .. i .. " should be Common")
		end
		assert(state.Legendary == 9, "counter should be 9, got " .. tostring(state.Legendary))
		assert(r:pityProgress(state)[1].left == 1, "1 roll left")
		local res = r:roll({ pity = state })
		assert(res and res.rarity == "Legendary" and res.pityHit == "Legendary", "10th roll should be a pity Legendary")
		assert(state.Legendary == 0, "counter should reset")
	end)

	test("rarest pity wins and also resets lower guarantees", function()
		local r = RollKit.new({ rarities = Presets.RARITIES, items = ALL, pity = Presets.PITY })
		local state = { Legendary = 49, Mythic = 999, Secret = 3 }
		local res = r:roll({ pity = state, rng = Random.new(1) })
		assert(res and res.pityHit == "Mythic", "Mythic pity should win over Legendary")
		local order = { Mythic = 4, Secret = 5, Godly = 6, Celestial = 7 }
		assert(order[res.rarity], "got " .. tostring(res and res.rarity))
		assert(state.Legendary == 0 and state.Mythic == 0, "Legendary and Mythic counters reset")
	end)

	test("minRarity is respected", function()
		local r = RollKit.new({ rarities = Presets.RARITIES, items = ALL })
		local counts = r:simulate(2000, { minRarity = "Legendary", rng = Random.new(3) })
		assert(counts.Common == nil and counts.Rare == nil, "rolled below Legendary")
	end)

	test("luck chain stacks and only climbs", function()
		local chain = { chance = 0.999999, max = 3, steps = Presets.CHAIN.steps }
		local r = RollKit.new({ rarities = Presets.RARITIES, items = ALL, chain = chain })
		local rng = Random.new(11)
		for _ = 1, 300 do
			local res = r:roll({ rng = rng, luck = 2 })
			assert(res, "no result")
			local luck, lastIndex = 2, 0
			for _, s in res.chain do
				local index = table.find(chain.steps, s) :: number
				assert(index > lastIndex, "chain went down")
				lastIndex = index
				luck *= s.mult
			end
			near(res.luck, luck, 1e-9, "luck")
		end
		local none = r:roll({ chain = false })
		assert(none and #none.chain == 0, "chain = false should skip the chain")
		assert(RollKit.new({ rarities = Presets.RARITIES, items = ALL, chain = Presets.CHAIN }):chainOdds("Common") == 24, "1 in 24 for a Common clover")
	end)

	test("fixed odds roll skips empty rarities", function()
		local r = RollKit.new({ rarities = Presets.RARITIES, items = items({ Common = 1, Legendary = 1, Mythic = 1 }) })
		local rng = Random.new(5)
		local seen = {}
		for _ = 1, 3000 do
			local res = r:rollWithOdds(Presets.JACKPOT_ODDS, { rng = rng })
			assert(res, "no result")
			seen[res.rarity] = (seen[res.rarity] or 0) + 1
		end
		assert(seen.Common == nil, "Common isn't in the jackpot table")
		near(seen.Legendary / 3000, 72 / 97, 0.03, "Legendary share")
	end)

	test("Instance items use the Rarity attribute", function()
		local a = Instance.new("Model")
		a:SetAttribute("Rarity", "Rare")
		local r = RollKit.new({ rarities = Presets.RARITIES, items = { a } })
		local res = r:roll()
		assert(res and res.item == a and res.rarity == "Rare", "instance roll")
		a:Destroy()
	end)

	test("mutation chances add up to 1 and luck helps", function()
		local m = RollKit.Mutations.new()
		local sum = 0
		for _, def in m.list do sum += m:chanceOf(def.key) end
		near(sum, 1, 1e-9, "sum")
		assert(m:chanceOf("Primordial", 100) > m:chanceOf("Primordial", 1), "luck should help")
		-- Shiny (1 in 5) and plain both need every rarer check to fail first: Shiny = 0.2 / 0.8 of plain
		near(m:chanceOf("Shiny"), m:chanceOf("Normal") * 0.2 / 0.8, 1e-12, "Shiny")
		assert(m:oddsOf("Primordial") == 1000000, "Primordial odds " .. m:oddsOf("Primordial"))
	end)

	test("mutation multipliers: per item, always above plain, rarer always higher", function()
		local m = RollKit.Mutations.new()
		for _, name in { "Goku", "Sword", "Pet", "" } do
			local last = 1
			for i = 2, #m.list do
				local v = m:multFor(m.list[i].key, name)
				assert(v > last, `{name}: {m.list[i].key} should beat the one before`)
				last = v
			end
		end
		assert(m:multFor("Golden") == 2 and m:multText("Golden") == "x2", "Golden x2")
		assert(m:multFor("Normal", "Goku") == 1, "plain is x1")
		assert(m:factorOf("Goku") == m:factorOf("Goku"), "factor is stable")
	end)

	test("mutation rolls are mostly plain", function()
		local m = RollKit.Mutations.new()
		local rng, plain = Random.new(9), 0
		for _ = 1, 10000 do
			if m:roll(rng).key == "Normal" then plain += 1 end
		end
		near(plain / 10000, m:chanceOf("Normal"), 0.02, "plain share")
	end)

	test("apply dresses a model", function()
		local m = RollKit.Mutations.new()
		local model = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Parent = model
		local head = Instance.new("Part")
		head.Name = "Head"
		head.Size = Vector3.new(1, 1, 1)
		head.Parent = model
		m:apply(model, "Primordial")
		assert(model:GetAttribute("Mutation") == "Primordial", "attribute")
		assert(model:FindFirstChild("MutationGlow") and model:FindFirstChild("MutationHalo"), "glow and halo")
		assert(root:FindFirstChildWhichIsA("ParticleEmitter") and root:FindFirstChildWhichIsA("PointLight"), "particles and light")
		assert(head.Material == Enum.Material.Neon, "material")
		local demon = Instance.new("Model")
		local h2 = head:Clone()
		h2.Parent = demon
		m:apply(demon, "Demonic", true)
		local horns = 0
		for _, c in demon:GetChildren() do if c.Name == "MutationHorn" then horns += 1 end end
		assert(horns == 2, "2 horns")
		assert(demon:FindFirstChildWhichIsA("ParticleEmitter", true) == nil, "lowEffects skips particles")
		local stop = RollKit.Mutations.startRainbow(model)
		stop()
		model:Destroy()
		demon:Destroy()
	end)

	test("number and odds text", function()
		local F = RollKit.Format
		local cases: { { any } } = { { 0, "0" }, { 2.5, "2.5" }, { 999, "999" }, { 1500, "1.5K" }, { 999999, "999K" },
			{ 4750000, "4.75M" }, { 2.5e12, "2.5T" }, { 120000, "120K" }, { -1500, "-1.5K" } }
		for _, c in cases do
			assert(F.short(c[1]) == c[2], `short({c[1]}) = {F.short(c[1])}, expected {c[2]}`)
		end
		assert(F.odds(2001711) == "1 in 2,001,711", F.odds(2001711))
		assert(F.odds(math.huge) == "never", "never")
		assert(F.commas(1234567) == "1,234,567", F.commas(1234567))
		assert(F.percent(0.72) == "72%", F.percent(0.72))
		assert(F.percent(0.0004) == "0.04%", F.percent(0.0004))
		assert(F.percent(0.0725) == "7.25%", F.percent(0.0725))
	end)

	return { passed = passed, failures = failures }
end
