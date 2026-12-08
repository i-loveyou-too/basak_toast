--!nonstrict
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Marketplace = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Config.Cosmetics)
local Net = require(Shared.Constants.Net)
local Appearance = require(Shared.Visuals.CosmeticVisuals)
local Config = require(script.Parent.Parent.Config.CosmeticPasses)

local Service = {}

local function studioEnabled()
	return RunService:IsStudio() and not game:GetAttribute("LiveServer")
end

local function studioGrant(state, id)
	local item = Catalog.items[id]
	local history = item.cash and state.cash or state.passes
	if history[id] then return end
	history[id] = { at = os.time(), mock = true }
	state.revision = HttpService:GenerateGUID(false)
end

function Service:studioAction(player, action, id)
	if not studioEnabled() then return false end
	local session = self.sessions[player]
	local data = self.S.PlayerDataService:get(player)
	if not session or not data then return false end
	local state = data.cosmetics
	if action == "mockRobux" then
		session.mockRobux = true
	elseif action == "mockItem" and session.mockRobux and Catalog.items[id] and not Catalog.items[id].cash then
		studioGrant(state, id)
	elseif action == "unlockStaffSlot" then
		studioGrant(state, "StaffSlot")
	elseif action == "unlockCosmetics" then
		for _, id in Catalog.order do
			if Catalog.items[id].slot then studioGrant(state, id) end
		end
	elseif action == "resetCosmetics" then
		local equipped = state.equipped
		data.cosmetics = { cash = {}, passes = {}, equipped = {}, revision = HttpService:GenerateGUID(false) }
		for slot in equipped do self:apply(player, slot, nil) end
	else
		return false
	end
	if action ~= "mockRobux" then
		if self.S.PlayerDataService.profiles[player].canSave then self:save(player) end
		local refs = self.S.PlotService:getTruck(player)
		if refs then self.S.StaffService:publish(player, refs) end
	end
	self:publish(player)
	return true
end

function Service:Init(services)
	self.S = services
	self.passIds, self.itemsByPass = {}, {}
	self.sessions = {}
	if RunService:IsStudio() then return end

	local counts = {}
	for id, pass in Config do
		local item = Catalog.items[id]
		if item and not item.cash and type(pass) == "number" and pass > 0 and pass < math.huge and pass % 1 == 0 then
			self.passIds[id] = pass
			counts[pass] = (counts[pass] or 0) + 1
		end
	end
	for id, pass in self.passIds do
		if counts[pass] == 1 then
			self.itemsByPass[pass] = id
		else
			self.passIds[id] = nil
			warn("[Cosmetics] Duplicate pass ID:", pass, id)
		end
	end
end

function Service:Start()
	local remote = Net.get("Cosmetics")
	remote.OnServerEvent:Connect(function(player, action, id)
		local session = self.sessions[player]
		if not session or os.clock() < session.nextRequest then return end
		session.nextRequest = os.clock() + 0.2
		if action == "view" then
			self:publish(player)
			self:refreshPasses(player)
		elseif type(id) == "string" and Catalog.items[id] then
			self:publish(player, self:manage(player, session, action, id))
		end
	end)
	Marketplace.PromptGamePassPurchaseFinished:Connect(function(player, pass, purchased)
		local session = self.sessions[player]
		local id = self.itemsByPass[pass]
		if not session or not id then return end
		if session.prompt == pass then session.prompt = nil end
		if purchased then
			-- Trial access can also fire this event. Only permanent ownership grants an item.
			local owned = self:verifyPass(player, session, id)
			self:publish(player, owned and "purchased" or "verify")
		else
			self:publish(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		self.sessions[player] = nil
	end)
end

function Service:publish(player, result)
	local data = self.S.PlayerDataService:get(player)
	local session = self.sessions[player]
	if data and session and player.Parent == Players then
		Net.get("Cosmetics"):FireClient(player, data.cosmetics, self.passIds, session.prompt ~= nil, result, studioEnabled() and session.mockRobux == true)
	end
end

function Service:save(player)
	local profiles = self.S.PlayerDataService
	profiles:markDirty(player)
	local session = self.sessions[player]
	if not session then return end
	session.saveRequested = true
	if session.saving then return end
	session.saving = true
	task.defer(function()
		while session.saveRequested and self.sessions[player] == session and player.Parent == Players do
			session.saveRequested = false
			if not profiles:save(player, true) then self:publish(player, "savePending") end
		end
		session.saving = false
	end)
end

function Service:verifyPass(player, session, id)
	local data = self.S.PlayerDataService:get(player)
	if RunService:IsStudio() or not data or not self.passIds[id] then return nil end
	if data.cosmetics.passes[id] then return true end
	local ok, ownership = pcall(function()
		return Marketplace:GetPassOwnershipAsync(player, self.passIds[id])
	end)
	if not ok or self.sessions[player] ~= session or player.Parent ~= Players
		or self.S.PlayerDataService:get(player) ~= data then return nil end
	if type(ownership) ~= "table" then return nil end
	if ownership.Owned ~= true then return false end
	if not data.cosmetics.passes[id] then
		data.cosmetics.passes[id] = { at = os.time(), passId = self.passIds[id] }
		self:save(player)
		if id == "StaffSlot" then
			local refs = self.S.PlotService:getTruck(player)
			if refs then self.S.StaffService:publish(player, refs) end
		end
		self:publish(player)
	end
	return true
end

function Service:refreshPasses(player)
	local session = self.sessions[player]
	if not session or session.refreshing or os.clock() < session.nextRefresh then return end
	session.refreshing = true
	session.nextRefresh = os.clock() + 10
	task.spawn(function()
		for id in self.passIds do
			if self.sessions[player] ~= session then break end
			self:verifyPass(player, session, id)
		end
		session.refreshing = false
	end)
end

function Service:load(player)
	self.sessions[player] = { nextRequest = 0, nextRefresh = 0 }
	local function apply(character)
		Appearance.apron(character, self:equipped(player, "Apron"))
	end
	local function watchCharacter(character)
		task.spawn(function()
			local humanoid = character:WaitForChild("Humanoid", 5)
			if not humanoid then return end
			local torsoName = humanoid.RigType == Enum.HumanoidRigType.R6 and "Torso" or "UpperTorso"
			local torso = character:WaitForChild(torsoName, 5)
			if torso and player.Character == character then apply(character) end
		end)
	end
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then watchCharacter(player.Character) end
	self:publish(player)
	self:refreshPasses(player)
end

function Service:equipped(player, slot)
	local data = self.S.PlayerDataService:get(player)
	return data and data.cosmetics.equipped[slot]
end

function Service:apply(player, slot, id)
	local shop = self.S.PlotService:getShopPlot(player)
	local truck = self.S.PlotService.assignments[player]
	if slot == "Truck" and truck then
		Appearance.truck(truck.model, truck.origin, id)
	elseif slot == "Apron" and player.Character then
		Appearance.apron(player.Character, id)
	elseif slot == "Furniture" and shop then
		shop.cosmeticFurniture = id
		for _, entry in shop.furnitureModels do
			if entry.theme then Appearance.furniture(entry.model, entry.theme, id) end
		end
	elseif slot == "Uniform" then
		for _, shift in self.S.StaffService.shifts do
			if shift.owner == player then
				for _, worker in shift.workers do Appearance.uniform(worker.model, id) end
			end
		end
	end
end

function Service:manage(player, session, action, id)
	local profiles = self.S.PlayerDataService
	local profile = profiles.profiles[player]
	if not profile then return end
	local state = profile.data.cosmetics
	local item = Catalog.items[id]
	local owned = state.cash[id] or state.passes[id]
	if action == "equip" or action == "unequip" then
		if not item.slot or not owned then return "unowned" end
		if action == "unequip" and state.equipped[item.slot] ~= id then return end
		local equipped = action == "equip" and id or nil
		if state.equipped[item.slot] == equipped then return end
		state.equipped[item.slot] = equipped
		state.revision = HttpService:GenerateGUID(false)
		self:save(player)
		self:apply(player, item.slot, equipped)
	elseif action == "buy" then
		if owned then return "owned" end
		if RunService:IsStudio() and not item.cash then
			if not studioEnabled() or not session.mockRobux then return "disabled" end
			self:studioAction(player, "mockItem", id)
			return "purchased"
		end
		if not profile.canSave then return "offline" end
		if item.cash then
			if not self.S.EconomyService:spend(player, item.cash, "cosmetic") then return "noCash" end
			state.cash[id] = { at = os.time(), price = item.cash }
			state.revision = HttpService:GenerateGUID(false)
			self:save(player)
			return "purchased"
		end
		local pass = self.passIds[id]
		if not pass then return "disabled" end
		if session.prompt then return "pending" end
		session.prompt = pass
		local verified = self:verifyPass(player, session, id)
		if self.sessions[player] ~= session then return end
		if verified == false then
			local ok = pcall(Marketplace.PromptGamePassPurchase, Marketplace, player, pass)
			if ok then return end
		end
		session.prompt = nil
		return verified and "owned" or "verify"
	end
end

return Service
