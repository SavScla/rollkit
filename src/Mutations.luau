--!strict
-- Mutations: after rolling an item, roll which version of it the player got (Shiny, Golden ...
-- Primordial). Each has its own "1 in N" chance, a value multiplier, and a look that `apply` puts
-- on a model (tint, material, glow, halo, horns, particles).

local RunService = game:GetService("RunService")

local Types = require(script.Parent.Types)
local Presets = require(script.Parent.Presets)

type MutationDef = Types.MutationDef

type Particle = { tex: string, rate: number, speed: number, life: number, size: number }

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local PARTICLES: { [string]: Particle } = {
	snow = { tex = SPARKLE, rate = 8, speed = 1, life = 2, size = 0.35 },
	fire = { tex = FIRE, rate = 25, speed = 3, life = 0.8, size = 0.9 },
	bubbles = { tex = SPARKLE, rate = 10, speed = 2, life = 1.5, size = 0.4 },
	sparks = { tex = SPARKLE, rate = 30, speed = 8, life = 0.3, size = 0.25 },
	smoke = { tex = SMOKE, rate = 12, speed = 1, life = 2, size = 1.6 },
	stars = { tex = SPARKLE, rate = 14, speed = 0.6, life = 2.5, size = 0.3 },
	void = { tex = SMOKE, rate = 20, speed = 1.5, life = 1.5, size = 1.4 },
	feathers = { tex = SPARKLE, rate = 8, speed = 0.8, life = 3, size = 0.45 },
}

local MutationSet = {}
MutationSet.__index = MutationSet

export type MutationSet = typeof(setmetatable(
	{} :: {
		list: { MutationDef },
		luckPower: number,
		minFactor: number,
		maxFactor: number,
		_byKey: { [string]: MutationDef },
		_index: { [string]: number },
		_factors: { [string]: number },
		_rng: Random,
	},
	MutationSet
))

export type Options = {
	luckPower: number?, -- with luck L every mutation's chance is multiplied by L ^ luckPower (default 0.5)
	minFactor: number?, -- per-item strength range (default 0.85 - 1.2); 1 / 1 = same for every item
	maxFactor: number?,
}

local Mutations = {}
Mutations.PARTICLES = PARTICLES

-- list: plain mutation first, then rarer and rarer. Defaults to Presets.MUTATIONS (20 of them).
function Mutations.new(list: { MutationDef }?, options: Options?): MutationSet
	local defs = list or Presets.MUTATIONS
	local opts: Options = options or {}
	assert(#defs >= 1, "Mutations.new: the list is empty")
	local byKey: { [string]: MutationDef } = {}
	local index: { [string]: number } = {}
	for i, m in defs do
		assert(type(m.key) == "string", `Mutations.new: mutation #{i} has no key`)
		assert(byKey[m.key] == nil, `Mutations.new: "{m.key}" is listed twice`)
		assert(type(m.chance) == "number" and m.chance >= 1, `Mutations.new: "{m.key}" needs a chance of 1 or more (1 in N)`)
		byKey[m.key] = m
		index[m.key] = i
	end
	local self = {
		list = defs,
		luckPower = opts.luckPower or 0.5,
		minFactor = opts.minFactor or 0.85,
		maxFactor = opts.maxFactor or 1.2,
		_byKey = byKey,
		_index = index,
		_factors = {},
		_rng = Random.new(),
	}
	return setmetatable(self, MutationSet)
end

function MutationSet.get(self: MutationSet, key: string): MutationDef
	return self._byKey[key] or self.list[1]
end

-- place in the list: 1 = plain .. #list = rarest. Save this (or the key) per item copy.
function MutationSet.indexOf(self: MutationSet, key: string): number
	return self._index[key] or 1
end

-- chance that one mutation's own check passes (before the rarer ones are checked)
local function passChance(self: MutationSet, m: MutationDef, luck: number?): number
	return math.min(1, math.max(luck or 1, 1) ^ self.luckPower / m.chance)
end

-- Roll a mutation: rarest first, each with its own 1-in-N check. Luck makes rare ones likelier.
function MutationSet.roll(self: MutationSet, rng: Random?, luck: number?): MutationDef
	local r = rng or self._rng
	for i = #self.list, 2, -1 do
		local m = self.list[i]
		if r:NextNumber() < passChance(self, m, luck) then return m end
	end
	return self.list[1]
end

-- The exact chance (0-1) of rolling this mutation, counting that rarer ones are checked first.
function MutationSet.chanceOf(self: MutationSet, key: string, luck: number?): number
	local i = self._index[key]
	if not i then return 0 end
	local p = if i == 1 then 1 else passChance(self, self.list[i], luck)
	for j = i + 1, #self.list do
		p *= 1 - passChance(self, self.list[j], luck)
	end
	return p
end

-- "1 in N" for this mutation (math.huge if it can't happen)
function MutationSet.oddsOf(self: MutationSet, key: string, luck: number?): number
	local p = self:chanceOf(key, luck)
	return if p > 0 then math.max(1, math.floor(1 / p + 0.5)) else math.huge
end

-- Every item gets its own fixed strength between minFactor and maxFactor (from its name), so a
-- Golden sword and a Golden shield differ a little, but on one item a rarer mutation always wins.
function MutationSet.factorOf(self: MutationSet, itemName: string): number
	local f = self._factors[itemName]
	if f then return f end
	local h = 5381
	for k = 1, #itemName do h = (h * 33 + string.byte(itemName, k)) % 1000003 end
	f = self.minFactor + (self.maxFactor - self.minFactor) * (h % 1000) / 999
	self._factors[itemName] = f
	return f
end

-- A mutation's value multiplier, on one item if you pass its name (rounded to 2 decimals).
function MutationSet.multFor(self: MutationSet, key: string, itemName: string?): number
	local m = self:get(key)
	if m.mult <= 1 then return 1 end
	if not itemName or itemName == "" then return m.mult end
	return math.floor((1 + (m.mult - 1) * self:factorOf(itemName)) * 100 + 0.5) / 100
end

-- "x2", "x2.15"
function MutationSet.multText(self: MutationSet, key: string, itemName: string?): string
	local v = self:multFor(key, itemName)
	if v % 1 == 0 then return "x" .. string.format("%d", v) end
	return "x" .. (string.format("%.2f", v):gsub("0$", ""))
end

local function weld(part: BasePart, to: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = to
	w.Part1 = part
	w.Parent = part
end

local function decorPart(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
end

-- Dress a model as a mutation. Call it on a clone (it changes colours and materials for good).
-- lowEffects = true skips lights and particles (for low-end devices / many models at once).
function MutationSet.apply(self: MutationSet, model: Model, key: string, lowEffects: boolean?)
	local m = self._byKey[key]
	if not m or self._index[key] == 1 then return end
	local color = m.color or Color3.new(1, 1, 1)
	model:SetAttribute("Mutation", m.key)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "HumanoidRootPart" then continue end
			if m.tint then d.Color = d.Color:Lerp(color, m.tint) end
			if m.material and d.Material ~= Enum.Material.ForceField then d.Material = m.material end
			if m.material == Enum.Material.Glass then d.Reflectance = 0.15 end
		elseif d:IsA("SpecialMesh") and m.tint then
			d.VertexColor = Vector3.one:Lerp(Vector3.new(color.R, color.G, color.B), m.tint * 0.8)
		end
	end
	if m.glow or m.rainbow then -- Roblox draws at most 31 Highlights at once
		local hl = Instance.new("Highlight")
		hl.Name = "MutationGlow"
		hl.FillColor = color
		hl.OutlineColor = color
		hl.FillTransparency = 0.7
		hl.OutlineTransparency = 0.1
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		if m.rainbow then hl:SetAttribute("RollKitRainbow", true) end
		hl.Parent = model
	end
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		if m.halo then
			local h = Instance.new("Part")
			h.Name = "MutationHalo"
			h.Shape = Enum.PartType.Cylinder
			h.Size = Vector3.new(0.15, 1.8, 1.8)
			h.Material = Enum.Material.Neon
			h.Color = color
			decorPart(h)
			h.CFrame = head.CFrame * CFrame.new(0, head.Size.Y * 0.5 + 0.6, 0) * CFrame.Angles(0, 0, math.rad(90))
			weld(h, head)
			h.Parent = model
		end
		if m.horns then
			for _, side in { -1, 1 } do
				local h = Instance.new("WedgePart")
				h.Name = "MutationHorn"
				h.Size = Vector3.new(0.2, 0.7, 0.35)
				h.Color = Color3.fromRGB(40, 0, 0)
				decorPart(h)
				h.CFrame = head.CFrame
					* CFrame.new(side * head.Size.X * 0.35, head.Size.Y * 0.55, 0)
					* CFrame.Angles(0, 0, math.rad(-side * 20))
				weld(h, head)
				h.Parent = model
			end
		end
	end
	if lowEffects then return end
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not (root and root:IsA("BasePart")) then return end
	if m.glow then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 10
		light.Brightness = 2
		light.Parent = root
	end
	local function emit(p: Particle)
		local e = Instance.new("ParticleEmitter")
		e.Name = "MutationParticles"
		e.Texture = p.tex
		e.Rate = p.rate
		e.Lifetime = NumberRange.new(p.life * 0.7, p.life)
		e.Speed = NumberRange.new(p.speed * 0.5, p.speed)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, p.size), NumberSequenceKeypoint.new(1, 0) })
		e.Color = ColorSequence.new(color)
		e.LightEmission = 0.7
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		e.Parent = root
	end
	if m.sparkle then emit({ tex = SPARKLE, rate = 6, speed = 1, life = 1.2, size = 0.35 }) end
	local p = m.particles and PARTICLES[m.particles]
	if p then emit(p) end
end

-- Client: cycle the colour of a rainbow mutation's glow. Returns a stop function; it also stops by
-- itself when the model is destroyed, so nothing leaks.
function Mutations.startRainbow(model: Instance, secondsPerCycle: number?): () -> ()
	local glows: { Highlight } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Highlight") and d:GetAttribute("RollKitRainbow") then table.insert(glows, d) end
	end
	if #glows == 0 then return function() end end
	local period = secondsPerCycle or 4
	local heartbeat = RunService.Heartbeat:Connect(function()
		local c = Color3.fromHSV((os.clock() / period) % 1, 0.8, 1)
		for _, h in glows do
			h.FillColor = c
			h.OutlineColor = c
		end
	end)
	local destroying: RBXScriptConnection? = nil
	local function stop()
		heartbeat:Disconnect()
		if destroying then destroying:Disconnect() end
	end
	destroying = model.Destroying:Connect(stop)
	return stop
end

return Mutations
