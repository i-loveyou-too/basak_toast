--!nonstrict
-- 상황별 첫 이용 안내 (은행·직원·장비·영업장·매장·키오스크·배달·꾸미기·가구 배치).
-- 처음 해당 화면을 열 때 한 번만 작은 카드로 보여 주고, 본 기록은 서버에 저장한다(재접속해도 다시 뜨지 않음).
-- 카드는 화면 아래쪽에 떠서 열린 패널의 버튼을 가리지 않는다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local Theme = require(script.Parent.Theme)
local Kit = require(script.Parent.Kit)
local UIImage = require(script.Parent.UIImage)

local player = Players.LocalPlayer
local Tips = {}

Tips.Ids = { "bank", "staff", "equipment", "venue", "shop", "kiosk", "delivery", "cosmetics", "layout" }

local TITLE_ART = {
	bank = "mg_bank", staff = "lbl_staff", equipment = "lbl_equipment_shop", venue = "lbl_venue",
	delivery = "mg_delivery_order", cosmetics = "lbl_cosmetics_shop", layout = "lbl_decorate",
}
local refs = {}
local queue = {}
local current
local seenLocal = {}

local function T(key, args)
	return Localize.get(player:GetAttribute("Language") or "ko", key, args)
end

function Tips.seen(id: string): boolean
	if seenLocal[id] then return true end
	for seen in string.gmatch(player:GetAttribute("TipsSeen") or "", "[^,]+") do
		if seen == id then return true end
	end
	return false
end

local function present()
	if current or not refs.card then return end
	local id = table.remove(queue, 1)
	if not id then return end
	current = id
	UIImage.setText(refs.title, T("tip." .. id .. ".title"), TITLE_ART[id])
	refs.body.Text = T("tip." .. id .. ".body")
	refs.ok.Text = T("tip.ok")
	refs.holder.Visible = true
	Kit.open(refs.holder, refs.card)
end

function Tips.show(id: string)
	if player:GetAttribute("TutorialDone") == nil then return end -- 데이터 로드 전
	if Tips.seen(id) or current == id or table.find(queue, id) then return end
	table.insert(queue, id)
	present()
end

function Tips.mount(gui: ScreenGui, mobile: boolean)
	local holder = Instance.new("Frame")
	holder.Name = "FirstUseTip"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = UDim2.new(0.5, 0, 1, mobile and -8 or -24)
	holder.Size = UDim2.new(1, -24, 0, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.Visible = false
	holder.ZIndex = Theme.Z.Tip
	holder.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(520, 400)
	limit.Parent = holder

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = Theme.Color.SurfaceAlt
	card.ZIndex = Theme.Z.Tip
	card.Parent = holder
	Kit.corner(card, Theme.Radius.XLarge)
	Kit.stroke(card, 0.2, Theme.Color.PrimaryDeep, Theme.Stroke.Thick)
	Kit.pad(card, mobile and 12 or 18, mobile and 10 or 14)
	Kit.list(card, Enum.FillDirection.Vertical, mobile and 4 or 8)

	local title = Kit.label(card, { name = "Title", size = Theme.text(Theme.Text.Title, mobile), color = Theme.Color.TextStrong, order = 1 })
	title.ZIndex = Theme.Z.Tip
	local body = Kit.label(card, { name = "Body", font = Theme.Font.Body, size = Theme.text(Theme.Text.Body, mobile),
		color = Theme.Color.Text, wrap = true, width = UDim.new(1, 0), order = 2 })
	body.ZIndex = Theme.Z.Tip
	local ok = Kit.button(card, { name = "Ok", variant = "primary", size = UDim2.fromOffset(160, Theme.Touch.Min), order = 3,
		radius = Theme.Radius.Pill })
	ok.ZIndex = Theme.Z.Tip

	ok.Activated:Connect(function()
		local id = current
		if not id then return end
		seenLocal[id] = true
		Net.get("Tutorial"):FireServer("seen", id)
		Kit.close(holder, card, function()
			current = nil
			present()
		end)
	end)
	refs.holder, refs.card, refs.title, refs.body, refs.ok = holder, card, title, body, ok
	player:GetAttributeChangedSignal("Language"):Connect(function()
		if current then
			UIImage.setText(title, T("tip." .. current .. ".title"), TITLE_ART[current])
			body.Text = T("tip." .. current .. ".body")
			ok.Text = T("tip.ok")
		end
	end)
	present()
end

-- 튜토리얼 다시 하기: 이 기기에서 본 기록도 지운다(서버 기록은 CoachService가 지운다)
function Tips.reset()
	table.clear(seenLocal)
end

return Tips
