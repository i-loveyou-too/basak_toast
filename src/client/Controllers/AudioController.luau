--!nonstrict
-- 효과음/환경음 (GDD 19장). Config/Audio 에 ID가 채워진 소리만 재생한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Audio = require(Shared.Config.Audio)
local Net = require(Shared.Constants.Net)

local AudioController = {}

local cache = {}
local group: SoundGroup

local function getSound(name: string): Sound?
	local id = Audio.Sfx[name]
	if not id or id == "" then
		return nil
	end
	local s = cache[name]
	if not s then
		s = Instance.new("Sound")
		s.Name = name
		s.SoundId = id
		s.Volume = Audio.Volume[name] or Audio.Volume.Default
		s.SoundGroup = group
		s.Parent = SoundService
		cache[name] = s
	end
	return s
end

function AudioController.play(name: string)
	local s = getSound(name)
	if s then
		s.PlaybackSpeed = 0.95 + math.random() * 0.1 -- 같은 소리 반복 시 단조로움 완화
		s:Play()
	end
end

local function startAmbient()
	for name, id in Audio.Ambient do
		if id ~= "" then
			local s = Instance.new("Sound")
			s.Name = "Ambient_" .. name
			s.SoundId = id
			s.Looped = true
			s.Volume = name == "Music" and Audio.Volume.Music or Audio.Volume.Ambient
			s.SoundGroup = group
			s.Parent = SoundService
			s:Play()
		end
	end
end

function AudioController.init()
	group = Instance.new("SoundGroup")
	group.Name = "BasakSfx"
	group.Volume = 1
	group.Parent = SoundService
	Net.get("Fx").OnClientEvent:Connect(function(name)
		AudioController.play(name)
	end)
	startAmbient()
end

return AudioController
