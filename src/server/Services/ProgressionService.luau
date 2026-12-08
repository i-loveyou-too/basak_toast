--!nonstrict
-- 플레이어 레벨·경험치·평판·기능 해금 (설정: Shared/Config/Progression)
-- 판매가 끝날 때 OrderService가 award를 부르고, 레벨이 오르면 보상(축하금·메뉴·기능)을 지급한다.
-- 클라이언트에는 속성(Level, LevelXp, LevelXpNext, Reputation)으로만 보여 준다.
-- 사장님 활동 시각도 여기서 관리한다: 오래 자리를 비우면 손님이 덜 오고 직원 급여 자동 연장이 멈춘다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.Config.Progression)
local Menu = require(Shared.Recipes.Menu)
local Net = require(Shared.Constants.Net)
local Localize = require(Shared.Localization.Localize)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local ProgressionService = {}
ProgressionService.lastActive = {}

function ProgressionService:Init(S)
	self.S = S
end

function ProgressionService:Start()
	Players.PlayerRemoving:Connect(function(player)
		self.lastActive[player] = nil
	end)
	-- 걷기만 해도 활동으로 본다 (주방 밖에서 매장을 둘러보는 사장님)
	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then self:touch(player) end
			end
		end
	end)
end

----------------------------------------------------------------------------- 활동

function ProgressionService:touch(player: Player)
	self.lastActive[player] = os.clock()
	if player.GetAttribute and player:GetAttribute("OwnerAway") == true then player:SetAttribute("OwnerAway", false) end
end

function ProgressionService:isIdle(player: Player): boolean
	local last = self.lastActive[player]
	if not last then
		self.lastActive[player] = os.clock()
		return false
	end
	local idle = os.clock() - last > Progression.Idle.Seconds
	if idle and player.GetAttribute and player:GetAttribute("OwnerAway") ~= true then player:SetAttribute("OwnerAway", true) end
	return idle
end

----------------------------------------------------------------------------- 레벨

function ProgressionService.migrate(data)
	-- 기존 저장 데이터: 누적 판매량으로 경험치를 추정해 이미 즐긴 기능이 잠기지 않게 한다.
	if type(data.progress) ~= "table" then
		local served = data.stats and data.stats.served or 0
		data.progress = {
			xp = served * Progression.MigrationXpPerServed,
			reputation = Progression.Reputation.Start,
		}
	end
	data.progress.xp = math.max(0, math.floor(tonumber(data.progress.xp) or 0))
	data.progress.reputation = math.clamp(tonumber(data.progress.reputation) or Progression.Reputation.Start, 1, 5)
	local level = Progression.levelFromXp(data.progress.xp)
	if data.unlocks and data.unlocks.menus then Menu.applyLevelUnlocks(level, data.unlocks.menus) end
	return data
end

function ProgressionService:level(player: Player): number
	local data = self.S.PlayerDataService:get(player)
	if not data or not data.progress then return 1 end
	return (Progression.levelFromXp(data.progress.xp))
end

function ProgressionService:hasFeature(player: Player, feature: string): boolean
	return Progression.hasFeature(self:level(player), feature)
end

-- 잠긴 기능이면 "locked" 결과 문구를 돌려준다 (서버 구매 검증에서 사용)
function ProgressionService:lockReason(player: Player, feature: string): string?
	if self:hasFeature(player, feature) then return nil end
	return "locked"
end

function ProgressionService:publish(player: Player)
	local data = self.S.PlayerDataService:get(player)
	if not data or not data.progress or not player.SetAttribute then return end
	local level, xp, nextXp = Progression.levelFromXp(data.progress.xp)
	player:SetAttribute("Level", level)
	player:SetAttribute("LevelXp", xp)
	player:SetAttribute("LevelXpNext", nextXp or 0)
	player:SetAttribute("Reputation", math.floor(data.progress.reputation * 10 + 0.5) / 10)
end

-- 판매 정산 결과로 경험치·평판을 반영한다. 반환: 얻은 경험치, 새로 오른 레벨 목록
function ProgressionService:award(player: Player, result, menuId: string)
	local data = self.S.PlayerDataService:get(player)
	if not data or not result then return 0, {} end
	ProgressionService.migrate(data)
	local menu = Menu.Items[menuId]
	local gained = Progression.saleXp(result.quality, result.accuracy, menu and menu.layers)
	local before = Progression.levelFromXp(data.progress.xp)
	data.progress.xp += gained
	data.progress.reputation = Progression.nextReputation(data.progress.reputation, result.stars)
	local after = Progression.levelFromXp(data.progress.xp)
	local levels = {}
	local language = player.GetAttribute and player:GetAttribute("Language") or "ko"
	for level = before + 1, after do
		table.insert(levels, level)
		local reward = Progression.Rewards[level] or {}
		if reward.cash and reward.cash > 0 then data.cash += reward.cash end
		local menus = {}
		for _, id in Menu.applyLevelUnlocks(level, data.unlocks.menus) do
			table.insert(menus, id)
		end
		if Net and Net.get then
			Net.get("Progress"):FireClient(player, "levelUp", {
				level = level,
				cash = reward.cash or 0,
				menus = menus,
				feature = reward.feature,
			})
		end
		for _, id in menus do
			Feedback.notify(player, "notify.menuUnlocked", { menu = Localize.get(language, Menu.Items[id].nameKey) }, "good")
		end
	end
	-- 튜토리얼 뒤 연습 판매가 끝나면 코치를 자동으로 끈다(도움말 버튼으로 다시 켤 수 있음).
	local tutorial = data.tutorial
	if tutorial and tutorial.done and tutorial.coachAuto then
		tutorial.practice = (tutorial.practice or 0) + 1
		if tutorial.practice >= Progression.CoachPracticeSales then
			tutorial.coachAuto = false
			if player.SetAttribute and player:GetAttribute("VenueType") ~= "Shop" then
				player:SetAttribute("CoachEnabled", false)
				Feedback.notify(player, "coach.practiceDone", nil, "good")
			end
		end
	end
	self.S.PlayerDataService:markDirty(player)
	self:publish(player)
	return gained, levels
end

return ProgressionService
