-- Run in a fresh, unpublished Rojo build via Studio --task RunScript.
local server = game:GetService("ServerScriptService").Server
local shared = game:GetService("ReplicatedStorage").Shared
local World = require(shared.Config.World)
local Builder = require(server.World.WorldBuilder)
local Plot = require(server.Services.PlotService)
local Vehicles = require(server.Services.VehicleService)

local function equalCF(a, b)
	assert((a.Position - b.Position).Magnitude < 0.015 and a.RightVector:Dot(b.RightVector) > 0.999,
		string.format("CFrame mismatch: %s vs %s", a, b))
end

Builder.build()
Plot:Init({})
Vehicles:Init({ PlotService = Plot })
for _, vehicle in Vehicles.vehicles do
	assert(Vehicles:isClear(vehicle, vehicle.bay.cf), vehicle.bay.id .. " starts obstructed")
	assert(vehicle.model:GetAttribute("ParkingBayId") == vehicle.bay.id)
end

local vehicle = Vehicles.food.Park
local refs = vehicle.refs
local slot = refs.slots[1]
local original = vehicle.model:GetPivot()
local board = original:ToObjectSpace(refs.boardTop)
local queue = original:ToObjectSpace(refs.queue[1])
local slotCF = original:ToObjectSpace(slot.CFrame)
local shutter = original:ToObjectSpace(refs.shutterClosed.cf)
local moved = CFrame.new(46, 0, 30) * CFrame.Angles(0, 0.3, 0)
Vehicles:move(vehicle, moved)
equalCF(vehicle.model:GetPivot(), moved)
equalCF(refs.boardTop, moved * board)
equalCF(refs.queue[1], moved * queue)
equalCF(slot.CFrame, moved * slotCF)
equalCF(refs.shutterClosed.cf, moved * shutter)
assert(refs.slots[1] == slot, "moving replaces a cooking station")
Vehicles:assignBay(vehicle, nil)
assert(not Vehicles:isServiceParked(refs.id) and Vehicles.occupied.Park == nil)
Vehicles:move(vehicle, World.BayById.ParkEast.cf)
Vehicles:assignBay(vehicle, World.BayById.ParkEast)
assert(Vehicles:isServiceParked(refs.id) and Vehicles.occupied.ParkEast == vehicle)
assert(vehicle.model:GetAttribute("ServiceZoneId") == "Park")

local barrier = Instance.new("Part")
barrier.Anchored = true
barrier.Size = Vector3.new(1, 4, 14)
barrier.Position = Vector3.new(79, 2, 20)
barrier.Parent = workspace
assert(not Vehicles:isClear(vehicle, CFrame.new(79, 0, 20)), "target overlap missed")
assert(not Vehicles:isClear(vehicle, CFrame.new(96, 0, 20), CFrame.new(60, 0, 20)), "swept barrier missed")
barrier:Destroy()
print("[WORLD SMOKE] geometry, parking, collision and station transforms passed")
