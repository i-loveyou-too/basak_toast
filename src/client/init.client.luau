--!nonstrict
-- BASAK TOAST 클라이언트 진입점: UI, 입력, 카메라, 시각/청각 효과만 담당한다.

local Controllers = script.Controllers
require(Controllers.AssetMeshController).init()

local HUD = require(script.UI.HUD)
local CameraController = require(Controllers.CameraController)
local ViewModelController = require(Controllers.ViewModelController)
local InteractionController = require(Controllers.InteractionController)
local AudioController = require(Controllers.AudioController)
local EffectsController = require(Controllers.EffectsController)
local CookGaugeController = require(Controllers.CookGaugeController)
local CustomerBubbleController = require(Controllers.CustomerBubbleController)

HUD.init()
CameraController.init(HUD.pointerOverUI)
ViewModelController.init()
AudioController.init()
EffectsController.init()
CookGaugeController.init()
CustomerBubbleController.init()
InteractionController.init({
	HUD = HUD,
	ViewModel = ViewModelController,
	Audio = AudioController,
})
