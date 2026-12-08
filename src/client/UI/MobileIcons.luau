--!nonstrict
-- Native outlines stay monochrome without uploaded image assets or emoji fonts.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)

local function shape(parent, x, y, width, height)
	local frame = Instance.new("Frame")
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Palette.ToastBrown
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(x, y)
	frame.Size = UDim2.fromOffset(width, height)
	frame.Parent = parent
	return frame
end

local function outline(parent, x, y, width, height, radius)
	local frame = shape(parent, x, y, width, height)
	frame.BackgroundTransparency = 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = Palette.ToastBrown
	stroke.Thickness = 1.6
	stroke.Parent = frame
end

local function path(parent, points)
	for i = 2, #points - 2, 2 do
		local x, y, nextX, nextY = points[i - 1], points[i], points[i + 1], points[i + 2]
		local dx, dy = nextX - x, nextY - y
		local line = shape(parent, x + dx / 2, y + dy / 2, Vector2.new(dx, dy).Magnitude + 1, 1.7)
		line.Rotation = math.deg(math.atan2(dy, dx))
	end
end

local icons = {
	StudioDevToggle = function(p)
		path(p, { 6, 5, 1, 10, 6, 15 })
		path(p, { 14, 5, 19, 10, 14, 15 })
		path(p, { 12, 3, 8, 17 })
	end,
	RecipeBookButton = function(p)
		path(p, { 10, 5, 6, 3, 1, 4, 1, 17, 6, 16, 10, 18, 14, 16, 19, 17, 19, 4, 14, 3, 10, 5, 10, 18 })
	end,
	CameraSettingsButton = function(p)
		path(p, { 1, 6, 5, 6, 7, 3, 13, 3, 15, 6, 19, 6, 19, 18, 1, 18, 1, 6 })
		outline(p, 10, 11.5, 6, 6, 3)
	end,
	EquipmentShop = function(p)
		path(p, { 0, 3, 3, 3, 6, 14, 16, 14 })
		path(p, { 4, 6, 20, 6, 18, 11, 5.5, 11 })
		outline(p, 7, 18, 2, 2, 1)
		outline(p, 16, 18, 2, 2, 1)
	end,
	VenueManagement = function(p)
		path(p, { 3, 10, 3, 18, 17, 18, 17, 10 })
		path(p, { 1, 8, 4, 3, 16, 3, 19, 8, 17, 11, 14, 9, 10, 11, 6, 9, 3, 11, 1, 8 })
		path(p, { 8, 18, 8, 14, 12, 14, 12, 18 })
	end,
	HelpButton = function(p)
		outline(p, 10, 10, 16, 16, 8)
		path(p, { 7, 7, 9, 5.5, 12, 5.5, 13, 8, 10, 10.5, 10, 12 })
		shape(p, 10, 14.5, 2, 2)
	end,
	Exit = function(p)
		path(p, { 12, 3, 2, 3, 2, 17, 12, 17 })
		path(p, { 8, 10, 19, 10 })
		path(p, { 15, 6, 19, 10, 15, 14 })
	end,
}

return function(button)
	local canvas = Instance.new("Frame")
	canvas.Name = "Icon"
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	canvas.Size = UDim2.fromOffset(20, 20)
	canvas.BackgroundTransparency = 1
	canvas.Parent = button
	icons[button.Name](canvas)
end
