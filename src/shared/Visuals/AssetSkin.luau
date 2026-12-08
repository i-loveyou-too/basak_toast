--!nonstrict
-- The server owns interaction and physics. Each skin carries a bottom-center
-- pivot and references to the old render parts, which remain authoritative.
local CollectionService = game:GetService("CollectionService")
local Shapes = require(script.Parent.Shapes)
local Registry = require(script.Parent.AssetRegistry)

local Skin = {}
Skin.Tag = "BasakAssetSkin"

function Skin.attach(parent, id, cf, size, fallback, options)
	assert(Registry[id], "Unknown Basak visual asset: " .. id)
	options = options or {}
	local anchor = Instance.new("Part")
	anchor.Name = options.name or id
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.CastShadow = false
	anchor.Massless = true
	anchor.Transparency = 1
	anchor.Size = size
	anchor.CFrame = cf
	anchor:SetAttribute("AssetId", id)
	anchor:SetAttribute("AlwaysHidden", true)
	anchor:SetAttribute("KeepColor", true)
	anchor:SetAttribute("NoShadow", options.noShadow)
	anchor:SetAttribute("States", options.states)
	anchor:SetAttribute("MatchAlpha", options.matchAlpha)
	anchor:SetAttribute("MatchTint", options.matchTint)
	anchor:SetAttribute("CosmeticSlot", options.cosmeticSlot)
	if options.follow then
		anchor:SetAttribute("FollowOffset", options.follow.CFrame:ToObjectSpace(cf))
		local follow = Instance.new("ObjectValue")
		follow.Name = "FollowVisual"
		follow.Value = options.follow
		follow.Parent = anchor
	end

	for index, object in fallback do
		Shapes.forEachPart(object, function(part)
			if not part:GetAttribute("AlwaysHidden") then
				local ref = Instance.new("ObjectValue")
				ref.Name = index == 1 and "PrimaryVisual" or "FallbackVisual"
				ref.Value = part
				ref.Parent = anchor
			end
		end)
	end
	CollectionService:AddTag(anchor, Skin.Tag)
	anchor.Parent = parent
	return anchor
end

function Skin.named(parent, names)
	local result = {}
	for _, child in parent:GetChildren() do
		if table.find(names, child.Name) then table.insert(result, child) end
	end
	return result
end

return Skin
