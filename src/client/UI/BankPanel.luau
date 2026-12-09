--!nonstrict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Loan = require(Shared.Config.Loan)
local Economy = require(Shared.Config.Economy)
local Palette = require(Shared.Config.Palette)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local Theme = require(script.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Tips = require(script.Parent.Tips)
local UIImage = require(script.Parent.UIImage)

local player = Players.LocalPlayer
local BankPanel = {}

function BankPanel.mount(parent)
	local remote = Net.get("Bank")
	local function T(key, args)
		return Localize.get(player:GetAttribute("Language") or "ko", "bank." .. key, args)
	end

	local overlay = Instance.new("Frame")
	overlay.Name = "BankPanel"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Theme.Color.Overlay
	overlay.BackgroundTransparency = 0.45
	overlay.Active = true
	overlay.Visible = false
	overlay.ZIndex = 30
	overlay.Parent = parent

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.new(0.94, 0, 0, 277)
	card.BackgroundColor3 = Palette.CreamLight
	card.Parent = overlay
	Kit.corner(card, Theme.Radius.XLarge)
	Kit.stroke(card, 0.6)
	Instance.new("UISizeConstraint", card).MaxSize = Vector2.new(390, 277)

	local function control(class, y, height, size)
		local gui = Instance.new(class)
		gui.Position = UDim2.fromOffset(16, y)
		gui.Size = UDim2.new(1, -32, 0, height)
		gui.Font = Enum.Font.GothamMedium
		gui.TextColor3 = Palette.BrownDeep
		gui.TextSize = size
		gui.Text = ""
		gui.BackgroundTransparency = class == "TextLabel" and 1 or 0
		gui.Parent = card
		if class ~= "TextLabel" then Kit.corner(gui, Theme.Radius.Medium) end
		return gui
	end

	local title = control("TextLabel", 12, 30, 22)
	title.Font = Enum.Font.FredokaOne
	local bankIcon = UIImage.new(title, "icon_bank", { position = UDim2.fromOffset(4, 4), size = UDim2.fromOffset(22, 22) })
	local balance = control("TextLabel", 47, 28, 18)
	local progress = control("TextLabel", 78, 20, 14)
	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(16, 104)
	track.Size = UDim2.new(1, -32, 0, 8)
	track.BackgroundColor3 = Palette.CreamShade
	track.ClipsDescendants = true
	track.Parent = card
	Instance.new("UICorner", track)
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Theme.Color.Success
	fill.BorderSizePixel = 0
	fill.Parent = track

	local amount = control("TextBox", 124, 44, 16)
	amount.BackgroundColor3 = Palette.MilkCream
	amount.ClearTextOnFocus = false
	amount.Size = UDim2.new(0.7, -20, 0, 44)
	amount.ShowNativeInput = true
	local max = control("TextButton", 124, 44, 14)
	max.Position = UDim2.new(0.7, 4, 0, 124)
	max.Size = UDim2.new(0.3, -20, 0, 44)
	max.BackgroundColor3 = Palette.CreamShade

	local status = control("TextLabel", 171, 48, 14)
	status.TextWrapped = true
	local close = control("TextButton", 222, 44, 15)
	close.Size = UDim2.new(0.5, -20, 0, 44)
	close.BackgroundColor3 = Palette.CreamShade
	local pay = control("TextButton", 222, 44, 15)
	pay.Position = UDim2.new(0.5, 4, 0, 222)
	pay.Size = close.Size
	pay.BackgroundColor3 = Palette.ButterYellow
	Kit.style(max, "secondary")
	Kit.style(close, "secondary")
	Kit.style(pay, "primary")
	Kit.stroke(amount, 0.7)

	local principal, repaid = 0, 0
	local pending = false
	local function show(result)
		local active = principal > repaid
		local fraction = principal > 0 and repaid / principal or 0
		local paid = result == "paidOff"
		if bankIcon then bankIcon.Visible = not paid end
		UIImage.setText(title, T(paid and "celebrate" or "title"), paid and "fx_loan_paid" or "mg_bank")
		balance.Text = principal > 0 and T("remaining", { amount = Localize.money(principal - repaid) }) or T("none")
		progress.Text = T("progress", { percent = math.floor(fraction * 100) })
		progress.Visible = principal > 0
		track.Visible = progress.Visible
		Kit.tween(fill, Theme.Motion.Fill, { Size = UDim2.fromScale(fraction, 1) })
		amount.PlaceholderText = T("amount")
		max.Text = T("max")
		UIImage.setText(pay, T("pay"), "mg_repay")
		UIImage.setText(close, T("close"), "lbl_back")
		amount.Visible, max.Visible, pay.Visible = active, active, active
		if result == "open" then
			status.Text = active and T("terms") or ""
		elseif result == "paidOff" then
			local lang = player:GetAttribute("Language") or "ko"
			status.Text = T("reward", {
				title = Localize.get(lang, Loan.Reward.TitleKey),
				cosmetic = Localize.get(lang, Loan.Reward.CosmeticKey),
			})
		else
			status.Text = T(result, { reserve = Localize.money(Economy.OperatingReserve) })
		end
	end

	close.Activated:Connect(function() Kit.close(overlay, card) end)
	max.Activated:Connect(function()
		-- 재료를 살 최소 영업 자금은 남긴다 (서버도 같은 규칙으로 검증)
		local spendable = math.max(0, (player:GetAttribute("Cash") or 0) - Economy.OperatingReserve)
		amount.Text = tostring(math.min(principal - repaid, spendable))
	end)
	pay.Activated:Connect(function()
		if pending or principal <= repaid then return end
		local value = tonumber(amount.Text)
		if not amount.Text:match("^%d+$") or not value or value < 1 or value > principal - repaid then
			show("invalidAmount")
			return
		end
		pending = true
		remote:FireServer(value, repaid)
	end)

	remote.OnClientEvent:Connect(function(result, original, paid)
		principal, repaid = original, paid
		pending = false
		if result == "repaid" or result == "paidOff" or result == "open" then amount.Text = "" end
		if (result == "open" or result == "paidOff") and not overlay.Visible then
			Kit.open(overlay, card)
			Tips.show("bank")
		end
		show(result)
		if result == "paidOff" or result == "repaid" then Kit.pop(card, 1.04)
		elseif result ~= "open" then Kit.shake(card) end
	end)

	return overlay
end

return BankPanel
