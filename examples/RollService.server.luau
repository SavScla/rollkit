--!strict
-- Example: a server roll service for a "roll for items" game, using RollKit.
-- Put your items as Models in ReplicatedStorage.Items, each with a "Rarity" attribute
-- ("Common", "Rare", "Legendary" ...). Clients call ReplicatedStorage.Roll:InvokeServer().
--
-- Everything that matters happens here on the server: the client only asks to roll and shows the
-- result. Save `pity` and the player's items with your own DataStore code (e.g. ProfileStore).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RollKit = require(ReplicatedStorage.Packages.RollKit)

local COOLDOWN = 1.5 -- seconds between rolls per player
local LUCKY_EVERY = 10 -- every 10th roll gets x10 luck

local roller = RollKit.new({
	rarities = RollKit.Presets.RARITIES,
	items = ReplicatedStorage.Items:GetChildren(),
	pity = RollKit.Presets.PITY,
	chain = RollKit.Presets.CHAIN,
})
local mutations = RollKit.Mutations.new()

type Session = { pity: RollKit.PityState, rolls: number, lastRoll: number }
local sessions: { [Player]: Session } = {}

Players.PlayerAdded:Connect(function(player)
	-- load pity / rolls from your save here
	sessions[player] = { pity = {}, rolls = 0, lastRoll = 0 }
end)
Players.PlayerRemoving:Connect(function(player)
	-- save sessions[player].pity here
	sessions[player] = nil
end)

local remote = Instance.new("RemoteFunction")
remote.Name = "Roll"
remote.Parent = ReplicatedStorage

remote.OnServerInvoke = function(player: Player)
	local s = sessions[player]
	if not s then return nil end
	local now = os.clock()
	if now - s.lastRoll < COOLDOWN then return nil end -- rate limit: never trust the client's timing
	s.lastRoll = now
	s.rolls += 1

	local luck = (player:GetAttribute("Luck") :: number?) or 1 -- your own boosts (passes, potions ...)
	if s.rolls % LUCKY_EVERY == 0 then luck *= 10 end

	local result = roller:roll({ luck = luck, pity = s.pity })
	if not result then return nil end
	local mutation = mutations:roll(nil, result.luck)

	-- give the item here: add { name = result.item.Name, mutation = mutation.key } to the player's data

	-- send the client only what it needs to show the reveal
	return {
		item = result.item.Name,
		rarity = result.rarity,
		odds = RollKit.Format.odds(roller:oddsOf(result.item)),
		mutation = mutation.key,
		mutationOdds = RollKit.Format.odds(mutations:oddsOf(mutation.key)),
		clovers = #result.chain,
		pity = result.pityHit,
	}
end

-- On the client, show the same item with its mutation:
--   local model = ReplicatedStorage.Items[data.item]:Clone()
--   mutations:apply(model, data.mutation)
--   local stopRainbow = RollKit.Mutations.startRainbow(model)
