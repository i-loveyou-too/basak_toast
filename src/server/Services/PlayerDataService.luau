--!nonstrict
-- 플레이어 데이터 로드/저장 (버전 관리, 저장 실패 대응). GDD 20장 기술 원칙.
-- Studio에서는 "Game Settings > Security > Enable Studio Access to API Services"가 꺼져 있으면
-- 저장소 접근이 실패하므로, 이번 세션은 저장하지 않는 모드로 계속 진행한다.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Equipment = require(ReplicatedStorage:WaitForChild("Shared").Config.Equipment)
local Loan = require(ReplicatedStorage:WaitForChild("Shared").Config.Loan)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local PlayerDataService = {}

local STORE_NAME = "BasakToast_PlayerData"
local SCHEMA_VERSION = 8
local AUTOSAVE_INTERVAL = 120
local RETRIES = 3
local IS_STUDIO = game:GetService("RunService"):IsStudio()

-- 기본 데이터: 중고 푸드트럭 150,000 = 시작 자금 30,000 + 대출 120,000 (GDD 14장)
local DEFAULT_DATA = {
	schema = SCHEMA_VERSION,
	cash = 30000,
	language = "ko",
	loan = {
		principal = Loan.Principal,
		repaid = 0,
		asset = "UsedSmallTruck",
	},
	stats = {
		served = 0,
		perfectToasts = 0,
		revenue = 0,
		tips = 0,
		ingredientsSpent = 0,
		wages = 0,
		fees = 0,
		netProfit = 0,
		shifts = 0,
		lastShift = {
			revenue = 0,
			tips = 0,
			ingredients = 0,
			refunds = 0,
			wages = 0,
			fees = 0,
			served = 0,
			wasted = 0,
			net = 0,
			openedAt = 0,
			closedAt = 0,
		},
	},
	unlocks = {
		menus = { BasakEgg = true, BasakHamCheese = true },
		eggMoldSlots = 1,
		equipment = {},
	},
	shop = { level = 0, selected = "Truck", furniture = {}, equipment = {} },
	staff = { nextId = 0, Truck = { workers = {}, bonusSlots = 0 }, Shop = { workers = {}, bonusSlots = 0 } },
	-- 첫 판매까지 안내하는 튜토리얼 (CoachService)
	cosmetics = { cash = {}, passes = {}, equipped = {} },
	tutorial = {
		done = false,
		skipped = false,
	},
}

local function deepCopy(t)
	local out = {}
	for k, v in t do
		out[k] = type(v) == "table" and deepCopy(v) or v
	end
	return out
end

-- 저장된 데이터에 빠진 키를 기본값으로 채운다
local function fillDefaults(data, defaults)
	for k, v in defaults do
		if data[k] == nil then
			data[k] = type(v) == "table" and deepCopy(v) or v
		elseif type(v) == "table" and type(data[k]) == "table" then
			fillDefaults(data[k], v)
		end
	end
	return data
end

-- 스키마 마이그레이션. 버전이 오를 때마다 단계를 추가한다.
local function migrate(data)
	data.schema = data.schema or 1
	local hadTutorial = type(data.tutorial) == "table"
	-- Earlier profiles could contain an unused loan placeholder.
	if not data.loan or (data.schema < 8 and (data.loan.repaid or 0) == 0) then
		data.loan = false
	end
	-- 스키마 2: 영업 정산 누적값은 다음 마감부터 0에서 시작한다.
	fillDefaults(data, DEFAULT_DATA)
	if data.schema < 3 then
		-- 스키마 3: 튜토리얼 상태. 이미 판매 경험이 있는 플레이어는 튜토리얼을 완료한 것으로 본다.
		if not hadTutorial and (data.stats.served or 0) > 0 then
			data.tutorial.done = true
		end
		data.schema = 3
	end
	if data.schema < 4 then
		data.schema = 4 -- 장비 해금 테이블은 fillDefaults에서 추가한다.
	end
	if data.schema < 5 then
		data.schema = 5 -- 고정 매장 기본값은 fillDefaults에서 추가한다.
	end
	if data.schema < 6 then
		data.schema = 6 -- 기존 매장·트럭에 빈 직원 명단을 추가한다.
	end
	if data.schema < 8 then data.schema = 8 end
	return data
end

local function withRetry(fn)
	local lastErr
	for attempt = 1, RETRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		task.wait(attempt * 1.5)
	end
	return false, lastErr
end

PlayerDataService.profiles = {}
PlayerDataService.defaults = DEFAULT_DATA
PlayerDataService.copy = deepCopy

function PlayerDataService:Init(S)
	self.S = S
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	self.store = ok and store or nil
	if not ok then
		warn("[PlayerData] DataStore를 열 수 없습니다:", store)
	end
	-- Studio 통합 플레이 테스트는 운영 저장소와 별도 키 공간을 사용한다.
	if IS_STUDIO and self.store then
		local studioOk, studioStore = pcall(function()
			return DataStoreService:GetDataStore(STORE_NAME .. "_Studio")
		end)
		self.store = studioOk and studioStore or nil
		if not studioOk then warn("[PlayerData] Studio 테스트 저장소를 열 수 없습니다:", studioStore) end
	end
end

function PlayerDataService:Start()
	local Net = require(ReplicatedStorage:WaitForChild("Shared").Constants.Net)
	Net.get("Language").OnServerEvent:Connect(function(player, language)
		if language ~= "ko" and language ~= "en" then return end
		local data = self:get(player)
		if not data then return end
		data.language = language
		self:markDirty(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self.S.PlotService:release(player)
		self:save(player, true)
		self.profiles[player] = nil
	end)
	game:BindToClose(function()
		local pending = 0
		local deadline = os.clock() + 25
		for player in self.profiles do
			pending += 1
			task.spawn(function()
				local refs = self.S.PlotService:getTruck(player)
				if refs then self.S.CustomerService:clearTruck(refs.id) end
				self.S.OrderService:clearOwner(player.UserId)
				self:save(player, true)
				pending -= 1
			end)
		end
		while pending > 0 and os.clock() < deadline do task.wait() end
	end)
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player in self.profiles do
				task.spawn(function()
					self:save(player)
				end)
			end
		end
	end)
end

local function loanRevision(data)
	return data and data.loan and data.loan.revision or nil
end

function PlayerDataService:load(player: Player)
	local key = (IS_STUDIO and "studio_player_" or "player_") .. player.UserId
	local data, canSave = nil, false
	if self.store then
		local ok, result = withRetry(function()
			return self.store:GetAsync(key)
		end)
		if ok then
			data = result or deepCopy(DEFAULT_DATA)
			canSave = true
		else
			warn("[PlayerData] 로드 실패:", player.Name, result)
		end
	end
	if not data then
		data = deepCopy(DEFAULT_DATA)
		if not game:GetService("RunService"):IsStudio() then data.loan = false end
		Feedback.notify(player, "notify.dataOffline", nil, "bad")
	end
	data = migrate(data)
	local profile = {
		data = data, canSave = canSave, key = key, dirty = false,
		savedLoanRevision = loanRevision(data),
		savedCosmeticRevision = data.cosmetics.revision,
	}
	self.profiles[player] = profile
	self:publish(player)
	return profile
end

function PlayerDataService:get(player: Player)
	local profile = self.profiles[player]
	return profile and profile.data
end

function PlayerDataService:markDirty(player: Player)
	local profile = self.profiles[player]
	if profile then
		profile.dirty = true
	end
	self:publish(player)
end

-- 클라이언트 표시용 속성 (읽기 전용 미러)
function PlayerDataService:publish(player: Player)
	local data = self:get(player)
	if not data then
		return
	end
	player:SetAttribute("Cash", data.cash)
	player:SetAttribute("Language", data.language or "ko")
	local loan = data.loan
	player:SetAttribute("LoanPrincipal", loan and loan.principal or 0)
	player:SetAttribute("LoanRemaining", loan and loan.principal - loan.repaid or 0)
	player:SetAttribute("LoanPaidOff", loan and loan.repaid >= loan.principal or false)
	local unlocked = {}
	for menuId, isUnlocked in data.unlocks.menus do
		if isUnlocked then table.insert(unlocked, menuId) end
	end
	table.sort(unlocked)
	player:SetAttribute("UnlockedMenus", table.concat(unlocked, ","))
	local equipment = player:GetAttribute("VenueType") == "Shop" and data.shop.equipment or data.unlocks.equipment
	for _, id in Equipment.Order do
		player:SetAttribute("Equipment" .. id, equipment[id] == true)
	end
	player:SetAttribute("TutorialDone", data.tutorial.done == true)
	if player:GetAttribute("CoachEnabled") == nil then
		player:SetAttribute("CoachEnabled", data.tutorial.done ~= true)
	end
end

function PlayerDataService:save(player: Player, final: boolean?)
	local profile = self.profiles[player]
	if not profile or not profile.canSave or not self.store then
		return false
	end
	if final then
		while profile.saving do task.wait() end
	elseif profile.saving then
		return false
	end
	profile.saving = true
	local snapshot = deepCopy(profile.data)
	snapshot.schema = SCHEMA_VERSION
	snapshot.savedAt = os.time()
	local revision = loanRevision(snapshot)
	local cosmeticRevision = snapshot.cosmetics.revision
	local conflicted = false
	local ok, err = withRetry(function()
		self.store:UpdateAsync(profile.key, function(stored)
			local storedRevision = loanRevision(stored)
			-- Reject a stale session. The snapshot revision also recognizes a retried write.
			conflicted = storedRevision ~= profile.savedLoanRevision and storedRevision ~= revision
			local previousCosmetics = stored and stored.cosmetics
			local storedCosmeticRevision = previousCosmetics and previousCosmetics.revision
			if storedCosmeticRevision ~= profile.savedCosmeticRevision and storedCosmeticRevision ~= cosmeticRevision then
				conflicted = true
			end
			if conflicted then return nil end
			-- Pass grants can arrive while an older server is still saving.
			local previous = previousCosmetics and previousCosmetics.passes
			if previous then
				for id, purchase in previous do
					snapshot.cosmetics.passes[id] = purchase
				end
			end
			return snapshot
		end)
	end)
	profile.saving = false
	if ok and not conflicted then
		profile.savedLoanRevision = revision
		profile.savedCosmeticRevision = cosmeticRevision
		profile.dirty = loanRevision(profile.data) ~= revision or profile.data.cosmetics.revision ~= cosmeticRevision
	elseif conflicted then
		warn("[PlayerData] 다른 세션의 데이터가 먼저 저장되었습니다:", player.Name)
	else
		warn("[PlayerData] 저장 실패:", player.Name, err)
	end
	return ok and not conflicted
end

return PlayerDataService
