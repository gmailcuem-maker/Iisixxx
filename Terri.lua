--[[
    Terrible Onyx - LocalScript (client code) for your game
    Place in: StarterPlayer > StarterPlayerScripts  (LocalScript)
    Executor-only APIs are disabled (metatable hooks, HttpGet, setclipboard, gethui).
    Silent Aim: script cannot hook mouse.Hit directly, so it writes the target position to
    _G.HubSilentAimPos for your game's own gun script to read and use.
]]
do
	-- Only UserIds in the list can use the hub. For Studio testing: ALLOW_ALL = true.
	local ALLOW_ALL = true
	local ALLOWED_USER_IDS = { 1234567890 } -- replace with your UserId
	local lp = game:GetService("Players").LocalPlayer
	if not (ALLOW_ALL or table.find(ALLOWED_USER_IDS, lp.UserId)) then return end
end

local Hub = {
	env = (typeof(getgenv) == "function" and getgenv()) or _G,
	conns = {},
	npcEspTimer = 0,
	antiHitTimer = 0,
	espUpdateTimer = 0,
	hazardTimer = 0,
	antiVoidCd = 0,
	cfJumpCd = 0,
	bhopCd = 0,
	wallTpCd = 0,
	fpsFrames = 0,
	fpsAccum = 0,
	fpsVal = 60,
	Lighting = game:GetService("Lighting"),
	TeleportService = game:GetService("TeleportService"),
	HttpService = game:GetService("HttpService"),
	Stats = game:GetService("Stats"),
	fullbright = false,
	noFog = false,
	origLighting = nil,
	fovVal = 70,
	origGravity = workspace.Gravity,
	gravityVal = math.floor(workspace.Gravity + 0.5),
	muteOn = false,
	savedVols = {},
	darkTheme = false,
	espLineEnabled = false,
	lineOriginMode = 1, -- 1=Bottom, 2=Center, 3=Top
	tracerGui = nil,
	waypoints = {},
	antiSitEnabled = false,
	maxZoomUnlocked = false,
	origMaxZoom = nil,
	origMinZoom = nil,
	origCamMode = nil,
	fovLocked = false,
	camViewMode = 0, -- 0=default, 1=first-person, 3=third-person
	camZoomDist = 14,
	camYawOffset = 0,
	uiScaleVal = 2,
	draggingScale = false,
}
if Hub.env.UniV7_Cleanup then
	pcall(Hub.env.UniV7_Cleanup)
end
function Hub.track(c)
	if c then table.insert(Hub.conns, c) end
	return c
end

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local VirtualUser = game:GetService("VirtualUser")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local mouse = player:GetMouse()

local CFG = {
	flySpeed = 50, flyStep = 50, minSpeed = 0,
	orbitRadius = 10, orbitSpeed = 50, orbitCamDist = 14, orbitCamH = 4,
	freecamMult = 0.65, hoverOffset = 3,
	boostSpeed = 30, boostStep = 10,
	jumpBoost = 35, jumpStep = 10,
	antiVoidDist = 30, antiHitBox = 15,
	touchX = 0.0135, touchY = 0.0115, mouseX = 0.0115, mouseY = 0.0095,
	fovBoost = 20, maxFov = 115, fovLerp = 12,
	maxAimDist = 50,
}

local T = {
	panelBg = Color3.fromRGB(245, 250, 255), headerBg = Color3.fromRGB(214, 235, 255),
	pillBg = Color3.fromRGB(255, 255, 255), btnIce = Color3.fromRGB(232, 244, 255),
	btnSky = Color3.fromRGB(199, 227, 255), btnSkyDeep = Color3.fromRGB(165, 206, 252),
	btnActive = Color3.fromRGB(31, 114, 224), borderSoft = Color3.fromRGB(158, 197, 242),
	borderFocus = Color3.fromRGB(56, 138, 240), textInk = Color3.fromRGB(14, 36, 68),
	textSub = Color3.fromRGB(60, 96, 142), textLight = Color3.fromRGB(255, 255, 255),
	dotIdle = Color3.fromRGB(104, 162, 235), dotLive = Color3.fromRGB(16, 185, 129),
	closeBg = Color3.fromRGB(228, 241, 255), closeText = Color3.fromRGB(30, 96, 188),
	espFill = Color3.fromRGB(64, 152, 255), espOut = Color3.fromRGB(248, 252, 255),
	espBox = Color3.fromRGB(56, 146, 255), espHp = Color3.fromRGB(185, 226, 255),
	espDist = Color3.fromRGB(222, 240, 255), skel = Color3.fromRGB(96, 176, 255),
}

local flySpeed, activeMode, flying, noclip = CFG.flySpeed, nil, false, false
local toggleKey, waitingForKey, verticalDir = Enum.KeyCode.F, false, 0
local boostSpeedVal, boostSpeedEnabled, cframeSpeedEnabled, airWalkEnabled, airWalkFloorY, savedWalkSpeed = CFG.boostSpeed, false, false, false, nil, nil
local jumpBoostVal, jumpBoostEnabled, cframeJumpEnabled, infJumpEnabled, bunnyHopEnabled = CFG.jumpBoost, false, false, false, false
local savedJumpPower, savedJumpHeight, savedUseJumpPower = nil, nil, nil

-- Combat State
local aimPlayerEnabled, aimNpcEnabled = true, false
local aimLockEnabled, silentAimEnabled, wallCheckEnabled = false, false, true
local shiftLockEnabled, crosshairEnabled = false, false
local aimAllPlayers = true
local aimSelectedTargets = {}
local lockedHeadPos, silentAimPos, silentAimActive = nil, nil, false
local shiftLockSavedOffset = nil

local espPlayerEnabled, espNpcEnabled = true, false
local espHighlightEnabled, espNameEnabled, espHpEnabled, espDistEnabled, espBoxEnabled, espSkeletonEnabled = false, false, false, false, false, false
local xrayEnabled, savedXrayParts, xrayDescConn = false, {}, nil
local selectedTargetName, spectateEnabled, activeSpectatePlr, spectateConn, spectateSavedType, spectateSavedSubject = "Random", false, nil, nil, nil, nil

local antiAfkEnabled, antiFlingEnabled, antiVoidEnabled, antiHitEnabled = false, false, false, false
local afkConn, antiFlingConn, savedSpawnCF, cachedHazards, antiHitTargets = nil, nil, nil, {}, {}

local wallTpEnabled, anchorPlayerEnabled, safeFallEnabled, spinDodgeEnabled = false, false, false, false
local airWalkPart = nil

local blackScreenEnabled, blackScreenOverlay, lowChunkEnabled, animConn = false, nil, false, nil
local plrEspRecords, npcEspRecords = {}, {}
local flyConn, renderConn, noclipConn, descConn, camConns, universalConn, jumpReqConn, stateConn, espRenderConn, combatRenderConn = nil, nil, nil, nil, {}, nil, nil, nil, nil, nil

local orbitCenter, orbitAngle, freecamPos, savedHrpCF, savedHrpAnch, savedHipHeight = nil, 0, nil, nil, nil, nil
local camYaw, camPitch, savedCamType, savedCamSub = 0, 0.22, nil, nil
local camTouch, lastCamTouch, rmbDown, lastMouse = nil, nil, false, nil
local origFov, savedCollide, bodyVel, bodyGyro = camera.FieldOfView, {}, nil, nil
local crosshairGui = nil

local function discList(list)
	for i = #list, 1, -1 do
		pcall(function() list[i]:Disconnect() end)
		list[i] = nil
	end
end

local function getChar()
	local c = player.Character
	if not c then return nil, nil, nil end
	return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

local function clearMovers()
	if bodyVel then pcall(function() bodyVel:Destroy() end) bodyVel = nil end
	if bodyGyro then pcall(function() bodyGyro:Destroy() end) bodyGyro = nil end
end

local function captureStats(hum)
	if not hum then return end
	if savedWalkSpeed == nil and hum.WalkSpeed > 0 then savedWalkSpeed = hum.WalkSpeed end
	if savedUseJumpPower == nil then
		pcall(function()
			savedUseJumpPower = hum.UseJumpPower
			savedJumpPower = hum.JumpPower
			savedJumpHeight = hum.JumpHeight
		end)
	end
end

local function restoreWalk()
	local _, _, hum = getChar()
	if hum and savedWalkSpeed ~= nil then pcall(function() hum.WalkSpeed = savedWalkSpeed end) end
	savedWalkSpeed = nil
end

local function restoreJump()
	local _, _, hum = getChar()
	if hum then
		pcall(function()
			if savedUseJumpPower ~= nil then hum.UseJumpPower = savedUseJumpPower end
			if savedJumpPower ~= nil then hum.JumpPower = savedJumpPower end
			if savedJumpHeight ~= nil then hum.JumpHeight = savedJumpHeight end
		end)
	end
end

local function restoreHover()
	local _, _, hum = getChar()
	if hum then
		pcall(function()
			if savedHipHeight ~= nil then hum.HipHeight = savedHipHeight end
			if savedWalkSpeed ~= nil and not boostSpeedEnabled then hum.WalkSpeed = savedWalkSpeed end
		end)
	end
	savedHipHeight = nil
end

local function applyJumpBoost(hum)
	if not hum then return end
	captureStats(hum)
	if jumpBoostEnabled then
		pcall(function()
			if hum.UseJumpPower then
				hum.JumpPower = math.max(0, (savedJumpPower or 50) + jumpBoostVal)
			else
				hum.JumpHeight = math.max(0, (savedJumpHeight or 7.2) + jumpBoostVal * 0.14)
			end
		end)
	else
		restoreJump()
	end
end

local function triggerCfJump()
	if not cframeJumpEnabled or Hub.cfJumpCd > 0 then return end
	local _, hrp, hum = getChar()
	if not hrp or not hum or hum.Health <= 0 then return end
	Hub.cfJumpCd = 0.22
	pcall(function()
		hrp.CFrame += Vector3.new(0, math.clamp(jumpBoostVal * 0.16, 2, 18), 0)
		local v = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, math.clamp(jumpBoostVal * 1.1, 20, 120)), v.Z)
	end)
end

local function autoJump(hum, hrp)
	if not hum or not hrp or hum.Health <= 0 then return end
	if hum.PlatformStand or hrp.Anchored then return end
	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		hum.Jump = true
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end)
	task.defer(function()
		if not bunnyHopEnabled or flying or not hum or not hrp or not hrp.Parent or hum.Health <= 0 then return end
		if hum.FloorMaterial ~= Enum.Material.Air and hrp.AssemblyLinearVelocity.Y < 5 then
			pcall(function()
				local v = hrp.AssemblyLinearVelocity
				local jp = 50
				if hum.UseJumpPower then
					jp = hum.JumpPower
				else
					jp = math.sqrt(2 * math.max(workspace.Gravity, 1) * math.max(hum.JumpHeight, 0.1))
				end
				hum.Jump = true
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
				hrp.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, jp), v.Z)
			end)
		end
	end)
	if cframeJumpEnabled then triggerCfJump() end
end

local function isGrounded(hum, hrp)
	if not hum or not hrp then return false end
	if hum.FloorMaterial ~= Enum.Material.Air then return true end
	local st = hum:GetState()
	if st == Enum.HumanoidStateType.Running or st == Enum.HumanoidStateType.RunningNoPhysics or st == Enum.HumanoidStateType.Landed then
		return true
	end
	if st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping then
		return false
	end
	local char = player.Character
	if char then
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { char, camera }
		local rayDist = hum.HipHeight + (hrp.Size.Y * 0.5) + 0.6
		local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -rayDist, 0), rp)
		if hit and hit.Instance and hit.Instance.CanCollide then
			return true
		end
	end
	return false
end

local function isJoystickZone(pos)
	local vp = camera.ViewportSize
	return vp.X > 0 and vp.Y > 0 and pos.X < vp.X * 0.42 and pos.Y > vp.Y * 0.35
end

local function bindCamLook()
	discList(camConns)
	camTouch, lastCamTouch, rmbDown, lastMouse = nil, nil, false, nil

	table.insert(camConns, UIS.InputBegan:Connect(function(inp, gp)
		if not flying or (activeMode ~= "Ofly" and activeMode ~= "Freecam") then return end
		if inp.UserInputType == Enum.UserInputType.Touch and not gp then
			local p = Vector2.new(inp.Position.X, inp.Position.Y)
			if not isJoystickZone(p) and not camTouch then camTouch, lastCamTouch = inp, p end
		elseif inp.UserInputType == Enum.UserInputType.MouseButton2 then
			rmbDown, lastMouse = true, Vector2.new(inp.Position.X, inp.Position.Y)
		end
	end))

	table.insert(camConns, UIS.InputChanged:Connect(function(inp)
		if not flying or (activeMode ~= "Ofly" and activeMode ~= "Freecam") then return end
		if inp.UserInputType == Enum.UserInputType.Touch and inp == camTouch then
			local p = Vector2.new(inp.Position.X, inp.Position.Y)
			if lastCamTouch then
				local d = p - lastCamTouch
				camYaw -= d.X * CFG.touchX
				camPitch = math.clamp(camPitch - d.Y * CFG.touchY, -1.35, 1.35)
			end
			lastCamTouch = p
		elseif inp.UserInputType == Enum.UserInputType.MouseMovement and rmbDown then
			local p = Vector2.new(inp.Position.X, inp.Position.Y)
			if lastMouse then
				local d = p - lastMouse
				camYaw -= d.X * CFG.mouseX
				camPitch = math.clamp(camPitch - d.Y * CFG.mouseY, -1.35, 1.35)
			end
			lastMouse = p
		end
	end))

	table.insert(camConns, UIS.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.Touch and inp == camTouch then camTouch, lastCamTouch = nil, nil
		elseif inp.UserInputType == Enum.UserInputType.MouseButton2 then rmbDown, lastMouse = false, nil end
	end))
end

local function restoreCamAndPlr()
	discList(camConns)
	camTouch, lastCamTouch, rmbDown, lastMouse = nil, nil, false, nil
	local _, hrp, hum = getChar()
	pcall(function()
		if savedCamType then camera.CameraType = savedCamType
		elseif not shiftLockEnabled then camera.CameraType = Enum.CameraType.Custom end
		if savedCamSub and savedCamSub.Parent then camera.CameraSubject = savedCamSub
		elseif hum then camera.CameraSubject = hum end
		if origFov then camera.FieldOfView = origFov end
	end)
	if hrp and savedHrpCF then
		pcall(function()
			hrp.Anchored = savedHrpAnch == true
			hrp.CFrame = savedHrpCF
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	savedCamType, savedCamSub, savedHrpCF, savedHrpAnch, orbitCenter, freecamPos = nil, nil, nil, nil, nil, nil
end

local function restoreCollide()
	for part, v in pairs(savedCollide) do
		if part and part.Parent then pcall(function() part.CanCollide = v end) end
	end
	table.clear(savedCollide)
end

local function setPartCollide(part, off)
	if not part or not part:IsA("BasePart") then return end
	if off then
		if savedCollide[part] == nil then savedCollide[part] = part.CanCollide end
		pcall(function() part.CanCollide = false end)
	elseif savedCollide[part] ~= nil then
		pcall(function() part.CanCollide = savedCollide[part] end)
		savedCollide[part] = nil
	end
end

local function setNoclip(state, refreshUi)
	noclip = state
	if noclipConn then noclipConn:Disconnect() noclipConn = nil end
	if descConn then descConn:Disconnect() descConn = nil end
	local char = player.Character
	if noclip and char then
		for _, o in ipairs(char:GetDescendants()) do if o:IsA("BasePart") then setPartCollide(o, true) end end
		descConn = char.DescendantAdded:Connect(function(o) if noclip and o:IsA("BasePart") then setPartCollide(o, true) end end)
		noclipConn = RunService.Stepped:Connect(function()
			if not noclip or not player.Character then return end
			for _, o in ipairs(player.Character:GetDescendants()) do
				if o:IsA("BasePart") and o.CanCollide then
					if savedCollide[o] == nil then savedCollide[o] = true end
					pcall(function() o.CanCollide = false end)
				end
			end
		end)
	else
		restoreCollide()
	end
	if Hub.refreshUi then Hub.refreshUi() end
end

local function getFlyVec(hum, basisCF)
	local cf = basisCF or camera.CFrame
	local md = hum.MoveDirection
	local lf = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	local rf = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z)
	local fwd = (md.Magnitude > 0 and lf.Magnitude > 0.001) and md:Dot(lf.Unit) or 0
	local right = (md.Magnitude > 0 and rf.Magnitude > 0.001) and md:Dot(rf.Unit) or 0
	local up = verticalDir + (UIS:IsKeyDown(Enum.KeyCode.Space) and 1 or 0) - (UIS:IsKeyDown(Enum.KeyCode.LeftControl) and 1 or 0)
	return cf.LookVector * fwd + cf.RightVector * right + Vector3.new(0, up, 0)
end

local function stopFly()
	flying, verticalDir = false, 0
	if flyConn then flyConn:Disconnect() flyConn = nil end
	if renderConn then renderConn:Disconnect() renderConn = nil end
	clearMovers()
	restoreHover()
	restoreCamAndPlr()
	local _, hrp, hum = getChar()
	if hum then pcall(function() hum.PlatformStand = false end) end
	if hrp and not savedHrpCF then
		pcall(function()
			hrp.Anchored = anchorPlayerEnabled
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end)
	end
end

local function startFly(mode)
	local _, hrp, hum = getChar()
	if not hrp or not hum then return end
	stopFly()
	captureStats(hum)
	activeMode = mode or activeMode or "CFly"
	flying = true
	origFov = camera.FieldOfView

	if activeMode == "Hfly" then
		savedHipHeight = hum.HipHeight
		local hoverH = CFG.hoverOffset + math.max(0, (flySpeed - 16) * 0.25)
		pcall(function() hum.PlatformStand = false hum.HipHeight = savedHipHeight + hoverH end)
	elseif activeMode == "Freecam" then
		savedCamType, savedCamSub, savedHrpCF, savedHrpAnch = camera.CameraType, camera.CameraSubject, hrp.CFrame, hrp.Anchored
		freecamPos = camera.CFrame.Position
		local lk = camera.CFrame.LookVector
		camYaw, camPitch = math.atan2(-lk.X, -lk.Z), math.clamp(math.asin(math.clamp(lk.Y, -0.95, 0.95)), -1.35, 1.35)
		pcall(function()
			hrp.Anchored = true
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			camera.CameraType = Enum.CameraType.Scriptable
		end)
		bindCamLook()
	else
		pcall(function() hum.PlatformStand = true end)
		if activeMode == "VFly" then
			pcall(function()
				bodyVel = Instance.new("BodyVelocity")
				bodyVel.MaxForce = Vector3.new(1e6, 1e6, 1e6)
				bodyVel.Velocity = Vector3.zero
				bodyVel.Parent = hrp
				bodyGyro = Instance.new("BodyGyro")
				bodyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
				bodyGyro.P = 1e4
				bodyGyro.CFrame = hrp.CFrame
				bodyGyro.Parent = hrp
			end)
		elseif activeMode == "Ofly" then
			savedCamType, savedCamSub = camera.CameraType, camera.CameraSubject
			orbitCenter, orbitAngle = hrp.Position, 0
			local lk = camera.CFrame.LookVector
			camYaw, camPitch = math.atan2(-lk.X, -lk.Z), math.clamp(math.asin(math.clamp(lk.Y, -0.95, 0.95)), -0.78, 1.22)
			pcall(function() camera.CameraType = Enum.CameraType.Scriptable end)
			bindCamLook()
		end
	end

	renderConn = RunService.RenderStepped:Connect(function()
		if not flying then return end
		if activeMode == "Freecam" and freecamPos then
			pcall(function()
				camera.CameraType = Enum.CameraType.Scriptable
				camera.CFrame = CFrame.new(freecamPos) * CFrame.fromEulerAnglesYXZ(camPitch, camYaw, 0)
			end)
		elseif activeMode == "Ofly" and orbitCenter then
			local rot = CFrame.fromEulerAnglesYXZ(camPitch, camYaw, 0)
			local focus = orbitCenter + Vector3.new(0, CFG.orbitCamH * 0.5, 0)
			local cPos = orbitCenter + Vector3.new(0, CFG.orbitCamH, 0) - rot.LookVector * CFG.orbitCamDist
			pcall(function()
				camera.CameraType = Enum.CameraType.Scriptable
				camera.CFrame = CFrame.lookAt(cPos, focus)
			end)
		end
	end)

	flyConn = RunService.Heartbeat:Connect(function(dt)
		if not flying then return end
		local _, cHrp, cHum = getChar()
		if not cHrp or not cHum or cHum.Health <= 0 then stopFly() return end
		local spd = (flySpeed > 0) and flySpeed or CFG.orbitSpeed

		if activeMode == "Hfly" then
			local bHip = savedHipHeight or cHum.HipHeight
			local hoverH = CFG.hoverOffset + math.max(0, (flySpeed - 16) * 0.25)
			local md = cHum.MoveDirection
			pcall(function()
				cHum.PlatformStand = false
				cHum.HipHeight = bHip + hoverH
				cHum.WalkSpeed = savedWalkSpeed or 16
				if md.Magnitude > 0.01 then
					local horiz = Vector3.new(md.X, 0, md.Z)
					if horiz.Magnitude > 0.001 then
						cHrp.CFrame = cHrp.CFrame + (horiz.Unit * (flySpeed * dt))
					end
				end
			end)
			return
		end

		if activeMode == "Freecam" then
			if savedHrpCF then
				cHrp.Anchored, cHrp.CFrame = true, savedHrpCF
				cHrp.AssemblyLinearVelocity, cHrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
			end
			freecamPos = freecamPos or camera.CFrame.Position
			local vec = getFlyVec(cHum, CFrame.fromEulerAnglesYXZ(camPitch, camYaw, 0))
			local moving = vec.Magnitude > 0.01
			if moving then freecamPos += vec.Unit * (spd * CFG.freecamMult) * dt end
			return
		end

		local vec = getFlyVec(cHum, camera.CFrame)
		local moving = vec.Magnitude > 0.01
		local camCF = camera.CFrame

		if activeMode == "VFly" and bodyVel and bodyGyro then
			cHrp.Anchored = false
			bodyGyro.CFrame = CFrame.lookAt(cHrp.Position, cHrp.Position + camCF.LookVector)
			if moving then bodyVel.Velocity = vec.Unit * spd
			else bodyVel.Velocity = Vector3.zero cHrp.AssemblyLinearVelocity = Vector3.zero end
		elseif activeMode == "SFly" then
			local pos = cHrp.Position
			local lf = Vector3.new(camCF.LookVector.X, 0, camCF.LookVector.Z)
			if lf.Magnitude < 0.001 then lf = Vector3.new(0, 0, -1) end
			cHrp.AssemblyLinearVelocity, cHrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
			if moving then
				cHrp.Anchored = false
				local hz = Vector3.new(vec.X, 0, vec.Z)
				local step = (hz.Magnitude > 0.01 and hz.Unit * spd * dt or Vector3.zero) + Vector3.new(0, vec.Y * spd * dt, 0)
				pos += step
				cHrp.CFrame = CFrame.lookAt(pos, pos + lf.Unit)
			else
				cHrp.CFrame = CFrame.lookAt(pos, pos + lf.Unit)
				cHrp.Anchored = true
			end
		elseif activeMode == "Ofly" then
			orbitCenter = orbitCenter or cHrp.Position
			if moving then
				local mf = Vector3.new(vec.X, 0, vec.Z)
				if mf.Magnitude > 0.01 then orbitCenter += mf.Unit * spd * dt end
				orbitCenter += Vector3.new(0, vec.Y * spd * dt, 0)
			end
			orbitAngle = (orbitAngle + (spd / math.max(CFG.orbitRadius, 1)) * dt) % (math.pi * 2)
			local oPos = orbitCenter + Vector3.new(math.cos(orbitAngle) * CFG.orbitRadius, 0, math.sin(orbitAngle) * CFG.orbitRadius)
			local tang = Vector3.new(-math.sin(orbitAngle), 0, math.cos(orbitAngle))
			cHrp.Anchored = true
			cHrp.AssemblyLinearVelocity, cHrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
			cHrp.CFrame = CFrame.lookAt(oPos, oPos + tang)
		else
			local pos = cHrp.Position
			cHrp.AssemblyLinearVelocity, cHrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
			if moving then
				cHrp.Anchored = false
				pos += vec.Unit * spd * dt
				cHrp.CFrame = CFrame.lookAt(pos, pos + camCF.LookVector)
			else
				cHrp.CFrame = CFrame.lookAt(pos, pos + camCF.LookVector)
				cHrp.Anchored = true
			end
		end

	end)
end

-- Combat: 50-stud stealth + Wall check (on-screen & 50 studs) + Multi-target + Silent Aim over Shift Lock
local function getHeadPart(model)
	if not model then return nil end
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then return head end
	local hrp = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	return (hrp and hrp:IsA("BasePart")) and hrp or nil
end

local function isOnScreen(worldPos)
	local vpPos, onScreen = camera:WorldToViewportPoint(worldPos)
	if not onScreen or vpPos.Z <= 0 then return false end
	local vpSize = camera.ViewportSize
	if vpSize.X <= 0 or vpSize.Y <= 0 then return true end
	return vpPos.X >= 0 and vpPos.X <= vpSize.X and vpPos.Y >= 0 and vpPos.Y <= vpSize.Y
end

local function hasClearLineOfSight(fromPos, targetPart, targetModel)
	local char = player.Character
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local excl = { camera }
	if char then table.insert(excl, char) end
	if targetModel then table.insert(excl, targetModel) end
	rp.FilterDescendantsInstances = excl
	local delta = targetPart.Position - fromPos
	if delta.Magnitude <= 0.1 then return true end
	local res = workspace:Raycast(fromPos, delta, rp)
	if not res or not res.Instance then return true end
	if targetModel and res.Instance:IsDescendantOf(targetModel) then return true end
	if res.Instance.Transparency >= 0.85 or not res.Instance.CanCollide then
		return true
	end
	return false
end

local function canAimAtTarget(fromPos, head, targetModel)
	if not head or not head.Parent then return false end
	if not isOnScreen(head.Position) then return false end
	if wallCheckEnabled and not hasClearLineOfSight(fromPos, head, targetModel) then
		return false
	end
	return true
end

local function isAimPlayerAllowed(plr)
	if aimAllPlayers then return true end
	local hasAny = false
	for _, flag in pairs(aimSelectedTargets) do
		if flag then hasAny = true break end
	end
	if not hasAny then return true end
	return aimSelectedTargets[plr.Name] == true
end

local function findNearestCombatTarget()
	local char, myHrp = getChar()
	local refPos = (myHrp and myHrp.Position) or camera.CFrame.Position
	local camOrigin = camera.CFrame.Position
	local bestHead, bestDist = nil, CFG.maxAimDist

	if aimPlayerEnabled then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player and isAimPlayerAllowed(plr) then
				local tc = plr.Character
				local th = tc and tc:FindFirstChildOfClass("Humanoid")
				if tc and th and th.Health > 0 then
					local head = getHeadPart(tc)
					if head then
						local d = (head.Position - refPos).Magnitude
						if d <= CFG.maxAimDist and d < bestDist and canAimAtTarget(camOrigin, head, tc) then
							bestDist = d
							bestHead = head
						end
					end
				end
			end
		end
	end

	if aimNpcEnabled then
		for _, obj in ipairs(workspace:GetChildren()) do
			if obj:IsA("Model") and obj ~= char and Players:GetPlayerFromCharacter(obj) == nil then
				local hum = obj:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					local head = getHeadPart(obj)
					if head then
						local d = (head.Position - refPos).Magnitude
						if d <= CFG.maxAimDist and d < bestDist and canAimAtTarget(camOrigin, head, obj) then
							bestDist = d
							bestHead = head
						end
					end
				end
			end
		end
	end

	return bestHead
end

local function rotateHrpToward(hrp, hum, worldPos)
	if not hrp or not hum or hum.Health <= 0 or flying then return end
	pcall(function()
		local oldAuto = hum.AutoRotate
		hum.AutoRotate = false
		local lookFrom = hrp.Position
		local lookTo = Vector3.new(worldPos.X, lookFrom.Y, worldPos.Z)
		if (lookTo - lookFrom).Magnitude > 0.02 then
			hrp.CFrame = CFrame.lookAt(lookFrom, lookTo)
		end
		hum.AutoRotate = oldAuto
	end)
end

local function setShiftLock(state)
	shiftLockEnabled = state
	local _, _, hum = getChar()
	if shiftLockEnabled then
		if shiftLockSavedOffset == nil and hum then
			pcall(function() shiftLockSavedOffset = hum.CameraOffset end)
		end
		pcall(function()
			if hum then hum.CameraOffset = Vector3.new(1.75, 0.25, 0) end
		end)
	else
		pcall(function()
			if hum then hum.CameraOffset = shiftLockSavedOffset or Vector3.zero end
		end)
		shiftLockSavedOffset = nil
	end
end

local function ensureCrosshair()
	if crosshairGui and crosshairGui.Parent then return crosshairGui end
	local ok, hui = pcall(function() return gethui and gethui() end)
	local par = (ok and hui) and hui or player:FindFirstChildOfClass("PlayerGui")
	if not par then return nil end

	local sg = Instance.new("ScreenGui")
	sg.Name, sg.ResetOnSpawn, sg.IgnoreGuiInset, sg.ZIndexBehavior, sg.Parent = "UniCrosshairGui", false, true, Enum.ZIndexBehavior.Sibling, par

	local root = Instance.new("Frame")
	root.Name, root.AnchorPoint, root.Position, root.Size, root.BackgroundTransparency, root.Parent =
		"CrossRoot", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(28, 28), 1, sg

	local dot = Instance.new("Frame")
	dot.AnchorPoint, dot.Position, dot.Size, dot.BackgroundColor3, dot.BorderSizePixel, dot.Parent =
		Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(3, 3), T.btnActive, 0, root
	Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

	local function bar(name, pos, sz)
		local f = Instance.new("Frame")
		f.Name, f.Position, f.Size, f.BackgroundColor3, f.BorderColor3, f.BorderSizePixel, f.Parent =
			name, pos, sz, T.textLight, T.textInk, 1, root
	end
	bar("Top", UDim2.new(0.5, -1, 0, 1), UDim2.fromOffset(2, 8))
	bar("Bot", UDim2.new(0.5, -1, 1, -9), UDim2.fromOffset(2, 8))
	bar("Left", UDim2.new(0, 1, 0.5, -1), UDim2.fromOffset(8, 2))
	bar("Right", UDim2.new(1, -9, 0.5, -1), UDim2.fromOffset(8, 2))

	crosshairGui = sg
	return sg
end

local function setCrosshair(state)
	crosshairEnabled = state
	local g = ensureCrosshair()
	if g then g.Enabled = crosshairEnabled end
end

local function setupSilentAimHook()
	-- LocalScript version: no metatable hook. Target position is written to _G.HubSilentAimPos (see stepCombat).
end

local function stepCombat(dt)
	local _, hrp, hum = getChar()
	local targetHead = (aimLockEnabled or Hub.strongLockEnabled or silentAimEnabled) and findNearestCombatTarget() or nil
	lockedHeadPos = targetHead and targetHead.Position or nil

	if silentAimEnabled and targetHead then
		silentAimActive = true
		silentAimPos = targetHead.Position
		Hub.env.HubSilentAimPos = silentAimPos
	else
		silentAimActive = false
		silentAimPos = nil
		Hub.env.HubSilentAimPos = nil
		if shiftLockEnabled and hrp and hum and hum.Health > 0 and not flying then
			pcall(function()
				local lookVec = camera.CFrame.LookVector
				local flatLook = Vector3.new(lookVec.X, 0, lookVec.Z)
				if flatLook.Magnitude > 0.01 then
					hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flatLook.Unit)
				end
			end)
		end
	end

	if Hub.strongLockEnabled and targetHead and not flying then
		pcall(function()
			local camPos = camera.CFrame.Position
			camera.CFrame = CFrame.lookAt(camPos, targetHead.Position)
		end)
	elseif aimLockEnabled and targetHead and not flying then
		pcall(function()
			local camPos = camera.CFrame.Position
			local aimCF = CFrame.lookAt(camPos, targetHead.Position)
			camera.CFrame = camera.CFrame:Lerp(aimCF, math.clamp(dt * 28, 0.25, 1))
		end)
	end
end

-- X-Ray & Spectate
local function skipXray(part)
	if not part or not part:IsA("BasePart") or part:IsDescendantOf(camera) then return true end
	if player.Character and part:IsDescendantOf(player.Character) then return true end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and part:IsDescendantOf(plr.Character) then return true end
	end
	local m = part:FindFirstAncestorOfClass("Model")
	return m and m:FindFirstChildOfClass("Humanoid") ~= nil
end

local function applyXrayPart(part)
	if skipXray(part) then return end
	if savedXrayParts[part] == nil then savedXrayParts[part] = part.LocalTransparencyModifier end
	pcall(function() part.LocalTransparencyModifier = math.max(savedXrayParts[part], 0.72) end)
end

local function setXray(state)
	xrayEnabled = state
	if xrayDescConn then xrayDescConn:Disconnect() xrayDescConn = nil end
	if xrayEnabled then
		task.spawn(function()
			local n = 0
			for _, o in ipairs(workspace:GetDescendants()) do
				if not xrayEnabled then break end
				if o:IsA("BasePart") then
					applyXrayPart(o)
					n += 1
					if n % 400 == 0 then RunService.Heartbeat:Wait() end
				end
			end
		end)
		xrayDescConn = workspace.DescendantAdded:Connect(function(o)
			if xrayEnabled and o:IsA("BasePart") then applyXrayPart(o) end
		end)
	else
		for part, oldM in pairs(savedXrayParts) do
			if part and part.Parent then pcall(function() part.LocalTransparencyModifier = oldM end) end
		end
		table.clear(savedXrayParts)
	end
end

local function getOtherPlayers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do if p ~= player then table.insert(list, p) end end
	table.sort(list, function(a, b) return a.Name:lower() < b.Name:lower() end)
	return list
end

local function pickTarget()
	local others = getOtherPlayers()
	if #others == 0 then return nil end
	if selectedTargetName == "Random" then
		if #others == 1 then return others[1] end
		local cand = {}
		for _, p in ipairs(others) do if p ~= activeSpectatePlr then table.insert(cand, p) end end
		if #cand == 0 then cand = others end
		return cand[math.random(1, #cand)]
	end
	for _, p in ipairs(others) do if p.Name == selectedTargetName then return p end end
	selectedTargetName = "Random"
	return others[math.random(1, #others)]
end

local function stopSpectate()
	spectateEnabled, activeSpectatePlr = false, nil
	if spectateConn then spectateConn:Disconnect() spectateConn = nil end
	local _, _, hum = getChar()
	pcall(function()
		if not flying then
			camera.CameraType = (spectateSavedType and spectateSavedType ~= Enum.CameraType.Scriptable) and spectateSavedType or Enum.CameraType.Custom
			if spectateSavedSubject and spectateSavedSubject.Parent then camera.CameraSubject = spectateSavedSubject
			elseif hum then camera.CameraSubject = hum end
		end
	end)
	spectateSavedType, spectateSavedSubject = nil, nil
end

local function startSpectate()
	local tPlr = pickTarget()
	if not tPlr then spectateEnabled = false return end
	stopSpectate()
	spectateEnabled, activeSpectatePlr = true, tPlr
	spectateSavedType = (camera.CameraType ~= Enum.CameraType.Scriptable) and camera.CameraType or Enum.CameraType.Custom
	spectateSavedSubject = camera.CameraSubject

	spectateConn = RunService.RenderStepped:Connect(function()
		if not spectateEnabled then return end
		if flying and (activeMode == "Freecam" or activeMode == "Ofly") then return end
		if not activeSpectatePlr or not activeSpectatePlr.Parent then
			selectedTargetName = "Random"
			activeSpectatePlr = pickTarget()
			if not activeSpectatePlr then stopSpectate() return end
		end
		local tc = activeSpectatePlr.Character
		local th = tc and tc:FindFirstChildOfClass("Humanoid")
		local tr = tc and (tc:FindFirstChild("HumanoidRootPart") or tc:FindFirstChild("Head"))
		if th or tr then
			pcall(function()
				if camera.CameraType == Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Custom end
				camera.CameraSubject = th or tr
			end)
		end
	end)
end

-- Anti Tab
local function setAntiAfk(state)
	antiAfkEnabled = state
	if afkConn then afkConn:Disconnect() afkConn = nil end
	if antiAfkEnabled then
		afkConn = player.Idled:Connect(function()
			if antiAfkEnabled then
				pcall(function() VirtualUser:CaptureController() VirtualUser:ClickButton2(Vector2.zero) end)
			end
		end)
	end
end

local function applyAntiFling()
	if not antiFlingEnabled then return end
	local _, myHrp = getChar()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and plr.Character then
			for _, o in ipairs(plr.Character:GetDescendants()) do
				if o:IsA("BasePart") and o.CanCollide then pcall(function() o.CanCollide = false end) end
			end
		end
	end
	if myHrp and not flying then
		pcall(function()
			local lv = myHrp.AssemblyLinearVelocity
			if lv.Magnitude > 140 then
				myHrp.AssemblyLinearVelocity = Vector3.new(math.clamp(lv.X, -65, 65), math.clamp(lv.Y, -80, 80), math.clamp(lv.Z, -65, 65))
			end
			if myHrp.AssemblyAngularVelocity.Magnitude > 25 then myHrp.AssemblyAngularVelocity = Vector3.zero end
		end)
	end
end

local function captureSpawn()
	local _, hrp = getChar()
	if hrp and savedSpawnCF == nil then savedSpawnCF = hrp.CFrame end
end

local function scanHazards()
	table.clear(cachedHazards)
	for _, o in ipairs(workspace:GetDescendants()) do
		if o:IsA("BasePart") then
			local n = o.Name:lower()
			if n:find("void") or n:find("kill") or n:find("death") or n:find("die") or n:find("lava") then
				table.insert(cachedHazards, o)
			end
		end
	end
end

local function tpSpawn()
	local _, hrp, hum = getChar()
	if not hrp or not hum or hum.Health <= 0 then return end
	Hub.antiVoidCd = 1.0
	local sp = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	local cf = (sp and sp:IsA("BasePart")) and (sp.CFrame + Vector3.new(0, sp.Size.Y * 0.5 + 3.5, 0)) or savedSpawnCF
	if cf then
		pcall(function()
			hrp.Anchored = anchorPlayerEnabled
			hrp.AssemblyLinearVelocity, hrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
			hrp.CFrame = cf
		end)
	end
end

local function stepAntiVoid(dt)
	if Hub.antiVoidCd > 0 then Hub.antiVoidCd = math.max(0, Hub.antiVoidCd - dt) end
	if not antiVoidEnabled or Hub.antiVoidCd > 0 then return end
	local _, hrp = getChar()
	if not hrp then return end
	Hub.hazardTimer += dt
	if Hub.hazardTimer >= 10 then Hub.hazardTimer = 0 scanHazards() end

	local pos = hrp.Position
	local vy = workspace.FallenPartsDestroyHeight
	if vy and vy > -50000 and (pos.Y - vy) <= CFG.antiVoidDist then tpSpawn() return end

	for i = #cachedHazards, 1, -1 do
		local hp = cachedHazards[i]
		if not hp or not hp.Parent then
			table.remove(cachedHazards, i)
		else
			local topY = hp.Position.Y + hp.Size.Y * 0.5
			if math.abs(pos.Y - topY) <= CFG.antiVoidDist
				and math.abs(pos.X - hp.Position.X) <= hp.Size.X * 0.5 + CFG.antiVoidDist
				and math.abs(pos.Z - hp.Position.Z) <= hp.Size.Z * 0.5 + CFG.antiVoidDist then
				tpSpawn()
				return
			end
		end
	end
end

local function syncAntiHit()
	if not antiHitEnabled then table.clear(antiHitTargets) return end
	local myChar = player.Character
	local active = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and plr.Character then
			local hrp = plr.Character:FindFirstChild("HumanoidRootPart") or plr.Character:FindFirstChild("Torso") or plr.Character:FindFirstChild("UpperTorso")
			if hrp then
				local k = "PLR_" .. plr.UserId
				active[k] = true
				antiHitTargets[k] = { model = plr.Character, hrp = hrp }
			end
		end
	end
	for _, obj in ipairs(workspace:GetChildren()) do
		if obj:IsA("Model") and obj ~= myChar and Players:GetPlayerFromCharacter(obj) == nil then
			local hum = obj:FindFirstChildOfClass("Humanoid")
			local hrp = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Torso") or obj:FindFirstChild("UpperTorso")
			if hum and hrp and hum.Health > 0 then
				local k = "NPC_" .. obj:GetDebugId()
				active[k] = true
				antiHitTargets[k] = { model = obj, hrp = hrp }
			end
		end
	end
	for k in pairs(antiHitTargets) do if not active[k] then antiHitTargets[k] = nil end end
end

local function stepAntiHit()
	if not antiHitEnabled then return end
	local _, myHrp = getChar()
	if not myHrp then return end
	local halfBox = CFG.antiHitBox * 0.5
	local trigR = halfBox + 4.5
	for _, entry in pairs(antiHitTargets) do
		local m, hrp = entry.model, entry.hrp
		if m and m.Parent and hrp and hrp.Parent then
			local off = myHrp.Position - hrp.Position
			local dist = off.Magnitude
			if dist <= trigR then
				for _, o in ipairs(m:GetDescendants()) do
					if o:IsA("BasePart") and o.CanCollide then pcall(function() o.CanCollide = false end) end
				end
				if not flying and dist < (halfBox + 2.5) then
					local push = Vector3.new(off.X, 0, off.Z)
					push = push.Magnitude < 0.01 and Vector3.new(1, 0, 0) or push.Unit
					local tPos = hrp.Position + push * (halfBox + 2.6)
					pcall(function()
						local lookPt = Vector3.new(tPos.X, myHrp.Position.Y, tPos.Z) + myHrp.CFrame.LookVector
						myHrp.CFrame = CFrame.lookAt(Vector3.new(tPos.X, myHrp.Position.Y, tPos.Z), lookPt)
						myHrp.AssemblyLinearVelocity = Vector3.new(0, math.min(myHrp.AssemblyLinearVelocity.Y, 0), 0)
					end)
				end
			end
		end
	end
end

-- AirWalk & Player Tab
local function ensureAirStep()
	if not airWalkPart or not airWalkPart.Parent then
		local p = Instance.new("Part")
		p.Name, p.Size, p.Anchored, p.CanCollide, p.Transparency = "UniAirWalkStep", Vector3.new(7, 0.5, 7), true, true, 0.72
		pcall(function() p.CastShadow = false end)
		p.Color, p.Material, p.Parent = T.btnSky, Enum.Material.SmoothPlastic, workspace
		airWalkPart = p
	end
	return airWalkPart
end

local function destroyAirStep()
	if airWalkPart then pcall(function() airWalkPart:Destroy() end) airWalkPart = nil end
	airWalkFloorY = nil
end

local function stepAirWalk(dt)
	if not airWalkEnabled or flying then
		if airWalkPart and airWalkPart.CanCollide then airWalkPart.CanCollide, airWalkPart.Transparency = false, 1 end
		return
	end
	local _, hrp, hum = getChar()
	if not hrp or not hum then return end
	local footOffset = math.max(2.8, (hum.HipHeight or 2) + hrp.Size.Y * 0.5 + 0.15)
	local halfH = 0.25
	local curFootY = hrp.Position.Y - footOffset
	if not airWalkFloorY then
		airWalkFloorY = curFootY - 0.05
	elseif curFootY > airWalkFloorY + 0.35 then
		-- Follow Y axis UP only on real climb/jump (0.35 deadband stops upward drift)
		airWalkFloorY = curFootY - 0.05
	end
	if verticalDir > 0 then
		airWalkFloorY = airWalkFloorY + 12 * dt
	elseif verticalDir < 0 then
		airWalkFloorY = airWalkFloorY - 12 * dt
	end
	local sp = ensureAirStep()
	sp.CanCollide, sp.Transparency, sp.CFrame = true, 0.72, CFrame.new(hrp.Position.X, airWalkFloorY - halfH, hrp.Position.Z)
end

local function setAnchorPlr(state)
	anchorPlayerEnabled = state
	local _, hrp = getChar()
	if hrp then
		pcall(function()
			hrp.Anchored = state
			if state then hrp.AssemblyLinearVelocity, hrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero end
		end)
	end
end

local function stepWallTp(dt)
	if Hub.wallTpCd > 0 then Hub.wallTpCd = math.max(0, Hub.wallTpCd - dt) end
	if not wallTpEnabled or Hub.wallTpCd > 0 then return end
	local char, hrp, hum = getChar()
	if not char or not hrp or not hum then return end
	local dir = hum.MoveDirection.Magnitude >= 0.05 and Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z) or Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
	if dir.Magnitude < 0.01 then return end
	dir = dir.Unit
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { char, camera }
	local hit = workspace:Raycast(hrp.Position, dir * 3.2, rp)
	if hit and hit.Instance and hit.Instance:IsA("BasePart") then
		local topY = hit.Instance.Position.Y + hit.Instance.Size.Y * 0.5 + 3.2
		if topY > hrp.Position.Y + 1.5 and topY < hrp.Position.Y + 45 then
			Hub.wallTpCd = 0.28
			local dest = hit.Position + dir * 2.2
			pcall(function()
				hrp.CFrame = CFrame.new(dest.X, topY, dest.Z) * CFrame.Angles(0, math.atan2(-dir.X, -dir.Z), 0)
				hrp.AssemblyLinearVelocity = Vector3.zero
			end)
		end
	end
end

-- Graphic Tab
local function gfxDelTex()
	for _, o in ipairs(workspace:GetDescendants()) do
		if o:IsA("Texture") or o:IsA("Decal") then pcall(function() o:Destroy() end)
		elseif o:IsA("BasePart") then pcall(function() o.Material = Enum.Material.SmoothPlastic o.CastShadow = false end) end
	end
end

local function gfxDelEff()
	for _, o in ipairs(workspace:GetDescendants()) do
		if o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Fire") or o:IsA("Smoke")
			or o:IsA("Sparkles") or o:IsA("PointLight") or o:IsA("SpotLight") or o:IsA("SurfaceLight") or o:IsA("Explosion") or o:IsA("Sound") then
			pcall(function() o:Destroy() end)
		end
	end
	destroyAirStep()
	for _, o in ipairs(workspace:GetChildren()) do if o.Name == "UniAirWalkStep" then pcall(function() o:Destroy() end) end end
end

local function clearModelAnims(m)
	if not m then return end
	local hum = m:FindFirstChildOfClass("Humanoid")
	local anim = hum and hum:FindFirstChildOfClass("Animator")
	if anim then
		pcall(function()
			for _, tr in ipairs(anim:GetPlayingAnimationTracks()) do tr:Stop(0) tr:Destroy() end
			anim:Destroy()
		end)
	end
	for _, o in ipairs(m:GetDescendants()) do
		if o:IsA("Animation") or o:IsA("AnimationTrack") then
			pcall(function() if o:IsA("AnimationTrack") then o:Stop(0) end o:Destroy() end)
		end
	end
end

local function gfxDelAnim()
	local function sweep()
		local c = player.Character
		if c then clearModelAnims(c) end
		for _, p in ipairs(Players:GetPlayers()) do if p.Character then clearModelAnims(p.Character) end end
		for _, m in ipairs(workspace:GetChildren()) do
			if m:IsA("Model") and m ~= c and m:FindFirstChildOfClass("Humanoid") then clearModelAnims(m) end
		end
	end
	sweep()
	if animConn then animConn:Disconnect() end
	animConn = RunService.Heartbeat:Connect(sweep)
end

local function gfxLowChunk()
	if lowChunkEnabled then return end
	lowChunkEnabled = true
	pcall(function()
		workspace.StreamingEnabled = true
		workspace.StreamingMinRadius = 32
		workspace.StreamingTargetRadius = 96
	end)
	pcall(function()
		local ter = workspace:FindFirstChildOfClass("Terrain")
		if ter then ter.Decoration = false end
	end)
	-- Dynamic chunk render distance: hide far parts (>180 studs) & smoothly restore when moving closer
	local chunkAcc = 0
	local chunkDist = 180
	Hub.track(RunService.Heartbeat:Connect(function(dt)
		if not lowChunkEnabled then return end
		chunkAcc += dt
		if chunkAcc < 0.6 then return end
		chunkAcc = 0
		local _, hrp = getChar()
		local cp = hrp and hrp.Position or (camera and camera.CFrame.Position)
		if not cp then return end
		local myChar = player.Character
		for _, o in ipairs(workspace:GetDescendants()) do
			if o:IsA("BasePart") and (not myChar or not o:IsDescendantOf(myChar)) then
				local d = (o.Position - cp).Magnitude
				if d > chunkDist then
					if o.LocalTransparencyModifier < 1 then o.LocalTransparencyModifier = 1 end
				elseif o.LocalTransparencyModifier == 1 then
					o.LocalTransparencyModifier = 0
				end
			end
		end
	end))
end

local function gfxDelSkin()
	local function strip(m)
		if not m then return end
		for _, o in ipairs(m:GetDescendants()) do
			if o:IsA("Accessory") or o:IsA("Shirt") or o:IsA("Pants") or o:IsA("ShirtGraphic") or o:IsA("CharacterMesh") or o:IsA("Decal") then
				pcall(function() o:Destroy() end)
			end
		end
	end
	if player.Character then strip(player.Character) end
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then strip(p.Character) end end
	for _, m in ipairs(workspace:GetChildren()) do if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then strip(m) end end
end

-- Separate Player ESP & NPC ESP
local SKEL_R15 = {
	{"Head","UpperTorso"},{"UpperTorso","LowerTorso"},{"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},{"LeftLowerArm","LeftHand"},
	{"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},{"RightLowerArm","RightHand"},{"LowerTorso","LeftUpperLeg"},
	{"LeftUpperLeg","LeftLowerLeg"},{"LeftLowerLeg","LeftFoot"},{"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},{"RightLowerLeg","RightFoot"},
}
local SKEL_R6 = {{"Head","Torso"},{"Torso","Left Arm"},{"Torso","Right Arm"},{"Torso","Left Leg"},{"Torso","Right Leg"}}

local function newSkelSeg(i)
	local b = Instance.new("BoxHandleAdornment")
	b.Name, b.Adornee, b.Color3, b.Transparency, b.AlwaysOnTop, b.ZIndex, b.Visible, b.Parent = "UniSkel_"..i, workspace.Terrain, T.skel, 0.2, true, 4, false, camera
	return b
end

local function hideSkel(segs)
	if not segs then return end
	for _, s in ipairs(segs) do if s and s.Parent and s.Visible then s.Visible = false end end
end

local function destroySkel(segs)
	if not segs then return end
	for i = #segs, 1, -1 do if segs[i] then pcall(function() segs[i]:Destroy() end) end segs[i] = nil end
end

local function hideRecordVisuals(r)
	if not r then return end
	if r.highlight and r.highlight.Enabled then r.highlight.Enabled = false end
	if r.headGui and r.headGui.Enabled then r.headGui.Enabled = false end
	if r.boxGui and r.boxGui.Enabled then r.boxGui.Enabled = false end
	if r.tracerLine and r.tracerLine.Visible then r.tracerLine.Visible = false end
	hideSkel(r.skelSegments)
end

local function updSkel(model, segs, cache, vis)
	if not vis or not model or not model.Parent then hideSkel(segs) return end
	local list = model:FindFirstChild("UpperTorso") and SKEL_R15 or SKEL_R6
	local idx = 0
	for _, pair in ipairs(list) do
		local a, b = pair[1], pair[2]
		local pA = (cache[a] and cache[a].Parent) and cache[a] or model:FindFirstChild(a)
		local pB = (cache[b] and cache[b].Parent) and cache[b] or model:FindFirstChild(b)
		cache[a], cache[b] = pA, pB
		if pA and pB and pA:IsA("BasePart") and pB:IsA("BasePart") then
			local d = pB.Position - pA.Position
			if d.Magnitude > 0.04 then
				idx += 1
				local seg = segs[idx]
				if not seg or not seg.Parent then seg = newSkelSeg(idx) segs[idx] = seg end
				pcall(function()
					seg.Adornee, seg.Size, seg.CFrame, seg.Visible = workspace.Terrain, Vector3.new(0.11, 0.11, d.Magnitude), CFrame.lookAt((pA.Position + pB.Position) * 0.5, pB.Position), true
				end)
			end
		end
	end
	for i = idx + 1, #segs do if segs[i] and segs[i].Parent and segs[i].Visible then segs[i].Visible = false end end
end

local function cleanRecord(pool, key)
	local r = pool[key]
	if not r then return end
	if r.charConn then pcall(function() r.charConn:Disconnect() end) end
	if r.highlight then pcall(function() r.highlight:Destroy() end) end
	if r.headGui then pcall(function() r.headGui:Destroy() end) end
	if r.boxGui then pcall(function() r.boxGui:Destroy() end) end
	if r.tracerLine then pcall(function() r.tracerLine:Destroy() end) r.tracerLine = nil end
	destroySkel(r.skelSegments)
	pool[key] = nil
end

local function buildRecordVisuals(pool, key, model, isNpc, title)
	local r = pool[key] or {}
	pool[key] = r
	r.model, r.isNpc, r.partsCache = model, isNpc, {}
	if r.highlight then pcall(function() r.highlight:Destroy() end) r.highlight = nil end
	if r.headGui then pcall(function() r.headGui:Destroy() end) r.headGui = nil end
	if r.boxGui then pcall(function() r.boxGui:Destroy() end) r.boxGui = nil end
	if not r.skelSegments then r.skelSegments = {} else hideSkel(r.skelSegments) end

	if not model or not model.Parent then return end
	local hrp = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	if not hrp then return end
	local head = model:FindFirstChild("Head") or hrp

	local hl = Instance.new("Highlight")
	hl.Name, hl.Adornee, hl.DepthMode = isNpc and "UniNpcHL" or "UniPlrHL", model, Enum.HighlightDepthMode.AlwaysOnTop
	hl.FillColor, hl.OutlineColor, hl.FillTransparency, hl.OutlineTransparency, hl.Enabled, hl.Parent = T.espFill, T.espOut, 0.54, 0.1, false, model
	r.highlight = hl

	local hGui = Instance.new("BillboardGui")
	hGui.Name, hGui.Adornee, hGui.Size, hGui.StudsOffset = isNpc and "UniNpcInfo" or "UniPlrInfo", head, UDim2.fromOffset(180, 44), Vector3.new(0, 2.2, 0)
	hGui.AlwaysOnTop, hGui.ResetOnSpawn, hGui.ClipsDescendants, hGui.Enabled, hGui.Parent = true, false, false, false, head

	local lay = Instance.new("UIListLayout")
	lay.HorizontalAlignment, lay.VerticalAlignment, lay.SortOrder, lay.Padding, lay.Parent = Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Bottom, Enum.SortOrder.LayoutOrder, UDim.new(0, 1), hGui

	local function mkLbl(name, ord, col, h)
		local l = Instance.new("TextLabel")
		l.Name, l.LayoutOrder, l.Size, l.BackgroundTransparency = name, ord, UDim2.new(1, 0, 0, h), 1
		l.Font, l.TextSize, l.TextColor3, l.TextStrokeColor3, l.TextStrokeTransparency, l.Visible, l.Parent = Enum.Font.GothamBold, 11.5, col, T.textInk, 0.25, false, hGui
		return l
	end

	local nLbl = mkLbl("Name", 1, T.textLight, 14)
	nLbl.Text = isNpc and ("[NPC] " .. title) or title
	r.headGui, r.nameLbl, r.hpLbl, r.distLbl = hGui, nLbl, mkLbl("HP", 2, T.espHp, 13), mkLbl("Dist", 3, T.espDist, 13)

	local bGui = Instance.new("BillboardGui")
	bGui.Name, bGui.Adornee, bGui.Size, bGui.StudsOffset = isNpc and "UniNpcBox" or "UniPlrBox", hrp, UDim2.new(4.2, 0, 5.4, 0), Vector3.new(0, -0.15, 0)
	bGui.AlwaysOnTop, bGui.ResetOnSpawn, bGui.Enabled, bGui.Parent = true, false, false, hrp

	local ob = Instance.new("Frame")
	ob.Size, ob.BackgroundColor3, ob.BackgroundTransparency, ob.BorderSizePixel, ob.Parent = UDim2.fromScale(1, 1), T.espFill, 0.89, 0, bGui
	local outerStroke = Instance.new("UIStroke")
	outerStroke.Color, outerStroke.Thickness, outerStroke.Transparency, outerStroke.ApplyStrokeMode, outerStroke.Parent = T.espBox, 1.6, 0.05, Enum.ApplyStrokeMode.Border, ob

	local ib = Instance.new("Frame")
	ib.Position, ib.Size, ib.BackgroundTransparency, ib.BorderSizePixel, ib.Parent = UDim2.fromOffset(2, 2), UDim2.new(1, -4, 1, -4), 1, 0, ob
	local innerStroke = Instance.new("UIStroke")
	innerStroke.Color, innerStroke.Thickness, innerStroke.Transparency, innerStroke.ApplyStrokeMode, innerStroke.Parent = T.espOut, 0.9, 0.2, Enum.ApplyStrokeMode.Border, ib
	r.boxGui = bGui
end

local function setupPlayerEsp(plr)
	if plr == player then return end
	local k = "PLR_" .. plr.UserId
	cleanRecord(plrEspRecords, k)
	plrEspRecords[k] = { isNpc = false, partsCache = {}, skelSegments = {} }
	local function title() return plr.DisplayName ~= plr.Name and string.format("%s (@%s)", plr.DisplayName, plr.Name) or plr.Name end
	plrEspRecords[k].charConn = plr.CharacterAdded:Connect(function(nc)
		task.spawn(function() buildRecordVisuals(plrEspRecords, k, nc, false, title()) end)
	end)
	if plr.Character then
		task.spawn(function() buildRecordVisuals(plrEspRecords, k, plr.Character, false, title()) end)
	end
end

local function isRealNpcModel(obj)
	if not obj:IsA("Model") or obj == player.Character then return false end
	if Players:GetPlayerFromCharacter(obj) ~= nil then return false end
	local hum = obj:FindFirstChildOfClass("Humanoid")
	local hrp = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Torso") or obj:FindFirstChild("UpperTorso")
	return hum ~= nil and hrp ~= nil and hum.Health > 0
end

local function syncNpcEspPool()
	if not espNpcEnabled then
		for k in pairs(npcEspRecords) do cleanRecord(npcEspRecords, k) end
		return
	end
	local active = {}
	for _, o in ipairs(workspace:GetChildren()) do
		if isRealNpcModel(o) then
			local k = "NPC_" .. o:GetDebugId()
			active[k] = true
			if not npcEspRecords[k] or npcEspRecords[k].model ~= o then
				cleanRecord(npcEspRecords, k)
				buildRecordVisuals(npcEspRecords, k, o, true, o.Name)
			end
		end
	end
	for k in pairs(npcEspRecords) do
		if not active[k] then cleanRecord(npcEspRecords, k) end
	end
end

local function renderEspPool(pool, poolEnabled, originPos, updTxt)
	local anySub = espHighlightEnabled or espNameEnabled or espHpEnabled or espDistEnabled or espBoxEnabled or espSkeletonEnabled or Hub.espLineEnabled
	if not poolEnabled or not anySub then
		for _, r in pairs(pool) do hideRecordVisuals(r) end
		return
	end

	local showH = espNameEnabled or espHpEnabled or espDistEnabled
	for k, r in pairs(pool) do
		local m = r.model
		if not m or not m.Parent then
			if r.isNpc then cleanRecord(pool, k) else hideRecordVisuals(r) end
		else
			local hrp = m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("UpperTorso") or m:FindFirstChild("Torso")
			if not hrp then
				hideRecordVisuals(r)
			else
				if r.highlight then r.highlight.Enabled = espHighlightEnabled end
				if r.boxGui then r.boxGui.Enabled = espBoxEnabled end
				if r.headGui then r.headGui.Enabled = showH end
				if r.nameLbl then r.nameLbl.Visible = espNameEnabled end
				if r.hpLbl then r.hpLbl.Visible = espHpEnabled end
				if r.distLbl then r.distLbl.Visible = espDistEnabled end

				if showH and updTxt then
					if espHpEnabled and r.hpLbl then
						local hum = m:FindFirstChildOfClass("Humanoid")
						if hum then
							local ch, mh = math.max(0, math.floor(hum.Health + 0.5)), math.max(1, math.floor(hum.MaxHealth + 0.5))
							local rt = math.clamp(ch / mh, 0, 1)
							r.hpLbl.Text = string.format("HP: %d/%d", ch, mh)
							r.hpLbl.TextColor3 = rt > 0.5 and T.espHp or (rt > 0.25 and Color3.fromRGB(253, 224, 71) or Color3.fromRGB(248, 113, 113))
						end
					end
					if espDistEnabled and r.distLbl then
						r.distLbl.Text = string.format("[%d m]", math.floor((hrp.Position - originPos).Magnitude + 0.5))
					end
				end
				updSkel(m, r.skelSegments, r.partsCache, espSkeletonEnabled)
				if Hub.espLineEnabled then
					local line = Hub.ensureTracerLine(r)
					if line then
						local vp = camera.ViewportSize
						local sp, onS = camera:WorldToViewportPoint(hrp.Position)
						if onS and sp.Z > 0 and vp.X > 0 and vp.Y > 0 then
							local orig = Hub.getLineOrigin(vp)
							local dx = sp.X - orig.X
							local dy = sp.Y - orig.Y
							local len = math.sqrt(dx * dx + dy * dy)
							if len > 2 then
								line.Position = UDim2.fromOffset((orig.X + sp.X) * 0.5, (orig.Y + sp.Y) * 0.5)
								line.Size = UDim2.fromOffset(len, 1.5)
								line.Rotation = math.deg(math.atan2(dy, dx))
								line.Visible = true
							else
								line.Visible = false
							end
						else
							line.Visible = false
						end
					end
				elseif r.tracerLine and r.tracerLine.Visible then
					r.tracerLine.Visible = false
				end
			end
		end
	end
end

local function bindEsp(onListChange)
	if espRenderConn then espRenderConn:Disconnect() end
	if combatRenderConn then combatRenderConn:Disconnect() end
	for _, p in ipairs(Players:GetPlayers()) do if p ~= player then setupPlayerEsp(p) end end
	if espNpcEnabled then syncNpcEspPool() end

	Hub.track(Players.PlayerAdded:Connect(function(p)
		setupPlayerEsp(p)
		if antiHitEnabled then syncAntiHit() end
		if onListChange then onListChange() end
	end))
	Hub.track(Players.PlayerRemoving:Connect(function(p)
		cleanRecord(plrEspRecords, "PLR_" .. p.UserId)
		if selectedTargetName == p.Name then selectedTargetName = "Random" if spectateEnabled then startSpectate() end end
		aimSelectedTargets[p.Name] = nil
		if onListChange then onListChange() end
	end))

	combatRenderConn = RunService.RenderStepped:Connect(function()
		if silentAimEnabled and silentAimActive and silentAimPos and not flying then
			local _, hrp, hum = getChar()
			rotateHrpToward(hrp, hum, silentAimPos)
		end
	end)

	espRenderConn = RunService.RenderStepped:Connect(function(dt)
		if espNpcEnabled then
			Hub.npcEspTimer += dt
			if Hub.npcEspTimer >= 2 then Hub.npcEspTimer = 0 syncNpcEspPool() end
		end
		if antiHitEnabled then
			Hub.antiHitTimer += dt
			if Hub.antiHitTimer >= 2 then Hub.antiHitTimer = 0 syncAntiHit() end
		end

		Hub.espUpdateTimer += dt
		local updTxt = Hub.espUpdateTimer >= 0.1
		if updTxt then Hub.espUpdateTimer = 0 end

		local _, myHrp = getChar()
		local originPos = (myHrp and myHrp.Position) or camera.CFrame.Position

		renderEspPool(plrEspRecords, espPlayerEnabled, originPos, updTxt)
		renderEspPool(npcEspRecords, espNpcEnabled, originPos, updTxt)
	end)
end

-- Universal Loop
local function hookHum(hum)
	if stateConn then stateConn:Disconnect() stateConn = nil end
	if not hum then return end
	stateConn = hum.StateChanged:Connect(function(_, ns)
		if not bunnyHopEnabled or flying then return end
		if ns == Enum.HumanoidStateType.Landed or ns == Enum.HumanoidStateType.Running or ns == Enum.HumanoidStateType.RunningNoPhysics then
			task.defer(function()
				if not bunnyHopEnabled or flying or Hub.bhopCd > 0 then return end
				local _, hrp = getChar()
				if hum and hum.Parent and hrp and hum.Health > 0 and isGrounded(hum, hrp) then
					Hub.bhopCd = 0.06
					autoJump(hum, hrp)
				end
			end)
		end
	end)
end

local function onCharSpawn(newChar)
	savedWalkSpeed, savedJumpPower, savedJumpHeight, savedUseJumpPower, airWalkFloorY = nil, nil, nil, nil, nil
	stopFly()
	setNoclip(false)
	local h = newChar:WaitForChild("Humanoid", 10)
	local root = newChar:WaitForChild("HumanoidRootPart", 10)
	if root and savedSpawnCF == nil then savedSpawnCF = root.CFrame end
	if root and anchorPlayerEnabled then pcall(function() root.Anchored = true end) end
	if h then
		captureStats(h)
		hookHum(h)
		if shiftLockEnabled then pcall(function() h.CameraOffset = Vector3.new(1.75, 0.25, 0) end) end
		if jumpBoostEnabled then applyJumpBoost(h) end
	end
	if antiHitEnabled then syncAntiHit() end
end

local function bindUniversal()
	if universalConn then universalConn:Disconnect() end
	if jumpReqConn then jumpReqConn:Disconnect() end
	if antiFlingConn then antiFlingConn:Disconnect() end

	setupSilentAimHook()
	captureSpawn()
	scanHazards()
	antiFlingConn = RunService.Stepped:Connect(function() if antiFlingEnabled then applyAntiFling() end end)

	jumpReqConn = UIS.JumpRequest:Connect(function()
		local _, hrp, hum = getChar()
		if not hrp or not hum or hum.Health <= 0 or flying then return end
		if cframeJumpEnabled then triggerCfJump() end
		if infJumpEnabled then pcall(function() hum.Jump = true hum:ChangeState(Enum.HumanoidStateType.Jumping) end) end
	end)

	local _, _, initHum = getChar()
	if initHum then
		captureStats(initHum)
		hookHum(initHum)
		if shiftLockEnabled then pcall(function() initHum.CameraOffset = Vector3.new(1.75, 0.25, 0) end) end
	end
	Hub.track(player.CharacterAdded:Connect(onCharSpawn))

	universalConn = RunService.Heartbeat:Connect(function(dt)
		Hub.cfJumpCd = math.max(0, Hub.cfJumpCd - dt)
		Hub.bhopCd = math.max(0, Hub.bhopCd - dt)
		stepCombat(dt)
		stepAntiVoid(dt)
		stepAntiHit()
		stepWallTp(dt)
		stepAirWalk(dt)

		local _, hrp, hum = getChar()
		if not hrp or not hum or hum.Health <= 0 then return end
		captureStats(hum)

		if Hub.antiSitEnabled and hum.Sit then pcall(function() hum.Sit = false end) end
		if safeFallEnabled and not flying then
			pcall(function()
				local v = hrp.AssemblyLinearVelocity
				if v.Y < -55 then hrp.AssemblyLinearVelocity = Vector3.new(v.X, -35, v.Z) end
			end)
		end
		if spinDodgeEnabled and not flying and not hrp.Anchored then
			pcall(function() hrp.CFrame *= CFrame.Angles(0, 14 * dt, 0) end)
		end
		if anchorPlayerEnabled and not flying and not hrp.Anchored then
			pcall(function() hrp.Anchored = true end)
		end
		if not (flying and activeMode == "Hfly") then
			if boostSpeedEnabled then
				if savedWalkSpeed == nil and hum.WalkSpeed > 0 then savedWalkSpeed = hum.WalkSpeed end
				local ts = math.max(0, (savedWalkSpeed or 16) + boostSpeedVal)
				if hum.WalkSpeed ~= ts then pcall(function() hum.WalkSpeed = ts end) end
			end
		end
		if cframeSpeedEnabled and not flying and hum.MoveDirection.Magnitude > 0.01 then
			local fd = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
			if fd.Magnitude > 0.001 then pcall(function() hrp.CFrame += fd.Unit * math.max(0, boostSpeedVal) * dt end) end
		end
		if jumpBoostEnabled then applyJumpBoost(hum) end
		if bunnyHopEnabled and not flying and not hum.PlatformStand and not hrp.Anchored then
			if isGrounded(hum, hrp) and Hub.bhopCd <= 0 then
				Hub.bhopCd = 0.06
				autoJump(hum, hrp)
			end
		end
	end)
end

function Hub.backupLighting()
	if Hub.origLighting then return end
	local L = Hub.Lighting
	pcall(function()
		Hub.origLighting = {
			Brightness = L.Brightness,
			ClockTime = L.ClockTime,
			FogEnd = L.FogEnd,
			FogStart = L.FogStart,
			GlobalShadows = L.GlobalShadows,
			Ambient = L.Ambient,
			OutdoorAmbient = L.OutdoorAmbient,
		}
	end)
end

function Hub.setFullbright(on)
	Hub.fullbright = on
	local L = Hub.Lighting
	Hub.backupLighting()
	Hub.fbSavedEffects = Hub.fbSavedEffects or {}
	Hub.fbSavedLights = Hub.fbSavedLights or {}
	if on and not Hub.origLightingExtra then
		pcall(function()
			Hub.origLightingExtra = {
				ExposureCompensation = L.ExposureCompensation,
				ShadowSoftness = L.ShadowSoftness,
				EnvironmentDiffuseScale = L.EnvironmentDiffuseScale,
				EnvironmentSpecularScale = L.EnvironmentSpecularScale,
			}
		end)
	end
	pcall(function()
		if on then
			L.Brightness = 3.5
			L.ClockTime = 14
			L.GlobalShadows = false
			L.ShadowSoftness = 0
			L.Ambient = Color3.fromRGB(255, 255, 255)
			L.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
			L.FogStart = 0
			L.FogEnd = 1e6
			L.ExposureCompensation = 0.25
			L.EnvironmentDiffuseScale = 1
			L.EnvironmentSpecularScale = 0
			-- Disable fog / dark atmosphere / post-processing filters inside Lighting
			for _, ch in ipairs(L:GetChildren()) do
				if ch:IsA("Atmosphere") then
					if not Hub.fbSavedEffects[ch] then
						Hub.fbSavedEffects[ch] = { kind = "atmo", Density = ch.Density, Haze = ch.Haze, Glare = ch.Glare }
					end
					ch.Density = 0
					ch.Haze = 0
					ch.Glare = 0
				elseif ch:IsA("PostEffect") then
					if not Hub.fbSavedEffects[ch] then
						Hub.fbSavedEffects[ch] = { kind = "post", Enabled = ch.Enabled }
					end
					ch.Enabled = false
				end
			end
			-- Disable flashlight / harsh local shadow lights so lighting stays flat & clear
			for _, obj in ipairs(workspace:GetDescendants()) do
				if (obj:IsA("SpotLight") or obj:IsA("PointLight") or obj:IsA("SurfaceLight")) and obj.Enabled then
					if Hub.fbSavedLights[obj] == nil then
						Hub.fbSavedLights[obj] = true
					end
					obj.Enabled = false
				end
			end
		else
			if Hub.origLighting then
				L.Brightness = Hub.origLighting.Brightness
				L.ClockTime = Hub.origLighting.ClockTime
				L.GlobalShadows = Hub.origLighting.GlobalShadows
				L.Ambient = Hub.origLighting.Ambient
				L.OutdoorAmbient = Hub.origLighting.OutdoorAmbient
				if not Hub.noFog then
					L.FogStart = Hub.origLighting.FogStart
					L.FogEnd = Hub.origLighting.FogEnd
				end
			end
			if Hub.origLightingExtra then
				L.ExposureCompensation = Hub.origLightingExtra.ExposureCompensation
				L.ShadowSoftness = Hub.origLightingExtra.ShadowSoftness
				L.EnvironmentDiffuseScale = Hub.origLightingExtra.EnvironmentDiffuseScale
				L.EnvironmentSpecularScale = Hub.origLightingExtra.EnvironmentSpecularScale
			end
			for ch, data in pairs(Hub.fbSavedEffects) do
				if ch and ch.Parent then
					if data.kind == "atmo" then
						ch.Density = data.Density
						ch.Haze = data.Haze
						ch.Glare = data.Glare
					elseif data.kind == "post" then
						ch.Enabled = data.Enabled
					end
				end
			end
			Hub.fbSavedEffects = {}
			for obj, wasOn in pairs(Hub.fbSavedLights) do
				if obj and obj.Parent and wasOn then
					obj.Enabled = true
				end
			end
			Hub.fbSavedLights = {}
		end
	end)
end

function Hub.setNoFog(on)
	Hub.noFog = on
	local L = Hub.Lighting
	Hub.backupLighting()
	pcall(function()
		if on then
			L.FogStart = 0
			L.FogEnd = 1e6
		elseif Hub.origLighting then
			L.FogStart = Hub.origLighting.FogStart
			L.FogEnd = Hub.origLighting.FogEnd
		end
	end)
end

function Hub.rejoin()
	pcall(function()
		Hub.TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
	end)
end

function Hub.serverHop()
	pcall(function()
		Hub.TeleportService:Teleport(game.PlaceId, player)
	end)
end

function Hub.copyText(txt)
	if typeof(setclipboard) == "function" then
		pcall(setclipboard, txt)
		return
	end
	print("[Hub] " .. txt)
	pcall(function()
		local pg = player:FindFirstChildOfClass("PlayerGui")
		if not pg then return end
		local old = pg:FindFirstChild("UniCopyBox")
		if old then old:Destroy() end
		local sg = Instance.new("ScreenGui")
		sg.Name, sg.ResetOnSpawn, sg.DisplayOrder = "UniCopyBox", false, 50
		local tb = Instance.new("TextBox")
		tb.Size = UDim2.fromOffset(320, 90)
		tb.Position = UDim2.new(0.5, -160, 0.5, -45)
		tb.BackgroundColor3 = Color3.fromRGB(245, 250, 255)
		tb.TextColor3 = Color3.fromRGB(14, 36, 68)
		tb.Font, tb.TextSize, tb.TextWrapped = Enum.Font.Code, 14, true
		tb.ClearTextOnFocus = false
		tb.Text = txt
		Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 8)
		tb.Parent = sg
		sg.Parent = pg
		tb.FocusLost:Connect(function() sg:Destroy() end)
		task.delay(20, function() if sg.Parent then sg:Destroy() end end)
	end)
end

function Hub.copyServerId()
	Hub.copyText(tostring(game.PlaceId) .. " | " .. tostring(game.JobId))
end

function Hub.getPingMs()
	local ok, v = pcall(function()
		return math.floor(Hub.Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
	end)
	return (ok and type(v) == "number") and v or 0
end

function Hub.setGravity(g)
	Hub.gravityVal = math.clamp(math.floor(g + 0.5), 0, 500)
	pcall(function() workspace.Gravity = Hub.gravityVal end)
end

function Hub.setTime(clockTime)
	Hub.backupLighting()
	pcall(function() Hub.Lighting.ClockTime = clockTime end)
end

function Hub.setMute(on)
	Hub.muteOn = on
	pcall(function()
		if on then
			table.clear(Hub.savedVols)
			for _, s in ipairs(game:GetDescendants()) do
				if s:IsA("Sound") and s.Volume > 0 then
					Hub.savedVols[s] = s.Volume
					s.Volume = 0
				end
			end
		else
			for s, v in pairs(Hub.savedVols) do
				if s and s.Parent then
					pcall(function() s.Volume = v end)
				end
			end
			table.clear(Hub.savedVols)
		end
	end)
end

function Hub.tpToSelectedPlayer()
	local targetPlr = pickTarget()
	if not targetPlr or not targetPlr.Character then return end
	local _, myHrp = getChar()
	local tHrp = targetPlr.Character:FindFirstChild("HumanoidRootPart") or targetPlr.Character:FindFirstChild("Head")
	if myHrp and tHrp then
		pcall(function()
			myHrp.CFrame = tHrp.CFrame + Vector3.new(0, 3, 2)
			myHrp.AssemblyLinearVelocity = Vector3.zero
		end)
	end
end

function Hub.copyPos()
	local _, myHrp = getChar()
	if not myHrp then return end
	local p = myHrp.Position
	local txt = string.format("%.1f, %.1f, %.1f", p.X, p.Y, p.Z)
	Hub.copyText(txt)
end

function Hub.ensureTracerGui()
	if Hub.tracerGui and Hub.tracerGui.Parent then return Hub.tracerGui end
	local ok, hui = pcall(function() return gethui and gethui() end)
	local par = (ok and hui) and hui or player:FindFirstChildOfClass("PlayerGui")
	if not par then return nil end
	local sg = Instance.new("ScreenGui")
	sg.Name = "UniTracerGui"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.DisplayOrder = 1
	sg.Parent = par
	Hub.tracerGui = sg
	return sg
end

function Hub.ensureTracerLine(r)
	if r.tracerLine and r.tracerLine.Parent then return r.tracerLine end
	local sg = Hub.ensureTracerGui()
	if not sg then return nil end
	local f = Instance.new("Frame")
	f.Name = r.isNpc and "NpcTracer" or "PlrTracer"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = r.isNpc and Color3.fromRGB(255, 196, 84) or T.espBox
	f.BackgroundTransparency = 0.15
	f.BorderSizePixel = 0
	f.Visible = false
	f.ZIndex = 1
	f.Parent = sg
	r.tracerLine = f
	return f
end

function Hub.getLineOrigin(vp)
	if Hub.lineOriginMode == 2 then
		return Vector2.new(vp.X * 0.5, vp.Y * 0.5)
	elseif Hub.lineOriginMode == 3 then
		return Vector2.new(vp.X * 0.5, 6)
	end
	return Vector2.new(vp.X * 0.5, vp.Y - 4)
end

function Hub.getLineOriginName()
	if Hub.lineOriginMode == 2 then return "Mid"
	elseif Hub.lineOriginMode == 3 then return "Top" end
	return "Bot"
end

Hub.wpFile = "UniversalHub_Waypoints.json"
Hub.placeKey = tostring(game.PlaceId)
Hub.wpStore = (typeof(Hub.env.UniV11_WaypointsByPlace) == "table" and Hub.env.UniV11_WaypointsByPlace) or {}

function Hub.loadWaypointsForPlace()
	local loaded = nil
	pcall(function()
		if typeof(isfile) == "function" and typeof(readfile) == "function" and isfile(Hub.wpFile) then
			local raw = readfile(Hub.wpFile)
			if raw and raw ~= "" then
				loaded = Hub.HttpService:JSONDecode(raw)
			end
		end
	end)
	if typeof(loaded) == "table" then
		Hub.wpStore = loaded
		Hub.env.UniV11_WaypointsByPlace = loaded
	end
	local list = Hub.wpStore[Hub.placeKey]
	Hub.waypoints = (typeof(list) == "table") and list or {}
	Hub.wpStore[Hub.placeKey] = Hub.waypoints
	return Hub.waypoints
end

Hub.wpSelPlayer = nil
Hub.wpSelNpc = nil
Hub.wpNpcList = {}

function Hub.refreshWpNpcList()
	local list = {}
	local lpChar = player.Character
	local myHrp = lpChar and (lpChar:FindFirstChild("HumanoidRootPart") or lpChar:FindFirstChild("Head"))
	local myPos = myHrp and myHrp.Position
	local seen = {}
	local ok, desc = pcall(function() return workspace:GetDescendants() end)
	if ok and desc then
		for _, obj in ipairs(desc) do
			if obj:IsA("Humanoid") and obj.Health > 0 then
				local model = obj.Parent
				if model and model:IsA("Model") and model ~= lpChar and not Players:GetPlayerFromCharacter(model) and not seen[model] then
					local hrp = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
					if hrp then
						seen[model] = true
						table.insert(list, model)
					end
				end
			end
		end
	end
	table.sort(list, function(a, b)
		if myPos then
			local ah = a:FindFirstChild("HumanoidRootPart") or a:FindFirstChild("Head")
			local bh = b:FindFirstChild("HumanoidRootPart") or b:FindFirstChild("Head")
			local ad = ah and (ah.Position - myPos).Magnitude or 9e9
			local bd = bh and (bh.Position - myPos).Magnitude or 9e9
			if math.abs(ad - bd) > 1 then return ad < bd end
		end
		return tostring(a.Name) < tostring(b.Name)
	end)
	Hub.wpNpcList = list
	if Hub.wpSelNpc and not table.find(list, Hub.wpSelNpc) then
		Hub.wpSelNpc = list[1]
	elseif not Hub.wpSelNpc and #list > 0 then
		Hub.wpSelNpc = list[1]
	end
	return list
end

function Hub.cycleWpPlayer()
	local others = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then table.insert(others, p) end
	end
	table.sort(others, function(a, b) return a.Name < b.Name end)
	if #others == 0 then
		Hub.wpSelPlayer = nil
		return nil
	end
	local idx = Hub.wpSelPlayer and table.find(others, Hub.wpSelPlayer) or 0
	idx = (idx % #others) + 1
	Hub.wpSelPlayer = others[idx]
	return Hub.wpSelPlayer
end

function Hub.cycleWpNpc()
	local list = Hub.refreshWpNpcList()
	if #list == 0 then
		Hub.wpSelNpc = nil
		return nil
	end
	local idx = Hub.wpSelNpc and table.find(list, Hub.wpSelNpc) or 0
	idx = (idx % #list) + 1
	Hub.wpSelNpc = list[idx]
	return Hub.wpSelNpc
end

Hub.uiCfgFile = "UniHub_UiSelections.json"
function Hub.loadUiSelections()
	local loaded = Hub.env.UniV11_UiSelections
	pcall(function()
		if typeof(isfile) == "function" and typeof(readfile) == "function" and isfile(Hub.uiCfgFile) then
			local raw = readfile(Hub.uiCfgFile)
			if raw and raw ~= "" then
				local dec = Hub.HttpService:JSONDecode(raw)
				if typeof(dec) == "table" then loaded = dec end
			end
		end
	end)
	if typeof(loaded) == "table" then
		Hub.uiSavedCfg = loaded
		Hub.env.UniV11_UiSelections = loaded
		if loaded.autoSaveCache ~= nil then
			Hub.autoSaveCache = (loaded.autoSaveCache == true)
		end
		if loaded.tweenAllFeatures ~= nil then
			Hub.tweenAllFeatures = (loaded.tweenAllFeatures == true)
		end
		if loaded.fullbright == true then Hub.pendingRestoreFB = true end
		if loaded.noFog == true then Hub.pendingRestoreNoFog = true end
		if loaded.strongLock == true then Hub.strongLockEnabled = true end
		if loaded.wpMoveMode == "TP" or loaded.wpMoveMode == "Tween" or loaded.wpMoveMode == "Walk" then
			Hub.wpMoveMode = loaded.wpMoveMode
		end
		Hub.tweenCfg = Hub.tweenCfg or { mode = "Normal", speed = 80, flatHeight = 60 }
		if loaded.tweenMode == "Normal" or loaded.tweenMode == "Raycast" or loaded.tweenMode == "Flat" or loaded.tweenMode == "Walk" then
			Hub.tweenCfg.mode = loaded.tweenMode
		end
		if tonumber(loaded.tweenSpeed) then
			Hub.tweenCfg.speed = math.clamp(math.floor(tonumber(loaded.tweenSpeed)), 10, 500)
		end
		if Hub.tgt then
			if typeof(loaded.tgtStyle) == "string" and loaded.tgtStyle ~= "" then Hub.tgt.style = loaded.tgtStyle end
			if typeof(loaded.tgtAuto) == "string" and loaded.tgtAuto ~= "" then Hub.tgt.auto = loaded.tgtAuto end
		end
	else
		Hub.uiSavedCfg = {}
	end
	return Hub.uiSavedCfg
end

Hub.autoSaveCache = (Hub.autoSaveCache ~= false)
Hub.tweenAllFeatures = Hub.tweenAllFeatures or false

function Hub.saveUiSelections(force)
	if Hub.restoringCache and not force then return end
	if not force and Hub.autoSaveCache == false then return end
	local cfg = Hub.uiSavedCfg or {}
	cfg.autoSaveCache = (Hub.autoSaveCache ~= false)
	cfg.tweenAllFeatures = (Hub.tweenAllFeatures == true)
	cfg.wpMoveMode = (Hub.wpMoveMode == "Tween" or Hub.wpMoveMode == "Walk") and Hub.wpMoveMode or "TP"
	cfg.wpStructQuery = Hub.wpStructQuery or ""
	if Hub.tweenCfg then
		cfg.tweenMode = Hub.tweenCfg.mode or "Normal"
		cfg.tweenSpeed = math.clamp(math.floor(tonumber(Hub.tweenCfg.speed) or 80), 10, 500)
	end
	if Hub.tgt then
		cfg.tgtStyle = Hub.tgt.style or cfg.tgtStyle
		cfg.tgtAuto = Hub.tgt.auto or cfg.tgtAuto
	end
	cfg.fullbright = (Hub.fullbright == true)
	cfg.noFog = (Hub.noFog == true)
	cfg.strongLock = (Hub.strongLockEnabled == true)
	cfg.antiSit = (Hub.antiSitEnabled == true)
	cfg.espLine = (Hub.espLineEnabled == true)
	cfg.maxZoom = (Hub.maxZoomUnlocked == true)
	if Hub.farm then
		cfg.instantPrompt = (Hub.farm.instantPromptOn == true)
		cfg.autoPrompt = (Hub.farm.autoPromptOn == true)
		cfg.promptBoost = (Hub.farm.promptBoostOn == true)
		cfg.autoClickDet = (Hub.farm.autoClickDetOn == true)
	end
	if Hub.getCacheExtras then
		local okEx, ex = pcall(Hub.getCacheExtras)
		if okEx and typeof(ex) == "table" then
			for k, v in pairs(ex) do cfg[k] = v end
		end
	end
	if Hub.pin and typeof(Hub.pin.items) == "table" then
		local pins = {}
		for _, it in ipairs(Hub.pin.items) do
			if it and it.wrap and it.wrap.Parent and (it.btnName or it.action or it.wpIdx ~= nil) then
				table.insert(pins, {
					name = it.btnName or "",
					action = it.action,
					wpIdx = it.wpIdx,
					x = math.floor(it.wrap.Position.X.Offset + 0.5),
					y = math.floor(it.wrap.Position.Y.Offset + 0.5),
				})
			end
		end
		cfg.pins = pins
	end
	Hub.uiSavedCfg = cfg
	Hub.env.UniV11_UiSelections = cfg
	pcall(function()
		if typeof(writefile) == "function" then
			local encoded = Hub.HttpService:JSONEncode(cfg)
			writefile(Hub.uiCfgFile, encoded)
		end
	end)
end

Hub.loadUiSelections()
Hub.wpMoveMode = Hub.wpMoveMode or "TP"

function Hub.tpToModel(model)
	if not model then return false end
	local _, myHrp, hum = getChar()
	local target = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
	if myHrp and target then
		local destCF = target.CFrame * CFrame.new(0, 2.5, 3)
		if (Hub.wpMoveMode == "Tween" or Hub.wpMoveMode == "Walk" or Hub.tweenAllFeatures) and Hub.tweenMoveTo then
			task.spawn(function()
				pcall(function()
					if hum and hum.Sit then hum.Sit = false end
				end)
				Hub.tweenMoveTo(myHrp, destCF.Position)
			end)
		else
			pcall(function()
				if hum and hum.Sit then hum.Sit = false end
				myHrp.CFrame = destCF
				myHrp.AssemblyLinearVelocity = Vector3.zero
			end)
		end
		return true
	end
	return false
end

function Hub.saveWaypointsConfig()
	Hub.wpStore[Hub.placeKey] = Hub.waypoints
	Hub.env.UniV11_WaypointsByPlace = Hub.wpStore
	local savedFile = false
	pcall(function()
		if typeof(writefile) == "function" then
			local encoded = Hub.HttpService:JSONEncode(Hub.wpStore)
			writefile(Hub.wpFile, encoded)
			savedFile = true
		end
	end)
	return savedFile
end

-- Persistent Notes (auto-saves to UniversalHub_Notes.json when supported + Hub.env)
Hub.noteFile = "UniversalHub_Notes.json"
Hub.notes = (typeof(Hub.env.UniV11_Notes) == "table" and Hub.env.UniV11_Notes) or {}

function Hub.loadNotes()
	local loaded = nil
	pcall(function()
		if typeof(isfile) == "function" and typeof(readfile) == "function" and isfile(Hub.noteFile) then
			local raw = readfile(Hub.noteFile)
			if raw and raw ~= "" then
				loaded = Hub.HttpService:JSONDecode(raw)
			end
		end
	end)
	if typeof(loaded) == "table" then
		Hub.notes = loaded
		Hub.env.UniV11_Notes = loaded
	end
	return Hub.notes
end

function Hub.saveNotes()
	Hub.env.UniV11_Notes = Hub.notes
	local savedFile = false
	pcall(function()
		if typeof(writefile) == "function" then
			local encoded = Hub.HttpService:JSONEncode(Hub.notes)
			writefile(Hub.noteFile, encoded)
			savedFile = true
		end
	end)
	return savedFile
end

Hub.funSavedFile = "UniHub_FunSavedIds.json"
function Hub.loadFunSavedIds()
	local loaded = nil
	pcall(function()
		if typeof(isfile) == "function" and typeof(readfile) == "function" and isfile(Hub.funSavedFile) then
			local raw = readfile(Hub.funSavedFile)
			if raw and raw ~= "" then
				loaded = Hub.HttpService:JSONDecode(raw)
			end
		end
	end)
	if typeof(loaded) == "table" then
		Hub.funSavedIds = loaded
		Hub.env.UniV11_FunSavedIds = loaded
	elseif typeof(Hub.env.UniV11_FunSavedIds) == "table" then
		Hub.funSavedIds = Hub.env.UniV11_FunSavedIds
	else
		Hub.funSavedIds = Hub.funSavedIds or {}
	end
	return Hub.funSavedIds
end

function Hub.saveFunSavedIds()
	Hub.env.UniV11_FunSavedIds = Hub.funSavedIds or {}
	local savedFile = false
	pcall(function()
		if typeof(writefile) == "function" then
			local encoded = Hub.HttpService:JSONEncode(Hub.funSavedIds or {})
			writefile(Hub.funSavedFile, encoded)
			savedFile = true
		end
	end)
	return savedFile
end

Hub.loadNotes()

function Hub.createWaypoint(nameText)
	local _, hrp = getChar()
	if not hrp then return false end
	local cleanName = tostring(nameText or ""):match("^%s*(.-)%s*$")
	if cleanName == "" then
		cleanName = "WP " .. tostring(#Hub.waypoints + 1)
	end
	local p = hrp.Position
	table.insert(Hub.waypoints, {
		name = cleanName,
		x = math.floor(p.X * 10 + 0.5) / 10,
		y = math.floor(p.Y * 10 + 0.5) / 10,
		z = math.floor(p.Z * 10 + 0.5) / 10,
	})
	Hub.saveWaypointsConfig()
	return true
end

function Hub.tpWaypoint(idx)
	local wp = Hub.waypoints[idx]
	local _, hrp, hum = getChar()
	if wp and hrp and wp.x and wp.y and wp.z then
		local destPos = Vector3.new(wp.x, wp.y, wp.z)
		if (Hub.wpMoveMode == "Tween" or Hub.wpMoveMode == "Walk" or Hub.tweenAllFeatures) and Hub.tweenMoveTo then
			task.spawn(function()
				pcall(function()
					if hum and hum.Sit then hum.Sit = false end
				end)
				Hub.tweenMoveTo(hrp, destPos)
			end)
		else
			pcall(function()
				if hum and hum.Sit then hum.Sit = false end
				hrp.CFrame = CFrame.new(destPos)
				hrp.AssemblyLinearVelocity = Vector3.zero
			end)
		end
		return true
	end
	return false
end

function Hub.deleteWaypoint(idx)
	if Hub.waypoints[idx] then
		table.remove(Hub.waypoints, idx)
		Hub.saveWaypointsConfig()
		return true
	end
	return false
end

function Hub.copyWaypoints()
	local lines = { "PlaceId: " .. Hub.placeKey }
	for i, wp in ipairs(Hub.waypoints) do
		table.insert(lines, string.format("%d. %s (%.1f, %.1f, %.1f)", i, tostring(wp.name or "WP"), wp.x or 0, wp.y or 0, wp.z or 0))
	end
	Hub.copyText(table.concat(lines, "\n"))
end

Hub.loadWaypointsForPlace()

function Hub.setZoomUnlock(on)
	Hub.maxZoomUnlocked = on
	pcall(function()
		if on then
			if Hub.origMaxZoom == nil then Hub.origMaxZoom = player.CameraMaxZoomDistance end
			player.CameraMaxZoomDistance = 1200
		elseif Hub.origMaxZoom ~= nil then
			player.CameraMaxZoomDistance = Hub.origMaxZoom
		end
	end)
end

function Hub.captureCamDefaults()
	pcall(function()
		if Hub.origMaxZoom == nil then Hub.origMaxZoom = player.CameraMaxZoomDistance end
		if Hub.origMinZoom == nil then Hub.origMinZoom = player.CameraMinZoomDistance end
		if Hub.origCamMode == nil then Hub.origCamMode = player.CameraMode end
	end)
end

function Hub.applyCamZoomDist(dist)
	dist = math.clamp(math.floor(tonumber(dist) or Hub.camZoomDist or 14), 2, 200)
	Hub.camZoomDist = dist
	pcall(function()
		local char = player.Character
		local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
		if Hub.camViewMode == 3 and camera and head then
			local look = camera.CFrame.LookVector
			local focusPos = head.Position
			camera.CFrame = CFrame.new(focusPos - look * dist, focusPos)
		end
	end)
end

function Hub.rotateCamYaw(deltaDeg)
	Hub.camYawOffset = (Hub.camYawOffset + deltaDeg) % 360
	pcall(function()
		if not camera then return end
		local char = player.Character
		local focus = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
		if Hub.camViewMode == 3 and focus then
			local offset = camera.CFrame.Position - focus.Position
			local rot = CFrame.Angles(0, math.rad(deltaDeg), 0)
			local newPos = focus.Position + rot:VectorToWorldSpace(offset)
			camera.CFrame = CFrame.new(newPos, focus.Position)
		else
			camera.CFrame = camera.CFrame * CFrame.Angles(0, math.rad(deltaDeg), 0)
		end
	end)
end

function Hub.setCamViewMode(mode)
	Hub.captureCamDefaults()
	Hub.camViewMode = mode
	pcall(function()
		if mode == 1 then
			player.CameraMode = Enum.CameraMode.LockFirstPerson
			player.CameraMinZoomDistance = 0.5
			player.CameraMaxZoomDistance = 0.5
		elseif mode == 3 then
			player.CameraMode = Enum.CameraMode.Classic
			player.CameraMinZoomDistance = 1
			player.CameraMaxZoomDistance = Hub.maxZoomUnlocked and 1200 or math.max(Hub.origMaxZoom or 128, 128)
			Hub.applyCamZoomDist(Hub.camZoomDist)
		else
			if Hub.origCamMode ~= nil then player.CameraMode = Hub.origCamMode end
			if Hub.origMinZoom ~= nil then player.CameraMinZoomDistance = Hub.origMinZoom end
			if Hub.origMaxZoom ~= nil then player.CameraMaxZoomDistance = Hub.maxZoomUnlocked and 1200 or Hub.origMaxZoom end
			Hub.camYawOffset = 0
		end
	end)
end

-- Target Behind: stick behind target. Auto: Random / Lowest / Nearest / Farthest (switches on death)
Hub.tgt = {
	enabled = false, spam = false, name = "Auto", npcName = nil, npcModel = nil, auto = "Random", move = "Teleport", style = "Behind",
	dist = 5, height = 2, flySpeed = 90, orbitSpeed = 3, current = nil, conns = {},
}
Hub.tgtStyleLabel = { Behind = "Behind", Above = "Above", Below = "Below", Orbit = "Orbit" }
Hub.tgtStyleOptions = {
	{ text = "Behind", value = "Behind" },
	{ text = "Above", value = "Above" },
	{ text = "Below", value = "Below" },
	{ text = "Orbit (Rotate)", value = "Orbit" },
}
Hub.tgtAutoLabel = { Off = "Off", Random = "Random", Weakest = "Lowest HP", Nearest = "Nearest", Farthest = "Farthest" }
Hub.tgtAutoOptions = {
	{ text = "Off (selected player only)", value = "Off" },
	{ text = "Random", value = "Random" },
	{ text = "Lowest HP", value = "Weakest" },
	{ text = "Nearest", value = "Nearest" },
	{ text = "Farthest", value = "Farthest" },
}
Hub.tgtMoveLabel = { Teleport = "Teleport", Fly = "Fly" }
Hub.tgtMoveOptions = {
	{ text = "Teleport (instant)", value = "Teleport" },
	{ text = "Fly (smooth to target)", value = "Fly" },
}

-- Player list for dropdown (first row is the default option)
function Hub.playerOptions(firstText, firstValue)
	local list = { { text = firstText, value = firstValue } }
	for _, p in ipairs(getOtherPlayers()) do
		local t = (p.DisplayName ~= p.Name) and (p.DisplayName .. " (@" .. p.Name .. ")") or p.Name
		table.insert(list, { text = t, value = p.Name })
	end
	return list
end

function Hub.tgtValidNpc(m)
	if not m or not m:IsA("Model") or not m.Parent then return false end
	if Players:GetPlayerFromCharacter(m) then return false end
	local hum = m:FindFirstChildOfClass("Humanoid")
	local root = m:FindFirstChild("HumanoidRootPart")
	return hum ~= nil and hum.Health > 0 and root ~= nil
end

function Hub.npcOptions(firstText, firstValue)
	local list = { { text = firstText, value = firstValue } }
	local _, myHrp = getChar()
	local found = {}
	local seenNames = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Humanoid") and d.Health > 0 then
			local m = d.Parent
			if m and m:IsA("Model") and not Players:GetPlayerFromCharacter(m) then
				local root = m:FindFirstChild("HumanoidRootPart")
				if root and not seenNames[m.Name] then
					seenNames[m.Name] = true
					local dist = myHrp and math.floor((root.Position - myHrp.Position).Magnitude) or 0
					table.insert(found, { name = m.Name, dist = dist })
				end
			end
		end
	end
	table.sort(found, function(a, b) return a.dist < b.dist end)
	for i = 1, math.min(#found, 60) do
		local e = found[i]
		table.insert(list, { text = e.name .. " (" .. tostring(e.dist) .. "m)", value = e.name })
	end
	return list
end

function Hub.tgtValid(p)
	if not p or p == player or not p.Parent then return false end
	local c = p.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart")
	return hum ~= nil and hum.Health > 0 and root ~= nil
end

-- Select target based on Auto mode
function Hub.tgtPickAuto()
	local S = Hub.tgt
	local cand = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if Hub.tgtValid(p) then table.insert(cand, p) end
	end
	if #cand == 0 then return nil end
	local _, myHrp = getChar()
	if S.auto == "Random" or not myHrp then
		return cand[math.random(1, #cand)]
	end
	local best, bestV
	for _, p in ipairs(cand) do
		local hum = p.Character:FindFirstChildOfClass("Humanoid")
		local root = p.Character:FindFirstChild("HumanoidRootPart")
		local v
		if S.auto == "Weakest" then
			v = hum.Health
		elseif S.auto == "Nearest" then
			v = (root.Position - myHrp.Position).Magnitude
		elseif S.auto == "Farthest" then
			v = -(root.Position - myHrp.Position).Magnitude
		end
		if v and (not bestV or v < bestV) then best, bestV = p, v end
	end
	return best
end

function Hub.tgtPick()
	local S = Hub.tgt
	if S.name ~= "Auto" then
		local p = Players:FindFirstChild(S.name)
		if p then
			return Hub.tgtValid(p) and p or nil -- manually selected: wait for respawn
		end
		S.name = "Auto" -- selected player left the game
	end
	if S.auto == "Off" then return nil end
	return Hub.tgtPickAuto()
end

-- Find HumanoidRootPart of the current target (NPC or Player)
function Hub.tgtResolve()
	local S = Hub.tgt
	if S.npcName and S.npcName ~= "" then
		if not Hub.tgtValidNpc(S.npcModel) or S.npcModel.Name ~= S.npcName then
			local _, myHrp = getChar()
			local best, bestD
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("Humanoid") and d.Health > 0 then
					local m = d.Parent
					if m and m.Name == S.npcName and Hub.tgtValidNpc(m) then
						local root = m:FindFirstChild("HumanoidRootPart")
						local dist = myHrp and (root.Position - myHrp.Position).Magnitude or 0
						if not bestD or dist < bestD then best, bestD = m, dist end
					end
				end
			end
			S.npcModel = best
		end
		return S.npcModel and S.npcModel:FindFirstChild("HumanoidRootPart")
	end
	local prev = S.current
	if S.name ~= "Auto" or not Hub.tgtValid(S.current) then
		S.current = Hub.tgtPick()
	end
	if S.current ~= prev and Hub.refreshUi then pcall(Hub.refreshUi) end
	local cur = S.current
	return cur and cur.Character and cur.Character:FindFirstChild("HumanoidRootPart")
end

-- Destination position by style: Behind / Above / Below / Orbit
function Hub.tgtGoal(tr)
	local S = Hub.tgt
	if S.style == "Above" then
		return tr.Position + Vector3.new(0, S.dist, 0)
	elseif S.style == "Below" then
		return tr.Position - Vector3.new(0, S.dist, 0)
	elseif S.style == "Orbit" then
		local a = os.clock() * S.orbitSpeed
		return tr.Position + Vector3.new(math.cos(a) * S.dist, S.height, math.sin(a) * S.dist)
	end
	return (tr.CFrame * CFrame.new(0, S.height, S.dist)).Position -- Behind: local +Z = behind target
end

-- Build CFrame facing target: Above locks looking down, Below locks looking up
function Hub.tgtApplyLook(myHrp, myHum, pos, tr)
	local S = Hub.tgt
	if S.style == "Above" or S.style == "Below" then
		if myHum.AutoRotate then
			S.autoRot = true
			myHum.AutoRotate = false
		end
		local fwd = Vector3.new(tr.CFrame.LookVector.X, 0, tr.CFrame.LookVector.Z)
		if fwd.Magnitude < 0.01 then fwd = Vector3.new(0, 0, -1) else fwd = fwd.Unit end
		local dir = tr.Position - pos
		if dir.Magnitude > 0.05 then
			myHrp.CFrame = CFrame.lookAt(pos, tr.Position, fwd)
		else
			myHrp.CFrame = CFrame.new(pos) * (tr.CFrame - tr.CFrame.Position)
		end
		local cam = workspace.CurrentCamera
		if cam and (tr.Position - cam.CFrame.Position).Magnitude > 0.2 then
			cam.CFrame = CFrame.lookAt(cam.CFrame.Position, tr.Position)
		end
	else
		local look = Vector3.new(tr.Position.X, pos.Y, tr.Position.Z)
		if (look - pos).Magnitude > 0.05 then
			myHrp.CFrame = CFrame.lookAt(pos, look)
		else
			myHrp.CFrame = CFrame.new(pos) * (tr.CFrame - tr.CFrame.Position)
		end
	end
	myHrp.AssemblyLinearVelocity = Vector3.zero
	myHrp.AssemblyAngularVelocity = Vector3.zero
end

-- Normal mode: Teleport or fly to target while always facing it
function Hub.tgtStep(dt)
	local S = Hub.tgt
	if not S.enabled or S.spam then return end
	dt = dt or (1 / 60)
	local _, myHrp, myHum = getChar()
	if not myHrp or not myHum or myHum.Health <= 0 then return end

	local tr = Hub.tgtResolve()
	if not tr then return end

	local goal = Hub.tgtGoal(tr)
	local newPos = goal
	if S.move == "Fly" then
		local here = myHrp.Position
		local delta = goal - here
		local d = delta.Magnitude
		if d > 0.05 then
			local stepLen = math.max(S.flySpeed * dt, d * math.clamp(dt * 8, 0, 1))
			if stepLen < d then newPos = here + delta.Unit * stepLen end
		end
	end

	Hub.tgtApplyLook(myHrp, myHum, newPos, tr)
end

-- Spam TP: continuous teleport at 3 ticks per frame, locked facing target with zero velocity
function Hub.tgtSpamStep()
	local S = Hub.tgt
	if not (S.enabled and S.spam) then return end
	local _, myHrp, myHum = getChar()
	if not myHrp or not myHum or myHum.Health <= 0 then return end
	local tr = Hub.tgtResolve()
	if not tr then return end

	if myHum.AutoRotate then
		S.autoRot = true
		myHum.AutoRotate = false -- prevent Humanoid from rotating the character away
	end

	Hub.tgtApplyLook(myHrp, myHum, Hub.tgtGoal(tr), tr)
end

function Hub.tgtSetEnabled(on, spam)
	local S = Hub.tgt
	if S.autoRot then
		S.autoRot = false
		local _, _, h = getChar()
		if h then h.AutoRotate = true end
	end
	S.enabled = on and true or false
	S.spam = (on and spam) and true or false
	S.current = nil
	for _, c in ipairs(S.conns) do c:Disconnect() end
	S.conns = {}
	if S.enabled then
		if S.spam then
			table.insert(S.conns, RunService.Stepped:Connect(Hub.tgtSpamStep))
			table.insert(S.conns, RunService.Heartbeat:Connect(Hub.tgtSpamStep))
			table.insert(S.conns, RunService.RenderStepped:Connect(Hub.tgtSpamStep))
		else
			table.insert(S.conns, RunService.Heartbeat:Connect(Hub.tgtStep))
		end
	end
end

-- ================== SHADER (Peak Chill Shader & Weather Suite) ==================
Hub.shWeatherLabel = { Rain = "Rain", Snow = "Snow", Cherry = "Cherry", Wind = "Wind", Storm = "Storm", Heliopolis = "Helio", Nullscapes = "Nullscape", Moon = "Moon" }

function Hub.shaderLoad()
	if Hub.shader then return Hub.shader end
	-- Source: PEAK CHILL SHADER & WEATHER SUITE V9.1 (original GUI removed, controlled via hub Shader tab)
	local origQuality
	pcall(function() origQuality = settings().Rendering.QualityLevel end)
	local Config = {
		Time = "15:50",
		TimeFlowSpeed = 0,
		NightBlurSize = 4.5,
		EnableVolumetricBeams = true,
		EnableDepthOfField = true,
		EnableDynamicExposure = true,
		EnablePollenMotes = true,
		EnableWaterEnhancement = true,
		IndoorOcclusionCheck = true,
		PerformanceMode = false,
		MaxPooledBeams = 18,
		RaycastsPerFrame = 3,
		BeamFadeSpeed = 6,
		UIToggleKey = Enum.KeyCode.RightShift,

		NullscapeMusicId = "rbxassetid://121061799602380",
		NullscapeStartDelay = 1.2,

		HeliopolisClockTime = 16.8,
		HeliopolisMusicId = "rbxassetid://116072294638509",
		HeliopolisMusicVolume = 0.65,
		ToxicBlurSize = 3.2,
		EnableSoftSkyFlash = true,
		SkyFlashIntervalMin = 3.5,
		SkyFlashIntervalMax = 7.5,

		RainSoundId = "rbxassetid://9112854440",
		WindCandidateIds = {
			"rbxassetid://5516579371",
			"rbxassetid://9112791126",
			"rbxassetid://184352854",
		},
	}

	local Players = game:GetService("Players")
	local Lighting = game:GetService("Lighting")
	local RunService = game:GetService("RunService")
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")
	local SoundService = game:GetService("SoundService")
	local Terrain = workspace:FindFirstChildOfClass("Terrain")
	local LocalPlayer = Players.LocalPlayer

	local env = (getgenv and getgenv()) or _G
	for _, fn in ipairs({
		"_ChillAestheticCleanup", "_HeliopolisCleanup", "_NullscapeCleanup",
		"_GTA6MCCleanup", "_RealismApexCleanup", "_RealismUltraCleanup",
		"_Realism4KCleanup", "_EtheriaCleanup", "_PeakMasterCleanup",
		"_Peak8AMCleanup", "_Chill8AMCleanup", "_Chill530Cleanup",
		"_Chill4PMCleanup", "_Chill4KCleanup", "_GTA6ShaderCleanup",
		"_UltraRTXCleanup"
	}) do
		if env[fn] then pcall(env[fn]) end
	end

	-- Keep original lighting/quality untouched until Light FX is explicitly turned ON

	local SunsetCFG = {
		ClockTime = 17.25, Brightness = 4.4,
		Ambient = Color3.fromRGB(22, 22, 36), OutdoorAmbient = Color3.fromRGB(70, 72, 102),
		ColorShift_Top = Color3.fromRGB(255, 214, 165), ColorShift_Bottom = Color3.fromRGB(62, 68, 112),
		Exposure = -0.06, AtmoDensity = 0.30, AtmoColor = Color3.fromRGB(224, 214, 238),
		AtmoDecay = Color3.fromRGB(168, 114, 162), AtmoGlare = 0.45, AtmoHaze = 1.45,
		BloomInt = 0.25, BloomSize = 20, BloomThresh = 1.38,
		CCBright = 0.015, CCContrast = 0.28, CCSat = 0.24, CCTint = Color3.fromRGB(255, 245, 234),
		SunInt = 0.60,
	}

	local NullCFG = {
		ClockTime = 17.15, Brightness = 5.2,
		Ambient = Color3.fromRGB(16, 18, 26), OutdoorAmbient = Color3.fromRGB(62, 68, 88),
		ColorShift_Top = Color3.fromRGB(245, 248, 255), ColorShift_Bottom = Color3.fromRGB(48, 54, 76),
		Exposure = 0.08, AtmoDensity = 0.36, AtmoColor = Color3.fromRGB(215, 222, 242),
		AtmoDecay = Color3.fromRGB(74, 80, 106), AtmoGlare = 0.85, AtmoHaze = 1.85,
		BloomInt = 0.85, BloomSize = 46, BloomThresh = 0.94,
		CCBright = 0.04, CCContrast = 0.36, CCSat = -0.78, CCTint = Color3.fromRGB(232, 238, 255),
		SunInt = 0.85,
	}

	local Keyframes = {
		{ Hour = 0.0, Brightness = 1.38, ExposureCompensation = -0.06, ShadowSoftness = 0.42, NightBlur = 0.75, Ambient = Color3.fromRGB(32, 36, 56), OutdoorAmbient = Color3.fromRGB(58, 66, 94), ColorShift_Top = Color3.fromRGB(115, 142, 204), ColorShift_Bottom = Color3.fromRGB(26, 30, 48), Atmo = { Density = 0.30, Offset = 0.25, Color = Color3.fromRGB(80, 96, 136), Decay = Color3.fromRGB(36, 42, 70), Glare = 0.24, Haze = 1.75 }, SunRays = { Base = 0.08, Boost = 0.13, Spread = 0.78 }, Bloom = { Intensity = 0.40, Size = 30, Threshold = 1.06 }, CC = { Brightness = -0.02, Contrast = 0.23, Saturation = 0.08, Tint = Color3.fromRGB(198, 212, 244) }, DOF = { Far = 0.17, Focus = 60, Radius = 44 }, BeamColor = Color3.fromRGB(145, 174, 236), BeamStrength = 0.40, CloudColor = Color3.fromRGB(92, 106, 144), MoteColor = Color3.fromRGB(165, 195, 245) },
		{ Hour = 3.6, Brightness = 1.80, ExposureCompensation = 0.04, ShadowSoftness = 0.40, NightBlur = 0, Ambient = Color3.fromRGB(48, 54, 86), OutdoorAmbient = Color3.fromRGB(88, 98, 136), ColorShift_Top = Color3.fromRGB(150, 175, 228), ColorShift_Bottom = Color3.fromRGB(42, 48, 76), Atmo = { Density = 0.29, Offset = 0.26, Color = Color3.fromRGB(128, 148, 192), Decay = Color3.fromRGB(64, 72, 114), Glare = 0.36, Haze = 1.65 }, SunRays = { Base = 0.12, Boost = 0.16, Spread = 0.82 }, Bloom = { Intensity = 0.42, Size = 32, Threshold = 1.08 }, CC = { Brightness = 0.01, Contrast = 0.20, Saturation = 0.12, Tint = Color3.fromRGB(224, 234, 255) }, DOF = { Far = 0.15, Focus = 64, Radius = 48 }, BeamColor = Color3.fromRGB(172, 198, 250), BeamStrength = 0.50, CloudColor = Color3.fromRGB(135, 150, 186), MoteColor = Color3.fromRGB(190, 215, 255) },
		{ Hour = 6.8, Brightness = 3.55, ExposureCompensation = -0.04, ShadowSoftness = 0.34, NightBlur = 0, Ambient = Color3.fromRGB(76, 72, 104), OutdoorAmbient = Color3.fromRGB(178, 156, 144), ColorShift_Top = Color3.fromRGB(255, 224, 184), ColorShift_Bottom = Color3.fromRGB(108, 114, 158), Atmo = { Density = 0.27, Offset = 0.24, Color = Color3.fromRGB(248, 222, 198), Decay = Color3.fromRGB(148, 134, 178), Glare = 0.80, Haze = 1.55 }, SunRays = { Base = 0.26, Boost = 0.32, Spread = 0.92 }, Bloom = { Intensity = 0.42, Size = 30, Threshold = 1.16 }, CC = { Brightness = 0.015, Contrast = 0.24, Saturation = 0.22, Tint = Color3.fromRGB(255, 246, 234) }, DOF = { Far = 0.13, Focus = 65, Radius = 48 }, BeamColor = Color3.fromRGB(255, 232, 184), BeamStrength = 1.05, CloudColor = Color3.fromRGB(255, 238, 224), MoteColor = Color3.fromRGB(255, 238, 200) },
		{ Hour = 12.5, Brightness = 3.85, ExposureCompensation = -0.14, ShadowSoftness = 0.24, NightBlur = 0, Ambient = Color3.fromRGB(78, 86, 114), OutdoorAmbient = Color3.fromRGB(166, 170, 174), ColorShift_Top = Color3.fromRGB(255, 248, 234), ColorShift_Bottom = Color3.fromRGB(118, 134, 172), Atmo = { Density = 0.21, Offset = 0.26, Color = Color3.fromRGB(234, 236, 240), Decay = Color3.fromRGB(158, 166, 198), Glare = 0.52, Haze = 1.25 }, SunRays = { Base = 0.20, Boost = 0.24, Spread = 0.84 }, Bloom = { Intensity = 0.30, Size = 24, Threshold = 1.32 }, CC = { Brightness = 0.01, Contrast = 0.24, Saturation = 0.16, Tint = Color3.fromRGB(255, 252, 248) }, DOF = { Far = 0.10, Focus = 70, Radius = 55 }, BeamColor = Color3.fromRGB(255, 248, 224), BeamStrength = 0.82, CloudColor = Color3.fromRGB(255, 252, 250), MoteColor = Color3.fromRGB(255, 248, 224) },
		{ Hour = 15.85, Brightness = 4.00, ExposureCompensation = -0.06, ShadowSoftness = 0.32, NightBlur = 0, Ambient = Color3.fromRGB(70, 66, 96), OutdoorAmbient = Color3.fromRGB(182, 158, 140), ColorShift_Top = Color3.fromRGB(255, 216, 174), ColorShift_Bottom = Color3.fromRGB(98, 94, 146), Atmo = { Density = 0.27, Offset = 0.25, Color = Color3.fromRGB(246, 214, 190), Decay = Color3.fromRGB(148, 120, 162), Glare = 0.78, Haze = 1.50 }, SunRays = { Base = 0.26, Boost = 0.32, Spread = 0.92 }, Bloom = { Intensity = 0.40, Size = 30, Threshold = 1.18 }, CC = { Brightness = 0.015, Contrast = 0.25, Saturation = 0.22, Tint = Color3.fromRGB(255, 244, 230) }, DOF = { Far = 0.14, Focus = 65, Radius = 48 }, BeamColor = Color3.fromRGB(255, 226, 170), BeamStrength = 1.02, CloudColor = Color3.fromRGB(255, 236, 218), MoteColor = Color3.fromRGB(255, 236, 194) },
		{ Hour = 17.4, Brightness = 4.20, ExposureCompensation = -0.10, ShadowSoftness = 0.38, NightBlur = 0, Ambient = Color3.fromRGB(64, 54, 86), OutdoorAmbient = Color3.fromRGB(188, 138, 112), ColorShift_Top = Color3.fromRGB(255, 184, 128), ColorShift_Bottom = Color3.fromRGB(88, 76, 128), Atmo = { Density = 0.30, Offset = 0.22, Color = Color3.fromRGB(255, 194, 152), Decay = Color3.fromRGB(136, 98, 142), Glare = 0.92, Haze = 1.75 }, SunRays = { Base = 0.30, Boost = 0.35, Spread = 0.96 }, Bloom = { Intensity = 0.48, Size = 34, Threshold = 1.10 }, CC = { Brightness = 0.01, Contrast = 0.28, Saturation = 0.26, Tint = Color3.fromRGB(255, 236, 214) }, DOF = { Far = 0.16, Focus = 60, Radius = 45 }, BeamColor = Color3.fromRGB(255, 202, 138), BeamStrength = 1.12, CloudColor = Color3.fromRGB(255, 212, 184), MoteColor = Color3.fromRGB(255, 216, 164) },
		{ Hour = 22.0, Brightness = 1.55, ExposureCompensation = -0.02, ShadowSoftness = 0.42, NightBlur = 0.55, Ambient = Color3.fromRGB(38, 44, 68), OutdoorAmbient = Color3.fromRGB(70, 80, 114), ColorShift_Top = Color3.fromRGB(128, 156, 216), ColorShift_Bottom = Color3.fromRGB(32, 38, 58), Atmo = { Density = 0.29, Offset = 0.26, Color = Color3.fromRGB(98, 118, 162), Decay = Color3.fromRGB(46, 54, 86), Glare = 0.28, Haze = 1.70 }, SunRays = { Base = 0.10, Boost = 0.14, Spread = 0.78 }, Bloom = { Intensity = 0.42, Size = 31, Threshold = 1.06 }, CC = { Brightness = -0.01, Contrast = 0.22, Saturation = 0.10, Tint = Color3.fromRGB(210, 224, 250) }, DOF = { Far = 0.16, Focus = 62, Radius = 46 }, BeamColor = Color3.fromRGB(156, 186, 245), BeamStrength = 0.44, CloudColor = Color3.fromRGB(108, 124, 162), MoteColor = Color3.fromRGB(174, 204, 250) },
		{ Hour = 24.0, Brightness = 1.38, ExposureCompensation = -0.06, ShadowSoftness = 0.42, NightBlur = 0.75, Ambient = Color3.fromRGB(32, 36, 56), OutdoorAmbient = Color3.fromRGB(58, 66, 94), ColorShift_Top = Color3.fromRGB(115, 142, 204), ColorShift_Bottom = Color3.fromRGB(26, 30, 48), Atmo = { Density = 0.30, Offset = 0.25, Color = Color3.fromRGB(80, 96, 136), Decay = Color3.fromRGB(36, 42, 70), Glare = 0.24, Haze = 1.75 }, SunRays = { Base = 0.08, Boost = 0.13, Spread = 0.78 }, Bloom = { Intensity = 0.40, Size = 30, Threshold = 1.06 }, CC = { Brightness = -0.02, Contrast = 0.23, Saturation = 0.08, Tint = Color3.fromRGB(198, 212, 244) }, DOF = { Far = 0.17, Focus = 60, Radius = 44 }, BeamColor = Color3.fromRGB(145, 174, 236), BeamStrength = 0.40, CloudColor = Color3.fromRGB(92, 106, 144), MoteColor = Color3.fromRGB(165, 195, 245) },
	}

	local function parseTimeInput(val)
		if type(val) == "number" then return val % 24 end
		if type(val) == "string" then
			local h, m = val:match("^%s*(%d+)%s*:%s*(%d+)%s*$")
			if h and m then
				local hn, mn = tonumber(h), tonumber(m)
				if hn and mn and mn < 60 then return (hn + mn / 60) % 24 end
			end
			local num = tonumber(val)
			if num then return num % 24 end
		end
		return nil
	end

	local function formatClockTime(ct)
		local totalMins = math.floor((ct % 24) * 60 + 0.5) % (24 * 60)
		return string.format("%02d:%02d", math.floor(totalMins / 60), totalMins % 60)
	end

	local function lerpNum(a, b, t) return a + (b - a) * t end
	local function smoothStep(t) return t * t * (3 - 2 * t) end

	local function parseHexColor(hexStr)
		if type(hexStr) ~= "string" then return nil end
		local clean = hexStr:gsub("^%s*#?", "")
		if #clean == 6 and clean:match("^%x+$") then
			return Color3.fromRGB(tonumber(clean:sub(1, 2), 16), tonumber(clean:sub(3, 4), 16), tonumber(clean:sub(5, 6), 16))
		end
		return nil
	end

	local function colorToHex(c)
		return string.format("#%02X%02X%02X",
			math.clamp(math.floor(c.R * 255 + 0.5), 0, 255),
			math.clamp(math.floor(c.G * 255 + 0.5), 0, 255),
			math.clamp(math.floor(c.B * 255 + 0.5), 0, 255))
	end

	local function evaluateLightingAtTime(clockTime)
		local ct = clockTime % 24
		local k1, k2 = Keyframes[1], Keyframes[#Keyframes]
		for i = 1, #Keyframes - 1 do
			if ct >= Keyframes[i].Hour and ct <= Keyframes[i + 1].Hour then
				k1, k2 = Keyframes[i], Keyframes[i + 1]
				break
			end
		end
		local span = k2.Hour - k1.Hour
		local t = smoothStep(math.clamp((span > 0) and ((ct - k1.Hour) / span) or 0, 0, 1))
		return {
			ClockTime = ct,
			Brightness = lerpNum(k1.Brightness, k2.Brightness, t),
			ExposureCompensation = lerpNum(k1.ExposureCompensation, k2.ExposureCompensation, t),
			ShadowSoftness = lerpNum(k1.ShadowSoftness, k2.ShadowSoftness, t),
			NightBlur = lerpNum(k1.NightBlur, k2.NightBlur, t) * (Config.NightBlurSize or 4.5),
			Ambient = k1.Ambient:Lerp(k2.Ambient, t),
			OutdoorAmbient = k1.OutdoorAmbient:Lerp(k2.OutdoorAmbient, t),
			ColorShift_Top = k1.ColorShift_Top:Lerp(k2.ColorShift_Top, t),
			ColorShift_Bottom = k1.ColorShift_Bottom:Lerp(k2.ColorShift_Bottom, t),
			Atmo = {
				Density = lerpNum(k1.Atmo.Density, k2.Atmo.Density, t),
				Offset = lerpNum(k1.Atmo.Offset, k2.Atmo.Offset, t),
				Color = k1.Atmo.Color:Lerp(k2.Atmo.Color, t),
				Decay = k1.Atmo.Decay:Lerp(k2.Atmo.Decay, t),
				Glare = lerpNum(k1.Atmo.Glare, k2.Atmo.Glare, t),
				Haze = lerpNum(k1.Atmo.Haze, k2.Atmo.Haze, t),
			},
			SunRays = { Base = lerpNum(k1.SunRays.Base, k2.SunRays.Base, t), Boost = lerpNum(k1.SunRays.Boost, k2.SunRays.Boost, t), Spread = lerpNum(k1.SunRays.Spread, k2.SunRays.Spread, t) },
			Bloom = { Intensity = lerpNum(k1.Bloom.Intensity, k2.Bloom.Intensity, t), Size = lerpNum(k1.Bloom.Size, k2.Bloom.Size, t), Threshold = lerpNum(k1.Bloom.Threshold, k2.Bloom.Threshold, t) },
			CC = { Brightness = lerpNum(k1.CC.Brightness, k2.CC.Brightness, t), Contrast = lerpNum(k1.CC.Contrast, k2.CC.Contrast, t), Saturation = lerpNum(k1.CC.Saturation, k2.CC.Saturation, t), Tint = k1.CC.Tint:Lerp(k2.CC.Tint, t) },
			DOF = { Far = lerpNum(k1.DOF.Far, k2.DOF.Far, t), Focus = lerpNum(k1.DOF.Focus, k2.DOF.Focus, t), Radius = lerpNum(k1.DOF.Radius, k2.DOF.Radius, t) },
			BeamColor = k1.BeamColor:Lerp(k2.BeamColor, t),
			BeamStrength = lerpNum(k1.BeamStrength, k2.BeamStrength, t),
			CloudColor = k1.CloudColor:Lerp(k2.CloudColor, t),
			MoteColor = k1.MoteColor:Lerp(k2.MoteColor, t),
		}
	end

	local ShaderEnabled = false
	local TimeFlowEnabled = (Config.TimeFlowSpeed and Config.TimeFlowSpeed > 0) and true or false
	local ActiveFlowSpeed = (Config.TimeFlowSpeed and Config.TimeFlowSpeed > 0) and Config.TimeFlowSpeed or 0.08
	local PerformanceMode = Config.PerformanceMode and true or false

	local WeatherState = { Rain = false, Snow = false, Cherry = false, Wind = false, Storm = false, Heliopolis = false, Nullscapes = false, Moon = false }
	local ColorShaderState = { Enabled = false, RgbCycle = false, RgbHue = 0.52, SelectedColor = Color3.fromRGB(115, 245, 255), ApplyBeams = true, ApplyMotes = true, ApplyAtmosphere = true, ApplyTint = true }
	local GearSettings = { BrightnessScale = 1.0, ExposureOffset = 0.0, SaturationOffset = 0.0, ContrastOffset = 0.0, NightBlurScale = 1.0, WeatherBlurScale = 1.0, ParticleRateScale = 1.0, ParticleSizeScale = 1.0, BeamStrengthScale = 1.0, SunRaysScale = 1.0 }

	local DefaultClockTime = parseTimeInput(Config.Time) or 15.8333
	local CurrentClockTime = DefaultClockTime
	local ActiveState = evaluateLightingAtTime(CurrentClockTime)

	local CreatedInstances, Connections, DisabledEffects, SavedSkies, FixedFenceShadows = {}, {}, {}, {}, {}
	local SavedWater, SavedClouds = nil, nil
	local BeamPool, DebrisItems, NullShards, NullRadialPairs, NullPillarPairs = {}, {}, {}, {}, {}
	local UI = {
		Setters = setmetatable({}, { __index = function() return function() if Hub.shaderRefresh then Hub.shaderRefresh() end end end }),
		TimeBox = nil,
		PreviewSwatch = nil,
		HexBox = nil,
		MossFrame = nil,
	}

	local BeamHost, MotePart, PeFine, PeBokeh, CloudsObj
	local WeatherSkyPart, WeatherGroundPart, WeatherAirPart, HelioPart, NullMotePart, NullBeamHostPart
	local RainEmitter, RainNearEmitter, RainFarEmitter, RainMistEmitter, RainSplashEmitter, RainRippleEmitter
	local SnowEmitterA, SnowEmitterB, SnowSparkleEmitter
	local CherryEmitterA, CherryEmitterB, CherryGlowEmitter, CherryGroundEmitter
	local WindEmitter, WindLeafEmitter, HelioAshEmitter, HelioStreakEmitter
	local RainSound, WindSound, WindHowlSound, SnowSound, HelioMusicSound, NullMusicSound
	local WindEQ, WindReverb, WindHowlEQ, WindHowlReverb, SnowEQ, SnowReverb

	local NullStartTime, NullMorphAlpha, NullCurrentExp, NullLastBeamUpdate = 0, 0, SunsetCFG.Exposure, 0
	local ScanCursor, GroundTick, RoofCheckTick, IsUnderRoof, SkyFlashTimer, SkyFlashIntensity, Alive = 1, 0, 0, false, 2.4, 0, true

	local OriginalLighting = {
		ClockTime = Lighting.ClockTime, GeographicLatitude = Lighting.GeographicLatitude,
		Brightness = Lighting.Brightness, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
		ColorShift_Top = Lighting.ColorShift_Top, ColorShift_Bottom = Lighting.ColorShift_Bottom,
		EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale, EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
		GlobalShadows = Lighting.GlobalShadows,
	}
	pcall(function()
		OriginalLighting.ExposureCompensation = Lighting.ExposureCompensation
		OriginalLighting.ShadowSoftness = Lighting.ShadowSoftness
	end)

	local function make(className, parent)
		local obj = Instance.new(className)
		obj:SetAttribute("__ChillShader", true)
		obj.Parent = parent
		CreatedInstances[#CreatedInstances + 1] = obj
		return obj
	end

	local function trackConn(conn)
		Connections[#Connections + 1] = conn
		return conn
	end

	local function fixThinFenceShadows()
		if #FixedFenceShadows > 0 then return end
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("BasePart") and obj.CastShadow then
				local s = obj.Size
				if math.min(s.X, s.Y, s.Z) <= 0.45 and math.max(s.X, s.Y, s.Z) >= 4 then
					local model = obj:FindFirstAncestorOfClass("Model")
					if not (model and model:FindFirstChildOfClass("Humanoid")) then
						obj.CastShadow = false
						FixedFenceShadows[#FixedFenceShadows + 1] = obj
					end
				end
			end
		end
	end

	local function restoreFenceShadows()
		for _, part in ipairs(FixedFenceShadows) do
			if part and part.Parent then pcall(function() part.CastShadow = true end) end
		end
		table.clear(FixedFenceShadows)
	end

	for _, child in ipairs(Lighting:GetChildren()) do
		if not child:GetAttribute("__ChillShader") then
			if child:IsA("PostEffect") and child.Enabled then
				DisabledEffects[#DisabledEffects + 1] = { Obj = child, Type = "Enabled", Prev = true }
				child.Enabled = false
			elseif child:IsA("Atmosphere") then
				DisabledEffects[#DisabledEffects + 1] = { Obj = child, Type = "Atmo", Prev = child.Density }
				child.Density = 0
			elseif child:IsA("Sky") then
				SavedSkies[#SavedSkies + 1] = child
			end
		end
	end
	for _, s in ipairs(SavedSkies) do s.Parent = nil end

	local sky = make("Sky", Lighting)
	sky.SkyboxBk, sky.SkyboxDn, sky.SkyboxFt, sky.SkyboxLf, sky.SkyboxRt, sky.SkyboxUp =
		"rbxassetid://151165214", "rbxassetid://151165197", "rbxassetid://151165224",
		"rbxassetid://151165191", "rbxassetid://151165206", "rbxassetid://151165227"
	sky.SunTextureId = "rbxassetid://6196665106"
	sky.CelestialBodiesShown, sky.SunAngularSize, sky.MoonAngularSize, sky.StarCount = true, 21, 11, 3000

	local atmo = make("Atmosphere", Lighting)
	local sunRays = make("SunRaysEffect", Lighting)
	local bloom = make("BloomEffect", Lighting)
	local cc = make("ColorCorrectionEffect", Lighting)
	local nightBlur = make("BlurEffect", Lighting)
	local toxicBlur = make("BlurEffect", Lighting)
	toxicBlur.Enabled, toxicBlur.Size = false, 0

	local dof = Config.EnableDepthOfField and make("DepthOfFieldEffect", Lighting) or nil
	if dof then dof.NearIntensity = 0 end

	local weatherCC = make("ColorCorrectionEffect", Lighting)
	weatherCC.Enabled = false

	if Terrain then
		pcall(function()
			if Config.EnableWaterEnhancement then
				SavedWater = {
					WaterColor = Terrain.WaterColor, WaterReflectance = Terrain.WaterReflectance,
					WaterTransparency = Terrain.WaterTransparency, WaterWaveSize = Terrain.WaterWaveSize,
					WaterWaveSpeed = Terrain.WaterWaveSpeed,
				}
			end
			local existingClouds = Terrain:FindFirstChildOfClass("Clouds")
			if existingClouds and not existingClouds:GetAttribute("__ChillShader") then
				SavedClouds = { Obj = existingClouds, Cover = existingClouds.Cover, Density = existingClouds.Density, Color = existingClouds.Color }
				CloudsObj = existingClouds
			elseif not existingClouds then
				CloudsObj = make("Clouds", Terrain)
			end
		end)
	end

	local function makePartAnchor(name, size)
		local p = make("Part", workspace)
		p.Name, p.Size, p.Transparency, p.Anchored = name, size, 1, true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		return p
	end

	WeatherSkyPart = makePartAnchor("__ChillWeatherSky", Vector3.new(42, 4, 42))
	WeatherAirPart = makePartAnchor("__ChillWeatherAir", Vector3.new(26, 14, 26))
	WeatherGroundPart = makePartAnchor("__ChillWeatherGround", Vector3.new(1, 1, 1))
	HelioPart = makePartAnchor("__ChillHelioVFX", Vector3.new(34, 18, 34))

	RainEmitter = make("ParticleEmitter", WeatherSkyPart)
	RainEmitter.Enabled, RainEmitter.Color, RainEmitter.Size, RainEmitter.Squash = false, ColorSequence.new(Color3.fromRGB(222, 238, 255)), NumberSequence.new(0.38), NumberSequence.new(-2.2)
	RainEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.15, 0.14), NumberSequenceKeypoint.new(0.85, 0.22), NumberSequenceKeypoint.new(1, 1) })
	RainEmitter.Orientation, RainEmitter.EmissionDirection, RainEmitter.Lifetime, RainEmitter.Rate, RainEmitter.Speed, RainEmitter.SpreadAngle, RainEmitter.LightEmission, RainEmitter.LightInfluence, RainEmitter.LockedToPart =
		Enum.ParticleOrientation.VelocityParallel, Enum.NormalId.Bottom, NumberRange.new(0.55, 0.85), 400, NumberRange.new(48, 64), Vector2.new(3, 3), 0.65, 0.3, false

	RainNearEmitter = make("ParticleEmitter", WeatherAirPart)
	RainNearEmitter.Enabled, RainNearEmitter.Color, RainNearEmitter.Size, RainNearEmitter.Squash = false, ColorSequence.new(Color3.fromRGB(232, 244, 255)), NumberSequence.new(0.34), NumberSequence.new(-2.0)
	RainNearEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.2, 0.16), NumberSequenceKeypoint.new(0.85, 0.24), NumberSequenceKeypoint.new(1, 1) })
	RainNearEmitter.Orientation, RainNearEmitter.EmissionDirection, RainNearEmitter.Lifetime, RainNearEmitter.Rate, RainNearEmitter.Speed, RainNearEmitter.SpreadAngle, RainNearEmitter.LightEmission, RainNearEmitter.LightInfluence, RainNearEmitter.LockedToPart =
		Enum.ParticleOrientation.VelocityParallel, Enum.NormalId.Bottom, NumberRange.new(0.35, 0.55), 180, NumberRange.new(44, 58), Vector2.new(3, 3), 0.7, 0.25, false

	RainFarEmitter = make("ParticleEmitter", WeatherSkyPart)
	RainFarEmitter.Enabled, RainFarEmitter.Color, RainFarEmitter.Size, RainFarEmitter.Squash = false, ColorSequence.new(Color3.fromRGB(186, 206, 234)), NumberSequence.new(0.42), NumberSequence.new(-2.4)
	RainFarEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.78), NumberSequenceKeypoint.new(0.5, 0.48), NumberSequenceKeypoint.new(1, 1) })
	RainFarEmitter.Orientation, RainFarEmitter.EmissionDirection, RainFarEmitter.Lifetime, RainFarEmitter.Rate, RainFarEmitter.Speed, RainFarEmitter.SpreadAngle, RainFarEmitter.LightEmission, RainFarEmitter.LockedToPart =
		Enum.ParticleOrientation.VelocityParallel, Enum.NormalId.Bottom, NumberRange.new(0.75, 1.05), 160, NumberRange.new(40, 52), Vector2.new(6, 6), 0.35, false

	RainMistEmitter = make("ParticleEmitter", WeatherAirPart)
	RainMistEmitter.Enabled, RainMistEmitter.Color = false, ColorSequence.new(Color3.fromRGB(190, 208, 232))
	RainMistEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(0.5, 8.5), NumberSequenceKeypoint.new(1, 11) })
	RainMistEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.90), NumberSequenceKeypoint.new(1, 1) })
	RainMistEmitter.Lifetime, RainMistEmitter.Rate, RainMistEmitter.Speed, RainMistEmitter.SpreadAngle, RainMistEmitter.LockedToPart = NumberRange.new(3, 5), 6, NumberRange.new(1.5, 3), Vector2.new(180, 20), false

	RainSplashEmitter = make("ParticleEmitter", WeatherGroundPart)
	RainSplashEmitter.Enabled, RainSplashEmitter.Color = false, ColorSequence.new(Color3.fromRGB(224, 240, 255))
	RainSplashEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.4, 0.14), NumberSequenceKeypoint.new(1, 0) })
	RainSplashEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	RainSplashEmitter.EmissionDirection, RainSplashEmitter.Lifetime, RainSplashEmitter.Rate, RainSplashEmitter.Speed, RainSplashEmitter.Acceleration, RainSplashEmitter.SpreadAngle, RainSplashEmitter.LightEmission, RainSplashEmitter.LockedToPart =
		Enum.NormalId.Top, NumberRange.new(0.18, 0.30), 0, NumberRange.new(3.5, 7), Vector3.new(0, -30, 0), Vector2.new(55, 55), 0.45, false

	RainRippleEmitter = make("ParticleEmitter", WeatherGroundPart)
	RainRippleEmitter.Enabled, RainRippleEmitter.Color = false, ColorSequence.new(Color3.fromRGB(215, 235, 255))
	RainRippleEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 1.45) })
	RainRippleEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.6, 0.72), NumberSequenceKeypoint.new(1, 1) })
	RainRippleEmitter.Orientation, RainRippleEmitter.EmissionDirection, RainRippleEmitter.Lifetime, RainRippleEmitter.Rate, RainRippleEmitter.Speed, RainRippleEmitter.LightEmission, RainRippleEmitter.LockedToPart =
		Enum.ParticleOrientation.VelocityPerpendicular, Enum.NormalId.Top, NumberRange.new(0.32, 0.48), 0, NumberRange.new(0.05, 0.08), 0.4, false

	RainSound = make("Sound", SoundService)
	RainSound.SoundId, RainSound.Looped, RainSound.Volume = Config.RainSoundId, true, 0

	SnowEmitterA = make("ParticleEmitter", WeatherSkyPart)
	SnowEmitterA.Enabled, SnowEmitterA.Color = false, ColorSequence.new(Color3.fromRGB(244, 250, 255))
	SnowEmitterA.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.18), NumberSequenceKeypoint.new(0.85, 0.16), NumberSequenceKeypoint.new(1, 0) })
	SnowEmitterA.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.12), NumberSequenceKeypoint.new(0.85, 0.18), NumberSequenceKeypoint.new(1, 1) })
	SnowEmitterA.EmissionDirection, SnowEmitterA.Lifetime, SnowEmitterA.Rate, SnowEmitterA.Speed, SnowEmitterA.Rotation, SnowEmitterA.RotSpeed, SnowEmitterA.SpreadAngle, SnowEmitterA.LightEmission, SnowEmitterA.LockedToPart =
		Enum.NormalId.Bottom, NumberRange.new(4.5, 7), 95, NumberRange.new(5.5, 9.5), NumberRange.new(0, 360), NumberRange.new(-55, 55), Vector2.new(22, 22), 0.65, false

	SnowEmitterB = make("ParticleEmitter", WeatherSkyPart)
	SnowEmitterB.Enabled, SnowEmitterB.Color = false, ColorSequence.new(Color3.fromRGB(220, 238, 255))
	SnowEmitterB.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, 0.34), NumberSequenceKeypoint.new(0.8, 0.28), NumberSequenceKeypoint.new(1, 0) })
	SnowEmitterB.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.42), NumberSequenceKeypoint.new(0.8, 0.56), NumberSequenceKeypoint.new(1, 1) })
	SnowEmitterB.EmissionDirection, SnowEmitterB.Lifetime, SnowEmitterB.Rate, SnowEmitterB.Speed, SnowEmitterB.SpreadAngle, SnowEmitterB.LightEmission, SnowEmitterB.LockedToPart =
		Enum.NormalId.Bottom, NumberRange.new(5.5, 8.5), 40, NumberRange.new(3.5, 6.5), Vector2.new(26, 26), 0.75, false

	SnowSparkleEmitter = make("ParticleEmitter", WeatherAirPart)
	SnowSparkleEmitter.Enabled, SnowSparkleEmitter.Color = false, ColorSequence.new(Color3.fromRGB(235, 248, 255))
	SnowSparkleEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.10), NumberSequenceKeypoint.new(1, 0) })
	SnowSparkleEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.12), NumberSequenceKeypoint.new(1, 1) })
	SnowSparkleEmitter.Lifetime, SnowSparkleEmitter.Rate, SnowSparkleEmitter.Speed, SnowSparkleEmitter.SpreadAngle, SnowSparkleEmitter.LightEmission, SnowSparkleEmitter.LockedToPart =
		NumberRange.new(1.2, 2.2), 28, NumberRange.new(0.4, 1.2), Vector2.new(180, 180), 1, false

	SnowSound = make("Sound", SoundService)
	SnowSound.SoundId, SnowSound.PlaybackSpeed, SnowSound.Looped, SnowSound.Volume = Config.RainSoundId, 0.92, true, 0
	SnowEQ = make("EqualizerSoundEffect", SnowSound); SnowEQ.LowGain, SnowEQ.MidGain, SnowEQ.HighGain, SnowEQ.Enabled = 1, -10, -22, true
	SnowReverb = make("ReverbSoundEffect", SnowSound); SnowReverb.DecayTime, SnowReverb.WetLevel, SnowReverb.Enabled = 2.5, 0.2, true

	CherryEmitterA = make("ParticleEmitter", WeatherSkyPart)
	CherryEmitterA.Enabled = false
	CherryEmitterA.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 175, 206)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 206, 226)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 232, 242)) })
	CherryEmitterA.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.15, 0.26), NumberSequenceKeypoint.new(0.85, 0.24), NumberSequenceKeypoint.new(1, 0) })
	CherryEmitterA.Squash = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.48), NumberSequenceKeypoint.new(0.5, -0.42), NumberSequenceKeypoint.new(1, 0.48) })
	CherryEmitterA.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.12, 0.05), NumberSequenceKeypoint.new(0.88, 0.10), NumberSequenceKeypoint.new(1, 1) })
	CherryEmitterA.EmissionDirection, CherryEmitterA.Lifetime, CherryEmitterA.Rate, CherryEmitterA.Speed, CherryEmitterA.Rotation, CherryEmitterA.RotSpeed, CherryEmitterA.SpreadAngle, CherryEmitterA.LightEmission, CherryEmitterA.LockedToPart =
		Enum.NormalId.Bottom, NumberRange.new(5.5, 8.5), 45, NumberRange.new(3.2, 6.2), NumberRange.new(0, 360), NumberRange.new(-110, 110), Vector2.new(32, 32), 0.5, false

	CherryEmitterB = make("ParticleEmitter", WeatherSkyPart)
	CherryEmitterB.Enabled, CherryEmitterB.Color = false, ColorSequence.new(Color3.fromRGB(255, 134, 178))
	CherryEmitterB.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.18, 0.18), NumberSequenceKeypoint.new(0.85, 0.16), NumberSequenceKeypoint.new(1, 0) })
	CherryEmitterB.Squash = NumberSequence.new({ NumberSequenceKeypoint.new(0, -0.45), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, -0.45) })
	CherryEmitterB.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.18, 0.14), NumberSequenceKeypoint.new(0.85, 0.20), NumberSequenceKeypoint.new(1, 1) })
	CherryEmitterB.EmissionDirection, CherryEmitterB.Lifetime, CherryEmitterB.Rate, CherryEmitterB.Speed, CherryEmitterB.Rotation, CherryEmitterB.RotSpeed, CherryEmitterB.SpreadAngle, CherryEmitterB.LightEmission, CherryEmitterB.LockedToPart =
		Enum.NormalId.Bottom, NumberRange.new(6, 9), 28, NumberRange.new(2.6, 5.2), NumberRange.new(0, 360), NumberRange.new(-160, 160), Vector2.new(35, 35), 0.45, false

	CherryGlowEmitter = make("ParticleEmitter", WeatherAirPart)
	CherryGlowEmitter.Enabled, CherryGlowEmitter.Color = false, ColorSequence.new(Color3.fromRGB(255, 195, 224))
	CherryGlowEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.24), NumberSequenceKeypoint.new(1, 0) })
	CherryGlowEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.56), NumberSequenceKeypoint.new(1, 1) })
	CherryGlowEmitter.Lifetime, CherryGlowEmitter.Rate, CherryGlowEmitter.Speed, CherryGlowEmitter.SpreadAngle, CherryGlowEmitter.LightEmission, CherryGlowEmitter.LockedToPart =
		NumberRange.new(4, 6.5), 14, NumberRange.new(0.4, 1.1), Vector2.new(180, 180), 1, false

	CherryGroundEmitter = make("ParticleEmitter", WeatherGroundPart)
	CherryGroundEmitter.Enabled, CherryGroundEmitter.Color = false, ColorSequence.new(Color3.fromRGB(255, 178, 210))
	CherryGroundEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(0.8, 0.18), NumberSequenceKeypoint.new(1, 0) })
	CherryGroundEmitter.Squash = NumberSequence.new(0.4)
	CherryGroundEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.8, 0.25), NumberSequenceKeypoint.new(1, 1) })
	CherryGroundEmitter.EmissionDirection, CherryGroundEmitter.Lifetime, CherryGroundEmitter.Rate, CherryGroundEmitter.Speed, CherryGroundEmitter.Acceleration, CherryGroundEmitter.Rotation, CherryGroundEmitter.RotSpeed, CherryGroundEmitter.SpreadAngle, CherryGroundEmitter.LightEmission, CherryGroundEmitter.LockedToPart =
		Enum.NormalId.Top, NumberRange.new(2.5, 4.0), 0, NumberRange.new(0.8, 2.2), Vector3.new(2.5, -1.5, 1), NumberRange.new(0, 360), NumberRange.new(-90, 90), Vector2.new(75, 75), 0.4, false

	WindEmitter = make("ParticleEmitter", WeatherAirPart)
	WindEmitter.Enabled, WindEmitter.Color, WindEmitter.Size, WindEmitter.Squash = false, ColorSequence.new(Color3.fromRGB(235, 245, 255)), NumberSequence.new(0.28), NumberSequence.new(-2.3)
	WindEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.62), NumberSequenceKeypoint.new(0.7, 0.68), NumberSequenceKeypoint.new(1, 1) })
	WindEmitter.Orientation, WindEmitter.EmissionDirection, WindEmitter.Lifetime, WindEmitter.Rate, WindEmitter.Speed, WindEmitter.SpreadAngle, WindEmitter.LightEmission, WindEmitter.LockedToPart =
		Enum.ParticleOrientation.VelocityParallel, Enum.NormalId.Right, NumberRange.new(1.2, 2.0), 28, NumberRange.new(22, 34), Vector2.new(10, 10), 0.5, false

	WindLeafEmitter = make("ParticleEmitter", WeatherAirPart)
	WindLeafEmitter.Enabled, WindLeafEmitter.Color, WindLeafEmitter.Squash = false, ColorSequence.new(Color3.fromRGB(220, 238, 215)), NumberSequence.new(0.4)
	WindLeafEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, 0.13), NumberSequenceKeypoint.new(0.8, 0.11), NumberSequenceKeypoint.new(1, 0) })
	WindLeafEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.22), NumberSequenceKeypoint.new(0.85, 0.35), NumberSequenceKeypoint.new(1, 1) })
	WindLeafEmitter.EmissionDirection, WindLeafEmitter.Lifetime, WindLeafEmitter.Rate, WindLeafEmitter.Speed, WindLeafEmitter.Rotation, WindLeafEmitter.RotSpeed, WindLeafEmitter.SpreadAngle, WindLeafEmitter.LightEmission, WindLeafEmitter.LockedToPart =
		Enum.NormalId.Right, NumberRange.new(2.2, 3.8), 14, NumberRange.new(12, 20), NumberRange.new(0, 360), NumberRange.new(-180, 180), Vector2.new(18, 18), 0.35, false

	HelioAshEmitter = make("ParticleEmitter", HelioPart)
	HelioAshEmitter.Enabled = false
	HelioAshEmitter.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(165, 245, 110)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(220, 215, 135)), ColorSequenceKeypoint.new(1, Color3.fromRGB(58, 68, 52)) })
	HelioAshEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, 0.18), NumberSequenceKeypoint.new(0.75, 0.22), NumberSequenceKeypoint.new(1, 0) })
	HelioAshEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.2), NumberSequenceKeypoint.new(0.8, 0.25), NumberSequenceKeypoint.new(1, 1) })
	HelioAshEmitter.Lifetime, HelioAshEmitter.Rate, HelioAshEmitter.Speed, HelioAshEmitter.Acceleration, HelioAshEmitter.SpreadAngle, HelioAshEmitter.LightEmission, HelioAshEmitter.LightInfluence, HelioAshEmitter.LockedToPart =
		NumberRange.new(1.8, 3.0), 24, NumberRange.new(10, 18), Vector3.new(16, 1.5, 8), Vector2.new(35, 25), 0.85, 0.2, false

	HelioStreakEmitter = make("ParticleEmitter", HelioPart)
	HelioStreakEmitter.Enabled, HelioStreakEmitter.Color, HelioStreakEmitter.Size, HelioStreakEmitter.Squash = false, ColorSequence.new(Color3.fromRGB(150, 190, 118)), NumberSequence.new(0.06), NumberSequence.new(2.2)
	HelioStreakEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.68), NumberSequenceKeypoint.new(0.7, 0.68), NumberSequenceKeypoint.new(1, 1) })
	HelioStreakEmitter.Lifetime, HelioStreakEmitter.Rate, HelioStreakEmitter.Speed, HelioStreakEmitter.Acceleration, HelioStreakEmitter.SpreadAngle, HelioStreakEmitter.LightEmission, HelioStreakEmitter.LockedToPart =
		NumberRange.new(0.7, 1.2), 16, NumberRange.new(24, 34), Vector3.new(25, 0, 10), Vector2.new(15, 10), 0.5, false

	local function setHelioDebrisActive(active)
		if active and #DebrisItems == 0 then
			local cam = workspace.CurrentCamera
			local origin = cam and cam.CFrame.Position or Vector3.new(0, 15, 0)
			local count = PerformanceMode and 6 or 12
			for _ = 1, count do
				local w = make("WedgePart", workspace)
				w.Name, w.Color, w.Material, w.Anchored = "__HelioDebris", Color3.fromRGB(28, 34, 24), Enum.Material.CorrodedMetal, true
				w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = false, false, false, false
				w.Size = Vector3.new(math.random(3, 7) * 0.1, math.random(10, 22) * 0.1, math.random(6, 14) * 0.1)
				local offset = Vector3.new(math.random(-28, 28), math.random(-2, 18), math.random(-28, 28))
				w.CFrame = CFrame.new(origin + offset) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
				DebrisItems[#DebrisItems + 1] = {
					Part = w, Offset = offset,
					Vel = Vector3.new(math.random(5, 10), math.random(4, 10) * 0.1, math.random(2, 5)),
					RotSpeed = Vector3.new(math.random(-12, 12) * 0.15, math.random(-12, 12) * 0.15, math.random(-12, 12) * 0.15),
				}
			end
		elseif not active and #DebrisItems > 0 then
			for _, item in ipairs(DebrisItems) do
				if item.Part and item.Part.Parent then item.Part:Destroy() end
			end
			table.clear(DebrisItems)
		end
	end

	local NullFanAngles = { -32, -18, -8, 0, 8, 18, 32 }
	local NullPillarOffsets = {
		Vector3.new(-26, 0, -18), Vector3.new(-14, 0, -24), Vector3.new(-5, 0, -28), Vector3.new(6, 0, -26),
		Vector3.new(16, 0, -22), Vector3.new(26, 0, -16), Vector3.new(-20, 0, 16), Vector3.new(20, 0, 18),
	}

	local function updateNullscapeBeams(cam)
		if not NullBeamHostPart or not NullBeamHostPart.Parent then return end
		local camPos, look, sunDir = cam.CFrame.Position, cam.CFrame.LookVector, Lighting:GetSunDirection()
		local right = sunDir:Cross(Vector3.new(0, 1, 0))
		right = (right.Magnitude < 0.01) and Vector3.new(1, 0, 0) or right.Unit
		NullBeamHostPart.CFrame = CFrame.new(camPos + look * 28)
		local sunApex, groundBase = camPos + sunDir * 140, camPos + look * 36 - Vector3.new(0, 8, 0)
		for i, pair in ipairs(NullRadialPairs) do
			local spreadX = NullFanAngles[i]
			pair.Top.WorldPosition = sunApex + right * (spreadX * 0.25)
			pair.Bot.WorldPosition = groundBase + right * spreadX - sunDir * 18
		end
		for i, pair in ipairs(NullPillarPairs) do
			local base = camPos + NullPillarOffsets[i]
			pair.Top.WorldPosition = base + Vector3.new(0, 75, 0)
			pair.Bot.WorldPosition = base - Vector3.new(0, 16, 0)
		end
	end

	local function clearNullscapeEntities()
		for _, item in ipairs(NullShards) do
			if item.Part and item.Part.Parent then item.Part:Destroy() end
		end
		table.clear(NullShards)
		table.clear(NullRadialPairs)
		table.clear(NullPillarPairs)
		if NullMotePart and NullMotePart.Parent then NullMotePart:Destroy() end
		NullMotePart = nil
		if NullBeamHostPart and NullBeamHostPart.Parent then NullBeamHostPart:Destroy() end
		NullBeamHostPart = nil
	end

	local function createNullscapeEntities()
		clearNullscapeEntities()
		local part = makePartAnchor("__NullscapeMotes", Vector3.new(30, 18, 30))
		local pe = make("ParticleEmitter", part)
		pe.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(235, 242, 200)) })
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.16), NumberSequenceKeypoint.new(0.7, 0.18), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.12), NumberSequenceKeypoint.new(0.75, 0.12), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime, pe.Rate, pe.Speed, pe.Acceleration, pe.SpreadAngle, pe.LightEmission, pe.LightInfluence, pe.LockedToPart =
			NumberRange.new(3.0, 4.5), PerformanceMode and 5 or 10, NumberRange.new(0.4, 1.1), Vector3.new(0, 0.8, 0), Vector2.new(180, 180), 1, 0, false
		NullMotePart = part

		local cam = workspace.CurrentCamera
		local origin = cam and cam.CFrame.Position or Vector3.new(0, 15, 0)
		for _ = 1, (PerformanceMode and 7 or 14) do
			local w = make("WedgePart", workspace)
			w.Name, w.Color, w.Material, w.Anchored = "__NullShard", Color3.fromRGB(20, 22, 30), Enum.Material.SmoothPlastic, true
			w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = false, false, false, false
			w.Size = Vector3.new(math.random(3, 8) * 0.1, math.random(12, 28) * 0.1, math.random(6, 15) * 0.1)
			local offset = Vector3.new(math.random(-28, 28), math.random(-4, 22), math.random(-28, 28))
			w.CFrame = CFrame.new(origin + offset) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
			NullShards[#NullShards + 1] = {
				Part = w, Offset = offset,
				RotSpeed = Vector3.new(math.random(-8, 8) * 0.08, math.random(-8, 8) * 0.08, math.random(-8, 8) * 0.08),
				FloatSpeed = math.random(8, 18) * 0.12,
			}
		end

		local host = makePartAnchor("__NullscapeBeams", Vector3.new(160, 120, 160))
		NullBeamHostPart = host

		for _ = 1, #NullFanAngles do
			local a0, a1 = make("Attachment", host), make("Attachment", host)
			NullRadialPairs[#NullRadialPairs + 1] = { Top = a0, Bot = a1 }
			local b = make("Beam", host)
			b.Enabled, b.Attachment0, b.Attachment1, b.FaceCamera, b.Segments = true, a0, a1, true, 1
			b.Width0, b.Width1, b.LightEmission, b.LightInfluence = 1.0, 8.5, 0.9, 0
			b.Color = ColorSequence.new(Color3.fromRGB(245, 248, 255))
			b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.45), NumberSequenceKeypoint.new(0.8, 0.7), NumberSequenceKeypoint.new(1, 1) })
		end

		for i = 1, #NullPillarOffsets do
			local a0, a1 = make("Attachment", host), make("Attachment", host)
			NullPillarPairs[#NullPillarPairs + 1] = { Top = a0, Bot = a1 }
			local p = make("Beam", host)
			p.Enabled, p.Attachment0, p.Attachment1, p.FaceCamera, p.Segments = true, a0, a1, true, 1
			p.Width0 = (i % 2 == 0) and 0.45 or 0.9
			p.Width1 = p.Width0
			p.LightEmission, p.LightInfluence = 1, 0
			p.Color = ColorSequence.new((i % 2 == 0) and Color3.fromRGB(255, 248, 175) or Color3.fromRGB(240, 246, 255))
			p.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.52), NumberSequenceKeypoint.new(0.75, 0.58), NumberSequenceKeypoint.new(1, 1) })
		end

		if cam then updateNullscapeBeams(cam) end
	end

	WindSound = make("Sound", SoundService); WindSound.SoundId, WindSound.PlaybackSpeed, WindSound.Looped, WindSound.Volume = Config.RainSoundId, 1.05, true, 0
	WindEQ = make("EqualizerSoundEffect", WindSound); WindEQ.LowGain, WindEQ.MidGain, WindEQ.HighGain, WindEQ.Enabled = 2, -8, -20, true
	WindReverb = make("ReverbSoundEffect", WindSound); WindReverb.DecayTime, WindReverb.WetLevel, WindReverb.Enabled = 2.8, 0.25, true

	WindHowlSound = make("Sound", SoundService); WindHowlSound.SoundId, WindHowlSound.PlaybackSpeed, WindHowlSound.Looped, WindHowlSound.Volume = Config.RainSoundId, 0.88, true, 0
	WindHowlEQ = make("EqualizerSoundEffect", WindHowlSound); WindHowlEQ.LowGain, WindHowlEQ.MidGain, WindHowlEQ.HighGain, WindHowlEQ.Enabled = 4, -6, -24, true
	WindHowlReverb = make("ReverbSoundEffect", WindHowlSound); WindHowlReverb.DecayTime, WindHowlReverb.WetLevel, WindHowlReverb.Enabled = 3.2, 0.3, true

	HelioMusicSound = make("Sound", SoundService); HelioMusicSound.Name, HelioMusicSound.SoundId, HelioMusicSound.Looped, HelioMusicSound.Volume = "__HelioMusic", Config.HeliopolisMusicId, true, 0
	NullMusicSound = make("Sound", SoundService); NullMusicSound.Name, NullMusicSound.SoundId, NullMusicSound.Looped, NullMusicSound.Volume = "__NullscapeMusic", Config.NullscapeMusicId, true, 0

	local function toggleSound(soundObj, shouldPlay, targetVol)
		pcall(function()
			if shouldPlay then
				if targetVol then soundObj.Volume = targetVol end
				if not soundObj.IsPlaying then soundObj:Play() end
			else
				soundObj.Volume = 0
				if soundObj.IsPlaying then soundObj:Stop() end
			end
		end)
	end

	local function refreshActiveSounds()
		local rainActive = WeatherState.Rain or WeatherState.Storm
		local windActive = WeatherState.Wind or WeatherState.Heliopolis or WeatherState.Storm
		toggleSound(RainSound, rainActive, WeatherState.Storm and 0.72 or 0.52)
		toggleSound(SnowSound, WeatherState.Snow, 0.25)
		toggleSound(WindSound, windActive, (WeatherState.Heliopolis or WeatherState.Storm) and 0.34 or 0.24)
		toggleSound(WindHowlSound, windActive, (WeatherState.Heliopolis or WeatherState.Storm) and 0.20 or 0.12)
		toggleSound(HelioMusicSound, WeatherState.Heliopolis, Config.HeliopolisMusicVolume or 0.65)
		toggleSound(NullMusicSound, ShaderEnabled and WeatherState.Nullscapes, lerpNum(0.25, 0.65, NullMorphAlpha))
	end

	task.spawn(function()
		for _, id in ipairs(Config.WindCandidateIds) do
			if not Alive then return end
			local probe = Instance.new("Sound")
			probe.SoundId, probe.Volume, probe.Parent = id, 0, SoundService
			local startT = os.clock()
			repeat task.wait(0.1) until (probe.IsLoaded and probe.TimeLength > 0) or (os.clock() - startT >= 0.8) or not Alive
			local ok = Alive and probe.IsLoaded and probe.TimeLength > 0
			probe:Destroy()
			if ok and Alive then
				for _, sObj in ipairs({ WindSound, WindHowlSound, SnowSound }) do sObj.SoundId = id end
				WindSound.PlaybackSpeed, WindHowlSound.PlaybackSpeed, SnowSound.PlaybackSpeed = 1.0, 0.78, 0.85
				for _, fx in ipairs({ WindEQ, WindReverb, WindHowlEQ, WindHowlReverb, SnowEQ, SnowReverb }) do fx.Enabled = false end
				refreshActiveSounds()
				break
			end
		end
	end)

	local function applyParticleScales()
		local rScale = (GearSettings.ParticleRateScale or 1.0) * (PerformanceMode and 0.55 or 1.0)
		local sScale = GearSettings.ParticleSizeScale or 1.0
		local skyOcc = (Config.IndoorOcclusionCheck and IsUnderRoof) and 0.12 or 1.0
		local stormMult = WeatherState.Storm and 1.45 or 1.0

		if RainEmitter then RainEmitter.Rate, RainEmitter.Size = 400 * skyOcc * rScale * stormMult, NumberSequence.new(0.38 * sScale) end
		if RainNearEmitter then RainNearEmitter.Rate, RainNearEmitter.Size = 180 * skyOcc * rScale * stormMult, NumberSequence.new(0.34 * sScale) end
		if RainFarEmitter then RainFarEmitter.Rate, RainFarEmitter.Size = 160 * skyOcc * rScale * stormMult, NumberSequence.new(0.42 * sScale) end
		if SnowEmitterA then SnowEmitterA.Rate, SnowEmitterA.Size = 95 * skyOcc * rScale, NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.18 * sScale), NumberSequenceKeypoint.new(0.85, 0.16 * sScale), NumberSequenceKeypoint.new(1, 0) }) end
		if SnowEmitterB then SnowEmitterB.Rate, SnowEmitterB.Size = 40 * skyOcc * rScale, NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, 0.34 * sScale), NumberSequenceKeypoint.new(0.8, 0.28 * sScale), NumberSequenceKeypoint.new(1, 0) }) end
		if CherryEmitterA then CherryEmitterA.Rate, CherryEmitterA.Size = 45 * skyOcc * rScale, NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.15, 0.26 * sScale), NumberSequenceKeypoint.new(0.85, 0.24 * sScale), NumberSequenceKeypoint.new(1, 0) }) end
		if CherryEmitterB then CherryEmitterB.Rate, CherryEmitterB.Size = 28 * skyOcc * rScale, NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.18, 0.18 * sScale), NumberSequenceKeypoint.new(0.85, 0.16 * sScale), NumberSequenceKeypoint.new(1, 0) }) end
		if PeFine then PeFine.Rate, PeFine.Size = 7 * rScale, NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.09 * sScale), NumberSequenceKeypoint.new(1, 0) }) end
		if PeBokeh then PeBokeh.Rate, PeBokeh.Size = 2 * rScale, NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.28 * sScale), NumberSequenceKeypoint.new(1, 0) }) end
	end

	local function getWeatherBlurAndTint()
		local wBlur, tint, sat, contrast, count = 0, Color3.fromRGB(255, 255, 255), 0, 0, 0
		if WeatherState.Cherry then count += 1; tint = tint:Lerp(Color3.fromRGB(255, 214, 230), 1 / count); sat += 0.16; wBlur = math.max(wBlur, 2.2) end
		if WeatherState.Snow then count += 1; tint = tint:Lerp(Color3.fromRGB(214, 234, 255), 1 / count); sat -= 0.10; contrast = math.max(contrast, 0.04); wBlur = math.max(wBlur, 6.8) end
		if WeatherState.Rain then count += 1; tint = tint:Lerp(Color3.fromRGB(186, 206, 230), 1 / count); sat -= 0.16; contrast = math.max(contrast, 0.08); wBlur = math.max(wBlur, 7.5) end
		if WeatherState.Storm then count += 1; tint = tint:Lerp(Color3.fromRGB(142, 162, 196), 1 / count); sat -= 0.24; contrast = math.max(contrast, 0.18); wBlur = math.max(wBlur, 8.2) end
		if WeatherState.Wind then wBlur = math.max(wBlur, 1.0) end
		if WeatherState.Heliopolis then count += 1; tint = tint:Lerp(Color3.fromRGB(186, 228, 152), 1 / count); sat -= 0.06; contrast = math.max(contrast, 0.18) end
		return count > 0, wBlur * (GearSettings.WeatherBlurScale or 1.0), tint, sat, contrast
	end

	local function applyNullscapeLightingByAlpha(a)
		Lighting.GeographicLatitude = OriginalLighting.GeographicLatitude
		Lighting.ClockTime = lerpNum(SunsetCFG.ClockTime, NullCFG.ClockTime, a)
		Lighting.Brightness = lerpNum(SunsetCFG.Brightness, NullCFG.Brightness, a) * (GearSettings.BrightnessScale or 1.0)
		Lighting.Ambient, Lighting.OutdoorAmbient = SunsetCFG.Ambient:Lerp(NullCFG.Ambient, a), SunsetCFG.OutdoorAmbient:Lerp(NullCFG.OutdoorAmbient, a)
		Lighting.ColorShift_Top, Lighting.ColorShift_Bottom = SunsetCFG.ColorShift_Top:Lerp(NullCFG.ColorShift_Top, a), SunsetCFG.ColorShift_Bottom:Lerp(NullCFG.ColorShift_Bottom, a)
		pcall(function() Lighting.ShadowSoftness = 0.14 end)

		atmo.Density, atmo.Offset = lerpNum(SunsetCFG.AtmoDensity, NullCFG.AtmoDensity, a), 0.22
		local atmoCol = SunsetCFG.AtmoColor:Lerp(NullCFG.AtmoColor, a)
		if ColorShaderState.Enabled and ColorShaderState.ApplyAtmosphere then atmoCol = atmoCol:Lerp(ColorShaderState.SelectedColor, 0.55) end
		atmo.Color, atmo.Decay = atmoCol, SunsetCFG.AtmoDecay:Lerp(NullCFG.AtmoDecay, a)
		atmo.Glare, atmo.Haze = lerpNum(SunsetCFG.AtmoGlare, NullCFG.AtmoGlare, a), lerpNum(SunsetCFG.AtmoHaze, NullCFG.AtmoHaze, a)

		bloom.Enabled, bloom.Intensity, bloom.Size, bloom.Threshold = true, lerpNum(SunsetCFG.BloomInt, NullCFG.BloomInt, a), lerpNum(SunsetCFG.BloomSize, NullCFG.BloomSize, a), lerpNum(SunsetCFG.BloomThresh, NullCFG.BloomThresh, a)
		cc.Enabled = true
		cc.Brightness = lerpNum(SunsetCFG.CCBright, NullCFG.CCBright, a)
		cc.Contrast = lerpNum(SunsetCFG.CCContrast, NullCFG.CCContrast, a) + (GearSettings.ContrastOffset or 0)
		cc.Saturation = lerpNum(SunsetCFG.CCSat, NullCFG.CCSat, a) + (GearSettings.SaturationOffset or 0)
		local ccTint = SunsetCFG.CCTint:Lerp(NullCFG.CCTint, a)
		if ColorShaderState.Enabled and ColorShaderState.ApplyTint then ccTint = ccTint:Lerp(ColorShaderState.SelectedColor, 0.45) end
		cc.TintColor = ccTint

		sky.SunAngularSize, sky.MoonAngularSize, sky.StarCount = lerpNum(20, 32, a), 10, 3400
		sunRays.Enabled, sunRays.Spread = true, 1.0
		if dof then dof.Enabled = false end
		if NullMusicSound then NullMusicSound.Volume = lerpNum(0.25, 0.65, a) end
	end

	local moonFX = {
		cc = Instance.new("ColorCorrectionEffect"),
		bloom = Instance.new("BloomEffect"),
		rays = Instance.new("SunRaysEffect"),
		dof = Instance.new("DepthOfFieldEffect"),
		atmo = Instance.new("Atmosphere"),
		sky = Instance.new("Sky"),
		sound = Instance.new("Sound"),
		savedSkySizes = {},
		active = false,
		savedBrightness = nil,
	}
	moonFX.cc.Name, moonFX.cc.Enabled, moonFX.cc.TintColor, moonFX.cc.Contrast, moonFX.cc.Saturation, moonFX.cc.Brightness =
		"UniHub_MoonCC", false, Color3.fromRGB(172, 208, 255), 0.28, 0.08, 0.1
	moonFX.cc.Parent = Lighting
	moonFX.bloom.Name, moonFX.bloom.Enabled, moonFX.bloom.Intensity, moonFX.bloom.Size, moonFX.bloom.Threshold =
		"UniHub_MoonBloom", false, 0.82, 54, 0.70
	moonFX.bloom.Parent = Lighting
	moonFX.rays.Name, moonFX.rays.Enabled, moonFX.rays.Intensity, moonFX.rays.Spread =
		"UniHub_MoonRays", false, 0.24, 0.92
	moonFX.rays.Parent = Lighting
	moonFX.dof.Name, moonFX.dof.Enabled, moonFX.dof.FarIntensity, moonFX.dof.FocusDistance, moonFX.dof.InFocusRadius, moonFX.dof.NearIntensity =
		"UniHub_MoonDof", false, 0.20, 95, 65, 0.08
	moonFX.dof.Parent = Lighting
	moonFX.atmo.Name, moonFX.atmo.Density, moonFX.atmo.Offset, moonFX.atmo.Color, moonFX.atmo.Decay, moonFX.atmo.Glare, moonFX.atmo.Haze =
		"UniHub_MoonAtmo", 0.38, 0.18, Color3.fromRGB(88, 128, 215), Color3.fromRGB(24, 38, 95), 0.55, 2.8
	moonFX.sky.Name = "UniHub_MoonSky"
	moonFX.sky.CelestialBodiesShown = true
	moonFX.sky.MoonAngularSize = 36
	moonFX.sky.SunAngularSize = 14
	moonFX.sky.StarCount = 5000
	moonFX.sound.Name, moonFX.sound.SoundId, moonFX.sound.Looped, moonFX.sound.Volume =
		"UniHub_MoonClairDeLune", "rbxassetid://1838457617", true, 0.65
	moonFX.sound.Parent = SoundService
	table.insert(CreatedInstances, moonFX.cc)
	table.insert(CreatedInstances, moonFX.bloom)
	table.insert(CreatedInstances, moonFX.rays)
	table.insert(CreatedInstances, moonFX.dof)
	table.insert(CreatedInstances, moonFX.atmo)
	table.insert(CreatedInstances, moonFX.sky)
	table.insert(CreatedInstances, moonFX.sound)

	local peakFX = {
		cc = Instance.new("ColorCorrectionEffect"),
		bloom = Instance.new("BloomEffect"),
		rays = Instance.new("SunRaysEffect"),
		dof = Instance.new("DepthOfFieldEffect"),
		atmo = Instance.new("Atmosphere"),
		active = false,
	}
	peakFX.cc.Name, peakFX.cc.Enabled, peakFX.cc.Contrast, peakFX.cc.Saturation, peakFX.cc.Brightness, peakFX.cc.TintColor =
		"UniHub_PeakCC", false, 0.30, 0.24, 0.08, Color3.fromRGB(255, 240, 220)
	peakFX.cc.Parent = Lighting
	peakFX.bloom.Name, peakFX.bloom.Enabled, peakFX.bloom.Intensity, peakFX.bloom.Size, peakFX.bloom.Threshold =
		"UniHub_PeakBloom", false, 0.78, 48, 0.74
	peakFX.bloom.Parent = Lighting
	peakFX.rays.Name, peakFX.rays.Enabled, peakFX.rays.Intensity, peakFX.rays.Spread =
		"UniHub_PeakRays", false, 0.32, 0.95
	peakFX.rays.Parent = Lighting
	peakFX.dof.Name, peakFX.dof.Enabled, peakFX.dof.FarIntensity, peakFX.dof.FocusDistance, peakFX.dof.InFocusRadius, peakFX.dof.NearIntensity =
		"UniHub_PeakDof", false, 0.16, 115, 85, 0.06
	peakFX.dof.Parent = Lighting
	peakFX.atmo.Name, peakFX.atmo.Density, peakFX.atmo.Offset, peakFX.atmo.Color, peakFX.atmo.Decay, peakFX.atmo.Glare, peakFX.atmo.Haze =
		"UniHub_PeakAtmo", 0.34, 0.22, Color3.fromRGB(220, 228, 255), Color3.fromRGB(158, 118, 92), 0.65, 2.1
	table.insert(CreatedInstances, peakFX.cc)
	table.insert(CreatedInstances, peakFX.bloom)
	table.insert(CreatedInstances, peakFX.rays)
	table.insert(CreatedInstances, peakFX.dof)
	table.insert(CreatedInstances, peakFX.atmo)



	local function applyPeakVisuals(active)
		peakFX.active = active
		peakFX.cc.Enabled = active
		peakFX.bloom.Enabled = active
		peakFX.rays.Enabled = active
		peakFX.dof.Enabled = active
		pcall(function()
			if active then
				peakFX.atmo.Parent = Lighting
				settings().Rendering.QualityLevel = Enum.QualityLevel.Level21
				Lighting.GlobalShadows = true
				Lighting.ShadowSoftness = 0.12
				Lighting.EnvironmentDiffuseScale = 1.0
				Lighting.EnvironmentSpecularScale = 1.0
				Lighting.ExposureCompensation = 0.28
			else
				peakFX.atmo.Parent = nil
			end
		end)
	end

	local function applyMoonVisuals(active)
		moonFX.active = active
		moonFX.cc.Enabled = active
		moonFX.bloom.Enabled = active
		moonFX.rays.Enabled = active
		moonFX.dof.Enabled = active
		if active then
			applyPeakVisuals(false)
			pcall(function()
				PerformanceMode = false
				settings().Rendering.QualityLevel = Enum.QualityLevel.Level21
				if moonFX.savedBrightness == nil then moonFX.savedBrightness = Lighting.Brightness end
				local existingSky = Lighting:FindFirstChildOfClass("Sky")
				if existingSky and existingSky ~= moonFX.sky then
					if moonFX.savedSkySizes[existingSky] == nil then
						moonFX.savedSkySizes[existingSky] = { existingSky.MoonAngularSize, existingSky.StarCount }
					end
					existingSky.MoonAngularSize = 36
					existingSky.StarCount = 5000
					existingSky.CelestialBodiesShown = true
				elseif not existingSky then
					moonFX.sky.Parent = Lighting
				end
				moonFX.atmo.Parent = Lighting
				moonFX.atmo.Density = 0.32
				moonFX.atmo.Haze = 2.1
				moonFX.rays.Intensity = 0.16
				moonFX.rays.Spread = 0.78
				Lighting.GlobalShadows = true
				Lighting.ShadowSoftness = 0.08
				Lighting.Brightness = 2.4
				Lighting.EnvironmentDiffuseScale = 0.65
				Lighting.EnvironmentSpecularScale = 1.0
				Lighting.OutdoorAmbient = Color3.fromRGB(82, 114, 178)
				Lighting.Ambient = Color3.fromRGB(26, 38, 72)
				Lighting.ColorShift_Top = Color3.fromRGB(168, 208, 255)
				Lighting.ColorShift_Bottom = Color3.fromRGB(20, 30, 64)
				Lighting.ExposureCompensation = 0.35
			end)
			if not moonFX.sound.IsPlaying then
				pcall(function() moonFX.sound:Play() end)
			end
		else
			pcall(function()
				moonFX.atmo.Parent = nil
				moonFX.sky.Parent = nil
				if moonFX.savedBrightness ~= nil then
					Lighting.Brightness = moonFX.savedBrightness
					moonFX.savedBrightness = nil
				end
				for skyObj, vals in pairs(moonFX.savedSkySizes) do
					if skyObj and skyObj.Parent then
						skyObj.MoonAngularSize = vals[1]
						skyObj.StarCount = vals[2]
					end
				end
				table.clear(moonFX.savedSkySizes)
			end)
			if moonFX.sound.IsPlaying then
				pcall(function() moonFX.sound:Stop() end)
			end
		end
	end

	local function applyWeatherEffects()
		local anyRain = WeatherState.Rain or WeatherState.Storm
		RainEmitter.Enabled, RainNearEmitter.Enabled, RainFarEmitter.Enabled, RainMistEmitter.Enabled = anyRain, anyRain, anyRain, anyRain
		RainMistEmitter.Rate = (WeatherState.Storm and 11 or 6) * (IsUnderRoof and 0.4 or 1.0)
		if anyRain and not IsUnderRoof then RainEmitter:Emit(30); RainNearEmitter:Emit(20) end

		SnowEmitterA.Enabled, SnowEmitterB.Enabled, SnowSparkleEmitter.Enabled = WeatherState.Snow, WeatherState.Snow, WeatherState.Snow
		SnowSparkleEmitter.Rate = 28 * (IsUnderRoof and 0.35 or 1.0)
		if WeatherState.Snow and not IsUnderRoof then SnowEmitterA:Emit(20) end

		CherryEmitterA.Enabled, CherryEmitterB.Enabled, CherryGlowEmitter.Enabled = WeatherState.Cherry, WeatherState.Cherry, WeatherState.Cherry
		CherryGlowEmitter.Rate = 14 * (IsUnderRoof and 0.4 or 1.0)
		if WeatherState.Cherry and not IsUnderRoof then CherryEmitterA:Emit(15) end

		applyParticleScales()

		local anyWind = WeatherState.Wind or WeatherState.Storm
		WindEmitter.Enabled, WindLeafEmitter.Enabled = anyWind, WeatherState.Wind
		HelioAshEmitter.Enabled, HelioStreakEmitter.Enabled = WeatherState.Heliopolis, WeatherState.Heliopolis
		if WeatherState.Heliopolis then HelioAshEmitter:Emit(16) end
		if not (WeatherState.Heliopolis or WeatherState.Storm) then SkyFlashIntensity = 0 end
		setHelioDebrisActive(WeatherState.Heliopolis)

		local nullActive = ShaderEnabled and WeatherState.Nullscapes
		if nullActive then
			fixThinFenceShadows()
			if not NullBeamHostPart then NullStartTime, NullMorphAlpha, NullCurrentExp = os.clock(), 0, SunsetCFG.Exposure; createNullscapeEntities() end
		else
			clearNullscapeEntities()
			restoreFenceShadows()
		end

		if UI.MossFrame then UI.MossFrame.Visible = WeatherState.Heliopolis end
		toxicBlur.Enabled = WeatherState.Heliopolis
		toxicBlur.Size = WeatherState.Heliopolis and ((Config.ToxicBlurSize or 3.2) * (GearSettings.WeatherBlurScale or 1.0)) or 0

		local galeActive = WeatherState.Wind or WeatherState.Heliopolis or WeatherState.Storm
		local windVec = galeActive and Vector3.new(18, 1.5, 7) or Vector3.new(1.8, 0, 0.6)
		RainEmitter.Acceleration = galeActive and Vector3.new(18, -26, 6) or Vector3.new(0, -24, 0)
		RainNearEmitter.Acceleration = galeActive and Vector3.new(16, -24, 5) or Vector3.new(0, -22, 0)
		RainFarEmitter.Acceleration = galeActive and Vector3.new(16, -22, 5) or Vector3.new(0, -20, 0)
		SnowEmitterA.Acceleration, SnowEmitterB.Acceleration = windVec * 0.5, windVec * 0.7
		CherryEmitterA.Acceleration, CherryEmitterB.Acceleration = windVec * 0.85, windVec * 1.0
		CherryGroundEmitter.Acceleration = galeActive and Vector3.new(8, -1.5, 3) or Vector3.new(2, -1.5, 0.8)

		refreshActiveSounds()
		if ShaderEnabled and not WeatherState.Moon then
			pcall(function()
				Lighting.GlobalShadows = true
				Lighting.EnvironmentDiffuseScale = 0.95
				Lighting.EnvironmentSpecularScale = 1.0
				Lighting.ShadowSoftness = 0.2
			end)
		end
		applyMoonVisuals(WeatherState.Moon)
		local active, _, tint, sat, contrast = getWeatherBlurAndTint()
		weatherCC.Enabled, weatherCC.TintColor, weatherCC.Saturation, weatherCC.Contrast = active, tint, sat, contrast
	end

	local function setMotesEnabled(enabled)
		if MotePart then
			for _, child in ipairs(MotePart:GetChildren()) do
				if child:IsA("ParticleEmitter") then child.Enabled = enabled end
			end
		end
	end

	local function applyShaderState(state)
		if not ShaderEnabled then
			for k, v in pairs(OriginalLighting) do pcall(function() Lighting[k] = v end) end
			sky.Parent = nil
			for _, s in ipairs(SavedSkies) do if s then pcall(function() s.Parent = Lighting end) end end
			for _, item in ipairs(DisabledEffects) do
				if item.Obj and item.Obj.Parent then
					pcall(function()
						if item.Type == "Enabled" then item.Obj.Enabled = item.Prev elseif item.Type == "Atmo" then item.Obj.Density = item.Prev end
					end)
				end
			end
			atmo.Density, sunRays.Enabled, bloom.Enabled, cc.Enabled = 0, false, false, false
			toxicBlur.Enabled, toxicBlur.Size = false, 0
			if dof then dof.Enabled = false end
			setMotesEnabled(false)
			for i = 1, #BeamPool do BeamPool[i].Core.Enabled, BeamPool[i].Halo.Enabled = false, false end
			if Terrain and SavedWater then pcall(function() for k, v in pairs(SavedWater) do Terrain[k] = v end end) end
			if CloudsObj and CloudsObj.Parent then
				pcall(function()
					if SavedClouds then CloudsObj.Cover, CloudsObj.Density, CloudsObj.Color = SavedClouds.Cover, SavedClouds.Density, SavedClouds.Color
					else CloudsObj.Enabled = false end
				end)
			end
		else
			for _, item in ipairs(DisabledEffects) do
				if item.Obj and item.Obj.Parent then
					pcall(function() if item.Type == "Enabled" then item.Obj.Enabled = false elseif item.Type == "Atmo" then item.Obj.Density = 0 end end)
				end
			end
			for _, s in ipairs(SavedSkies) do if s then pcall(function() s.Parent = nil end) end end
			sky.Parent = Lighting
			Lighting.GlobalShadows, Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale = true, 1, 1

			if WeatherState.Nullscapes then
				applyNullscapeLightingByAlpha(NullMorphAlpha)
				for i = 1, #BeamPool do BeamPool[i].Core.Enabled, BeamPool[i].Halo.Enabled = false, false end
				setMotesEnabled(false)
				if Terrain and Config.EnableWaterEnhancement then
					pcall(function() Terrain.WaterColor, Terrain.WaterReflectance, Terrain.WaterTransparency, Terrain.WaterWaveSize, Terrain.WaterWaveSpeed = Color3.fromRGB(28, 36, 52), 1, 0.92, 0.14, 9 end)
				end
				if CloudsObj and CloudsObj.Parent then
					pcall(function() CloudsObj.Enabled, CloudsObj.Cover, CloudsObj.Density, CloudsObj.Color = true, 0.6, 0.8, Color3.fromRGB(230, 236, 250) end)
				end
			elseif WeatherState.Heliopolis then
				sky.SunAngularSize, sky.MoonAngularSize, sky.StarCount = 21, 11, 3000
				Lighting.GeographicLatitude, Lighting.ClockTime = 18, Config.HeliopolisClockTime or 16.8
				Lighting.Brightness = (3.1 + SkyFlashIntensity * 0.65) * (GearSettings.BrightnessScale or 1.0)
				Lighting.Ambient, Lighting.OutdoorAmbient = Color3.fromRGB(22, 32, 18), Color3.fromRGB(56, 74, 44)
				Lighting.ColorShift_Top, Lighting.ColorShift_Bottom = Color3.fromRGB(168, 212, 126), Color3.fromRGB(32, 46, 24)
				pcall(function() Lighting.ExposureCompensation, Lighting.ShadowSoftness = -0.04 + SkyFlashIntensity * 0.08 + (GearSettings.ExposureOffset or 0), 0.22 end)
				atmo.Density, atmo.Offset = 0.46, 0.14
				local hAtmo = Color3.fromRGB(94, 128, 72):Lerp(Color3.fromRGB(175, 225, 155), SkyFlashIntensity * 0.45)
				if ColorShaderState.Enabled and ColorShaderState.ApplyAtmosphere then hAtmo = hAtmo:Lerp(ColorShaderState.SelectedColor, 0.55) end
				atmo.Color, atmo.Decay, atmo.Glare, atmo.Haze = hAtmo, Color3.fromRGB(34, 48, 26), 0.30, 2.5

				sunRays.Enabled, sunRays.Intensity, sunRays.Spread = true, state.SunRays.Base * (GearSettings.SunRaysScale or 1.0), state.SunRays.Spread
				bloom.Enabled, bloom.Intensity, bloom.Size, bloom.Threshold = true, state.Bloom.Intensity + 0.04, state.Bloom.Size, state.Bloom.Threshold
				cc.Enabled, cc.Brightness = true, state.CC.Brightness + (SkyFlashIntensity * 0.04)
				cc.Contrast = state.CC.Contrast + (GearSettings.ContrastOffset or 0)
				cc.Saturation = state.CC.Saturation + (GearSettings.SaturationOffset or 0)
				local hTint = state.CC.Tint
				if ColorShaderState.Enabled and ColorShaderState.ApplyTint then hTint = hTint:Lerp(ColorShaderState.SelectedColor, 0.45) end
				cc.TintColor = hTint
				if dof then dof.Enabled, dof.FarIntensity, dof.FocusDistance, dof.InFocusRadius = not PerformanceMode, state.DOF.Far, state.DOF.Focus, state.DOF.Radius end
				setMotesEnabled(true)
				if Terrain and Config.EnableWaterEnhancement then
					pcall(function() Terrain.WaterColor, Terrain.WaterReflectance, Terrain.WaterTransparency, Terrain.WaterWaveSize, Terrain.WaterWaveSpeed = Color3.fromRGB(32, 52, 28), 0.9, 0.85, 0.25, 16 end)
				end
				if CloudsObj and CloudsObj.Parent then
					pcall(function() CloudsObj.Enabled, CloudsObj.Cover, CloudsObj.Density, CloudsObj.Color = true, 0.84, 0.94, Color3.fromRGB(82, 112, 62):Lerp(Color3.fromRGB(198, 240, 175), SkyFlashIntensity * 0.55) end)
				end
			else
				sky.SunAngularSize, sky.MoonAngularSize, sky.StarCount = 21, 11, 3000
				Lighting.GeographicLatitude, Lighting.ClockTime = 18, state.ClockTime
				Lighting.Brightness = (state.Brightness + (WeatherState.Storm and SkyFlashIntensity * 1.4 or 0)) * (GearSettings.BrightnessScale or 1.0)
				Lighting.Ambient = WeatherState.Storm and Color3.fromRGB(34, 40, 56) or state.Ambient
				Lighting.OutdoorAmbient = WeatherState.Storm and Color3.fromRGB(72, 84, 108) or state.OutdoorAmbient
				Lighting.ColorShift_Top, Lighting.ColorShift_Bottom = state.ColorShift_Top, state.ColorShift_Bottom
				pcall(function()
					Lighting.ExposureCompensation = state.ExposureCompensation + (GearSettings.ExposureOffset or 0) + (WeatherState.Storm and SkyFlashIntensity * 0.14 or 0)
					Lighting.ShadowSoftness = state.ShadowSoftness
				end)
				for k, v in pairs(state.Atmo) do atmo[k] = v end
				if WeatherState.Cherry then
					atmo.Color, atmo.Decay, atmo.Glare = atmo.Color:Lerp(Color3.fromRGB(255, 194, 220), 0.52), atmo.Decay:Lerp(Color3.fromRGB(220, 138, 178), 0.45), math.max(atmo.Glare, 0.85)
				elseif WeatherState.Storm then
					atmo.Density, atmo.Haze = math.max(atmo.Density, 0.54), math.max(atmo.Haze, 3.2)
					atmo.Color, atmo.Decay = Color3.fromRGB(92, 106, 132):Lerp(Color3.fromRGB(215, 228, 255), SkyFlashIntensity * 0.65), Color3.fromRGB(42, 50, 68)
				elseif WeatherState.Rain then
					atmo.Density, atmo.Haze, atmo.Color = math.max(atmo.Density, 0.46), math.max(atmo.Haze, 2.8), atmo.Color:Lerp(Color3.fromRGB(160, 174, 196), 0.58)
				elseif WeatherState.Snow then
					atmo.Density, atmo.Haze, atmo.Color = math.max(atmo.Density, 0.42), math.max(atmo.Haze, 2.6), atmo.Color:Lerp(Color3.fromRGB(205, 224, 248), 0.55)
				end
				if ColorShaderState.Enabled and ColorShaderState.ApplyAtmosphere then atmo.Color = atmo.Color:Lerp(ColorShaderState.SelectedColor, 0.55) end

				sunRays.Enabled, sunRays.Intensity, sunRays.Spread = true, state.SunRays.Base * (GearSettings.SunRaysScale or 1.0), state.SunRays.Spread
				bloom.Enabled = true
				bloom.Intensity = state.Bloom.Intensity + (WeatherState.Cherry and 0.16 or 0) + (WeatherState.Storm and SkyFlashIntensity * 0.18 or 0)
				bloom.Size = state.Bloom.Size + (WeatherState.Cherry and 6 or 0)
				bloom.Threshold = WeatherState.Cherry and math.max(0.95, state.Bloom.Threshold - 0.12) or state.Bloom.Threshold

				cc.Enabled, cc.Brightness = true, state.CC.Brightness + (WeatherState.Storm and SkyFlashIntensity * 0.09 or 0)
				cc.Contrast = state.CC.Contrast + (GearSettings.ContrastOffset or 0)
				cc.Saturation = state.CC.Saturation + (GearSettings.SaturationOffset or 0)
				local cTint = state.CC.Tint
				if ColorShaderState.Enabled and ColorShaderState.ApplyTint then cTint = cTint:Lerp(ColorShaderState.SelectedColor, 0.45) end
				cc.TintColor = cTint
				if dof then dof.Enabled, dof.FarIntensity, dof.FocusDistance, dof.InFocusRadius = not PerformanceMode, state.DOF.Far, state.DOF.Focus, state.DOF.Radius end
				setMotesEnabled(true)

				if Terrain and Config.EnableWaterEnhancement then
					pcall(function()
						Terrain.WaterColor = WeatherState.Storm and Color3.fromRGB(24, 48, 68) or Color3.fromRGB(16, 88, 122)
						Terrain.WaterReflectance, Terrain.WaterTransparency = 1, 0.94
						Terrain.WaterWaveSize = (WeatherState.Wind or WeatherState.Storm) and 0.28 or 0.14
						Terrain.WaterWaveSpeed = (WeatherState.Wind or WeatherState.Storm) and 16 or 8.5
					end)
				end
				if CloudsObj and CloudsObj.Parent then
					pcall(function()
						CloudsObj.Enabled = true
						CloudsObj.Cover, CloudsObj.Density = (WeatherState.Rain or WeatherState.Storm) and 0.92 or 0.60, (WeatherState.Rain or WeatherState.Storm) and 0.96 or 0.78
						local cloudCol = state.CloudColor
						if WeatherState.Cherry then cloudCol = cloudCol:Lerp(Color3.fromRGB(255, 200, 224), 0.55)
						elseif WeatherState.Storm then cloudCol = Color3.fromRGB(64, 72, 92):Lerp(Color3.fromRGB(220, 232, 255), SkyFlashIntensity * 0.75) end
						CloudsObj.Color = cloudCol
					end)
				end
			end
		end

		local _, wBlur = getWeatherBlurAndTint()
		local nBlur = state.NightBlur * (GearSettings.NightBlurScale or 1.0)
		local targetBlur = ShaderEnabled and math.max(nBlur, wBlur) or wBlur
		if WeatherState.Nullscapes then targetBlur = wBlur end
		nightBlur.Enabled = targetBlur > 0.05
		nightBlur.Size = nightBlur.Enabled and targetBlur or 0
	end

	local function updateVisualColors(state)
		local targetBeam = WeatherState.Heliopolis and Color3.fromRGB(185, 228, 128) or state.BeamColor
		if ColorShaderState.Enabled and ColorShaderState.ApplyBeams then targetBeam = ColorShaderState.SelectedColor end
		local bColor = ColorSequence.new(targetBeam)
		for i = 1, #BeamPool do BeamPool[i].Core.Color, BeamPool[i].Halo.Color = bColor, bColor end

		local targetMote = WeatherState.Heliopolis and Color3.fromRGB(175, 235, 120) or state.MoteColor
		if ColorShaderState.Enabled and ColorShaderState.ApplyMotes then targetMote = ColorShaderState.SelectedColor end
		local mColor = ColorSequence.new(targetMote)
		if PeFine and PeBokeh then PeFine.Color, PeBokeh.Color = mColor, mColor end
	end

	local function makeBeamAlphaSeq(peakA, tailA)
		return NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.24, peakA), NumberSequenceKeypoint.new(0.76, tailA), NumberSequenceKeypoint.new(1, 1) })
	end

	local activeMaxBeams = PerformanceMode and math.min(Config.MaxPooledBeams, 10) or Config.MaxPooledBeams
	if Config.EnableVolumetricBeams then
		BeamHost = makePartAnchor("__ChillBeamPool", Vector3.new(1, 1, 1))
		local beamColor, hiddenSeq, zeroVec = ColorSequence.new(ActiveState.BeamColor), NumberSequence.new(1), Vector3.new(0, 0, 0)
		for i = 1, activeMaxBeams do
			local a0, a1 = make("Attachment", BeamHost), make("Attachment", BeamHost)
			local core = make("Beam", BeamHost)
			core.Enabled, core.Attachment0, core.Attachment1, core.FaceCamera, core.Segments = false, a0, a1, true, 1
			core.Width0, core.Width1, core.LightEmission, core.LightInfluence, core.Color, core.Transparency = 1.25, 5.8, 0.92, 0, beamColor, hiddenSeq

			local halo = make("Beam", BeamHost)
			halo.Enabled, halo.Attachment0, halo.Attachment1, halo.FaceCamera, halo.Segments = false, a0, a1, true, 1
			halo.Width0, halo.Width1, halo.LightEmission, halo.LightInfluence, halo.Color, halo.Transparency = 3.2, 13.0, 0.85, 0, beamColor, hiddenSeq

			BeamPool[i] = { Top = a0, Bot = a1, Core = core, Halo = halo, CurrentAlpha = 0, TargetAlpha = 0, LastRenderedAlpha = -1, TargetTop = zeroVec, TargetBot = zeroVec, Initialized = false }
		end
	end

	if Config.EnablePollenMotes then
		MotePart = makePartAnchor("__ChillPollen", Vector3.new(32, 18, 32))
		local moteColorSeq = ColorSequence.new(ActiveState.MoteColor)
		PeFine = make("ParticleEmitter", MotePart)
		PeFine.Color, PeFine.Lifetime, PeFine.Rate, PeFine.Speed, PeFine.SpreadAngle, PeFine.LightEmission, PeFine.LightInfluence, PeFine.LockedToPart =
			moteColorSeq, NumberRange.new(4, 6.5), 7, NumberRange.new(0.18, 0.45), Vector2.new(180, 180), 1, 0, false
		PeFine.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.09), NumberSequenceKeypoint.new(1, 0) })
		PeFine.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.22), NumberSequenceKeypoint.new(0.7, 0.22), NumberSequenceKeypoint.new(1, 1) })

		PeBokeh = make("ParticleEmitter", MotePart)
		PeBokeh.Color, PeBokeh.Lifetime, PeBokeh.Rate, PeBokeh.Speed, PeBokeh.SpreadAngle, PeBokeh.LightEmission, PeBokeh.LightInfluence, PeBokeh.LockedToPart =
			moteColorSeq, NumberRange.new(5, 8), 2, NumberRange.new(0.08, 0.25), Vector2.new(180, 180), 1, 0, false
		PeBokeh.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.28), NumberSequenceKeypoint.new(1, 0) })
		PeBokeh.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.68), NumberSequenceKeypoint.new(0.65, 0.68), NumberSequenceKeypoint.new(1, 1) })
	end

	local function resetAllWeathersSilently()
		for k in pairs(WeatherState) do
			WeatherState[k] = false
			if UI.Setters[k] then UI.Setters[k](false) end
		end
	end

	local function setShaderTime(newTime)
		CurrentClockTime = newTime % 24
		ActiveState = evaluateLightingAtTime(CurrentClockTime)
		applyShaderState(ActiveState)
		updateVisualColors(ActiveState)
		if UI.TimeBox then UI.TimeBox.Text = formatClockTime(CurrentClockTime) end
	end

	local function syncColorVisuals()
		if UI.PreviewSwatch then UI.PreviewSwatch.BackgroundColor3 = ColorShaderState.SelectedColor end
		if UI.HexBox and not UI.HexBox:IsFocused() then UI.HexBox.Text = colorToHex(ColorShaderState.SelectedColor) end
		applyShaderState(ActiveState)
		updateVisualColors(ActiveState)
	end

	local function pickColorAndEnable(col)
		ColorShaderState.RgbCycle = false
		ColorShaderState.SelectedColor = col
		if not ColorShaderState.Enabled then
			ColorShaderState.Enabled = true
			if UI.Setters.ColorShader then UI.Setters.ColorShader(true) end
		end
		syncColorVisuals()
	end

	-- Heliopolis moss frame (the only original GUI element kept)
	do
		local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then
			local mossGui = make("ScreenGui", pg)
			mossGui.Name, mossGui.ResetOnSpawn, mossGui.IgnoreGuiInset, mossGui.DisplayOrder = "__ChillMossUI", false, true, 10
			UI.MossFrame = make("Frame", mossGui)
			UI.MossFrame.Name, UI.MossFrame.Size, UI.MossFrame.Position, UI.MossFrame.BackgroundTransparency, UI.MossFrame.ZIndex, UI.MossFrame.Visible =
				"__HelioMossFrame", UDim2.new(1, 0, 1, 0), UDim2.new(0, 0, 0, 0), 1, 1, WeatherState.Heliopolis
			local outerBorder = make("UIStroke", UI.MossFrame)
			outerBorder.Color, outerBorder.Transparency, outerBorder.Thickness = Color3.fromRGB(126, 206, 98), 0.42, 6
			local edgeSpecs = {
				{ UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 28), 90 },
				{ UDim2.new(0, 0, 1, -28), UDim2.new(1, 0, 0, 28), 270 },
				{ UDim2.new(0, 0, 0, 0), UDim2.new(0, 24, 1, 0), 0 },
				{ UDim2.new(1, -24, 0, 0), UDim2.new(0, 24, 1, 0), 180 },
			}
			for _, es in ipairs(edgeSpecs) do
				local band = make("Frame", UI.MossFrame)
				band.Position, band.Size, band.BackgroundColor3, band.BackgroundTransparency, band.BorderSizePixel, band.ZIndex =
					es[1], es[2], Color3.fromRGB(68, 124, 52), 0.78, 0, 1
				local grad = make("UIGradient", band)
				grad.Rotation, grad.Transparency = es[3], NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
			end
		end
	end

	-- RGB color cycle loop (previously inside the original GUI)
	trackConn(RunService.RenderStepped:Connect(function(dt)
		if not Alive then return end
		if ColorShaderState.Enabled and ColorShaderState.RgbCycle then
			ColorShaderState.RgbHue = (ColorShaderState.RgbHue + dt * 0.08) % 1
			ColorShaderState.SelectedColor = Color3.fromHSV(ColorShaderState.RgbHue, 0.72, 1.0)
			if UI.PreviewSwatch then UI.PreviewSwatch.BackgroundColor3 = ColorShaderState.SelectedColor end
			if UI.HexBox and not UI.HexBox:IsFocused() then UI.HexBox.Text = colorToHex(ColorShaderState.SelectedColor) end
			updateVisualColors(ActiveState)
		end
	end))

	-- ==========================================
	-- RAYCAST & RENDER LOOP
	-- ==========================================
	local rayParams = RaycastParams.new()
	rayParams.FilterType, rayParams.IgnoreWater = Enum.RaycastFilterType.Exclude, true

	local function refreshRayFilter()
		local filterList = {}
		if LocalPlayer and LocalPlayer.Character then filterList[#filterList + 1] = LocalPlayer.Character end
		for _, p in ipairs({ BeamHost, MotePart, WeatherSkyPart, WeatherAirPart, WeatherGroundPart, HelioPart, NullMotePart, NullBeamHostPart }) do
			if p then filterList[#filterList + 1] = p end
		end
		for _, item in ipairs(DebrisItems) do if item.Part then filterList[#filterList + 1] = item.Part end end
		for _, item in ipairs(NullShards) do if item.Part then filterList[#filterList + 1] = item.Part end end
		rayParams.FilterDescendantsInstances = filterList
	end
	refreshRayFilter()
	if LocalPlayer then trackConn(LocalPlayer.CharacterAdded:Connect(refreshRayFilter)) end

	local LocalOffsets = {
		Vector3.new(0, 2, 16), Vector3.new(-10, 2, 20), Vector3.new(10, 2, 20), Vector3.new(-20, 3, 26), Vector3.new(20, 3, 26), Vector3.new(-8, 2, 32),
		Vector3.new(8, 2, 32), Vector3.new(-28, 4, 38), Vector3.new(28, 4, 38), Vector3.new(0, 3, 42), Vector3.new(-16, 2, 12), Vector3.new(16, 2, 12),
		Vector3.new(-24, 3, 18), Vector3.new(24, 3, 18), Vector3.new(-14, 3, 46), Vector3.new(14, 3, 46), Vector3.new(-34, 4, 30), Vector3.new(34, 4, 30),
	}

	local function getCelestialDirection()
		local sunDir = Lighting:GetSunDirection()
		if sunDir.Y > 0.03 then return sunDir end
		local ok, moonDir = pcall(function() return Lighting:GetMoonDirection() end)
		if ok and moonDir and moonDir.Y > 0.03 then return moonDir end
		return Vector3.new(-sunDir.X, math.max(0.25, math.abs(sunDir.Y)), -sunDir.Z).Unit
	end

	local function updateSingleBeamSlot(slot, idx, camPos, flatRight, flatForward, lightDir)
		local offset = LocalOffsets[idx] or Vector3.new(0, 2, 24)
		local probePos = camPos + (flatRight * offset.X) + Vector3.new(0, offset.Y, 0) + (flatForward * offset.Z)
		if not workspace:Raycast(probePos, lightDir * 38, rayParams) then
			local hitGround = workspace:Raycast(probePos + Vector3.new(0, 8, 0), Vector3.new(0, -34, 0), rayParams)
			local bottomPos = hitGround and hitGround.Position or (probePos - Vector3.new(0, 10, 0))
			slot.TargetTop, slot.TargetBot, slot.TargetAlpha = bottomPos + (lightDir * 62), bottomPos - (lightDir * 4), 1
			if not slot.Initialized then slot.Top.WorldPosition, slot.Bot.WorldPosition, slot.Initialized = slot.TargetTop, slot.TargetBot, true end
		else
			slot.TargetAlpha = 0
		end
	end

	applyShaderState(ActiveState)
	applyWeatherEffects()
	updateVisualColors(ActiveState)

	local lastColorUpdate = 0
	trackConn(RunService.RenderStepped:Connect(function(dt)
		local cam = workspace.CurrentCamera
		if not cam then return end

		local now, camCF = os.clock(), cam.CFrame
		local camPos, lookVec = camCF.Position, camCF.LookVector

		if WeatherSkyPart and WeatherSkyPart.Parent then WeatherSkyPart.CFrame = CFrame.new(camPos + lookVec * 12 + Vector3.new(0, 17, 0)) end
		if WeatherAirPart and WeatherAirPart.Parent then WeatherAirPart.CFrame = CFrame.new(camPos + lookVec * 10) end
		if HelioPart and HelioPart.Parent then HelioPart.CFrame = CFrame.new(camPos + lookVec * 14) end

		if WeatherState.Heliopolis and #DebrisItems > 0 then
			for _, item in ipairs(DebrisItems) do
				if item.Part and item.Part.Parent then
					item.Offset += item.Vel * dt
					if item.Offset.X > 32 or item.Offset.Y > 22 then item.Offset = Vector3.new(-30, math.random(-2, 16), math.random(-28, 28)) end
					item.Part.CFrame = CFrame.new(camPos + item.Offset) * (item.Part.CFrame - item.Part.Position) * CFrame.Angles(item.RotSpeed.X * dt, item.RotSpeed.Y * dt, item.RotSpeed.Z * dt)
				end
			end
		end

		if (WeatherState.Heliopolis or WeatherState.Storm) and Config.EnableSoftSkyFlash then
			SkyFlashTimer -= dt
			if SkyFlashTimer <= 0 then
				local minF = WeatherState.Storm and 2.2 or (Config.SkyFlashIntervalMin or 3.5)
				local maxF = WeatherState.Storm and 5.5 or (Config.SkyFlashIntervalMax or 7.5)
				SkyFlashTimer = minF + math.random() * math.max(0.5, maxF - minF)
				SkyFlashIntensity = WeatherState.Storm and (0.65 + math.random() * 0.35) or (0.45 + math.random() * 0.35)
			end
		end

		if SkyFlashIntensity > 0.005 then
			SkyFlashIntensity = math.max(0, SkyFlashIntensity - dt * 2.4)
			if ShaderEnabled then applyShaderState(ActiveState) end
		else
			SkyFlashIntensity = 0
		end

		if Config.IndoorOcclusionCheck and (WeatherState.Rain or WeatherState.Snow or WeatherState.Cherry or WeatherState.Storm) then
			RoofCheckTick += dt
			if RoofCheckTick >= 0.25 then
				RoofCheckTick = 0
				local underNow = workspace:Raycast(camPos + Vector3.new(0, 1.5, 0), Vector3.new(0, 36, 0), rayParams) ~= nil
				if underNow ~= IsUnderRoof then IsUnderRoof = underNow; applyWeatherEffects() end
			end
		end

		if WeatherState.Rain or WeatherState.Storm or WeatherState.Cherry then
			GroundTick += dt
			if GroundTick >= (PerformanceMode and 0.065 or 0.035) then
				GroundTick = 0
				for _ = 1, ((WeatherState.Rain or WeatherState.Storm) and (PerformanceMode and 2 or 3) or 1) do
					local hit = workspace:Raycast(camPos + Vector3.new(math.random(-22, 22), 14, math.random(-22, 22)), Vector3.new(0, -48, 0), rayParams)
					if hit and not workspace:Raycast(hit.Position + Vector3.new(0, 0.25, 0), Vector3.new(0, 24, 0), rayParams) then
						WeatherGroundPart.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.06, 0))
						if WeatherState.Rain or WeatherState.Storm then RainSplashEmitter:Emit(WeatherState.Storm and 3 or 2); RainRippleEmitter:Emit(1) end
						if WeatherState.Cherry then CherryGroundEmitter:Emit(1) end
					end
				end
			end
		end

		if not ShaderEnabled then return end

		if WeatherState.Nullscapes then
			if now - NullStartTime > (Config.NullscapeStartDelay or 1.2) then
				NullMorphAlpha += (1 - NullMorphAlpha) * math.clamp(dt * 0.9, 0, 1)
				applyNullscapeLightingByAlpha(NullMorphAlpha)
			end
			if NullMotePart and NullMotePart.Parent then NullMotePart.CFrame = CFrame.new(camPos + lookVec * 16) end
			for _, item in ipairs(NullShards) do
				if item.Part and item.Part.Parent then
					item.Offset += Vector3.new(0, item.FloatSpeed * dt, 0)
					if item.Offset.Y > 24 then item.Offset = Vector3.new(math.random(-28, 28), -4, math.random(-28, 28)) end
					item.Part.CFrame = CFrame.new(camPos + item.Offset) * (item.Part.CFrame - item.Part.Position) * CFrame.Angles(item.RotSpeed.X * dt, item.RotSpeed.Y * dt, item.RotSpeed.Z * dt)
					item.Part.Transparency = 1 - math.clamp(NullMorphAlpha * 1.2, 0.15, 1)
				end
			end
			if NullBeamHostPart and (now - NullLastBeamUpdate > 0.08) then NullLastBeamUpdate = now; updateNullscapeBeams(cam) end

			local dot = math.clamp(lookVec:Dot(Lighting:GetSunDirection()), 0, 1)
			sunRays.Intensity = (lerpNum(SunsetCFG.SunInt, NullCFG.SunInt, NullMorphAlpha) + ((dot ^ 1.2) * 0.35)) * (GearSettings.SunRaysScale or 1.0)
			local targetExp = lerpNum(SunsetCFG.Exposure, NullCFG.Exposure, NullMorphAlpha) - ((dot ^ 2) * 0.25) + (GearSettings.ExposureOffset or 0)
			NullCurrentExp += (targetExp - NullCurrentExp) * math.clamp(dt * 4, 0, 1)
			pcall(function() Lighting.ExposureCompensation = NullCurrentExp end)
			return
		end

		if TimeFlowEnabled and not WeatherState.Heliopolis then
			CurrentClockTime = (CurrentClockTime + dt * ActiveFlowSpeed) % 24
			ActiveState = evaluateLightingAtTime(CurrentClockTime)
			applyShaderState(ActiveState)
			if now - lastColorUpdate >= 0.25 then
				lastColorUpdate = now
				updateVisualColors(ActiveState)
				if UI.TimeBox and not UI.TimeBox:IsFocused() then UI.TimeBox.Text = formatClockTime(CurrentClockTime) end
			end
		end

		local lightDir = getCelestialDirection()
		if MotePart and MotePart.Parent then MotePart.CFrame = CFrame.new(camPos + lookVec * 15) end
		local glareFactor = math.clamp(lookVec:Dot(lightDir), 0, 1) ^ 1.35
		sunRays.Intensity = (ActiveState.SunRays.Base + (glareFactor * ActiveState.SunRays.Boost)) * (GearSettings.SunRaysScale or 1.0)

		if Config.EnableDynamicExposure then
			bloom.Intensity = ActiveState.Bloom.Intensity + (WeatherState.Cherry and 0.16 or 0) + (glareFactor * 0.14)
			pcall(function() Lighting.ExposureCompensation = ActiveState.ExposureCompensation + (GearSettings.ExposureOffset or 0) + (WeatherState.Heliopolis and SkyFlashIntensity * 0.08 or 0) - (glareFactor * 0.14) end)
		end

		if Config.EnableVolumetricBeams and BeamHost and #BeamPool > 0 then
			local flatForward = Vector3.new(lookVec.X, 0, lookVec.Z)
			flatForward = (flatForward.Magnitude < 0.01) and Vector3.new(0, 0, -1) or flatForward.Unit
			local flatRight = Vector3.new(-flatForward.Z, 0, flatForward.X)

			local rayBudget = PerformanceMode and math.max(1, math.floor(Config.RaycastsPerFrame * 0.5)) or Config.RaycastsPerFrame
			for _ = 1, math.min(rayBudget, #BeamPool) do
				if ScanCursor > #BeamPool then ScanCursor = 1 end
				updateSingleBeamSlot(BeamPool[ScanCursor], ScanCursor, camPos, flatRight, flatForward, lightDir)
				ScanCursor = (ScanCursor % #BeamPool) + 1
			end

			local angleMult = (0.45 + 0.55 * (math.clamp(lookVec:Dot(lightDir), 0, 1) ^ 0.85)) * ActiveState.BeamStrength * (GearSettings.BeamStrengthScale or 1.0)
			local fadeStep, posStep = math.min(1, dt * Config.BeamFadeSpeed), math.min(1, dt * 10)

			for i = 1, #BeamPool do
				local slot = BeamPool[i]
				slot.CurrentAlpha += (slot.TargetAlpha - slot.CurrentAlpha) * fadeStep
				local eff = math.clamp(slot.CurrentAlpha * angleMult, 0, 1.2)
				if eff > 0.015 then
					if not slot.Core.Enabled then slot.Core.Enabled, slot.Halo.Enabled = true, true end
					if slot.Initialized then
						slot.Top.WorldPosition = slot.Top.WorldPosition:Lerp(slot.TargetTop, posStep)
						slot.Bot.WorldPosition = slot.Bot.WorldPosition:Lerp(slot.TargetBot, posStep)
					end
					if math.abs(eff - slot.LastRenderedAlpha) > 0.025 then
						slot.LastRenderedAlpha = eff
						slot.Core.Transparency = makeBeamAlphaSeq(math.clamp(1 - 0.44 * eff, 0.35, 1), math.clamp(1 - 0.28 * eff, 0.50, 1))
						slot.Halo.Transparency = makeBeamAlphaSeq(math.clamp(1 - 0.22 * eff, 0.62, 1), math.clamp(1 - 0.12 * eff, 0.78, 1))
					end
				elseif slot.Core.Enabled then
					slot.Core.Enabled, slot.Halo.Enabled, slot.LastRenderedAlpha = false, false, 0
				end
			end
		end
	end))

	env._ChillAestheticCleanup = function()
		Alive = false
		for _, conn in ipairs(Connections) do if conn then pcall(function() conn:Disconnect() end) end end
		table.clear(Connections)
		clearNullscapeEntities()
		restoreFenceShadows()
		for _, v in ipairs(CreatedInstances) do if v and v.Parent then v:Destroy() end end
		table.clear(CreatedInstances); table.clear(BeamPool); table.clear(DebrisItems)
		for _, item in ipairs(DisabledEffects) do
			if item.Obj and item.Obj.Parent then
				pcall(function() if item.Type == "Enabled" then item.Obj.Enabled = item.Prev elseif item.Type == "Atmo" then item.Obj.Density = item.Prev end end)
			end
		end
		table.clear(DisabledEffects)
		for _, s in ipairs(SavedSkies) do if s then pcall(function() s.Parent = Lighting end) end end
		table.clear(SavedSkies)
		if Terrain and SavedWater then pcall(function() for k, v in pairs(SavedWater) do Terrain[k] = v end end) end
		if SavedClouds and SavedClouds.Obj and SavedClouds.Obj.Parent then
			pcall(function() SavedClouds.Obj.Cover, SavedClouds.Obj.Density, SavedClouds.Obj.Color = SavedClouds.Cover, SavedClouds.Density, SavedClouds.Color end)
		end
		for k, v in pairs(OriginalLighting) do pcall(function() Lighting[k] = v end) end
	end

	-- ================== API for the hub Shader tab ==================
	local API = { UI = UI, Weather = WeatherState, Color = ColorShaderState, Gear = GearSettings }
	API.parseTime, API.formatTime, API.parseHex, API.toHex = parseTimeInput, formatClockTime, parseHexColor, colorToHex
	API.isShaderOn = function() return ShaderEnabled end
	API.setShader = function(v)
		ShaderEnabled = v and true or false
		if ShaderEnabled then
			PerformanceMode = false
			pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level21 end)
			applyParticleScales()
		end
		applyWeatherEffects(); applyShaderState(ActiveState); updateVisualColors(ActiveState)
	end
	API.isFlow = function() return TimeFlowEnabled end
	API.setFlow = function(v) TimeFlowEnabled = v and true or false end
	API.getFlowSpeed = function() return ActiveFlowSpeed end
	API.setFlowSpeed = function(v) ActiveFlowSpeed = v end
	API.isPerf = function() return PerformanceMode end
	API.setPerf = function(v)
		PerformanceMode = v and true or false
		pcall(function() settings().Rendering.QualityLevel = PerformanceMode and Enum.QualityLevel.Level10 or Enum.QualityLevel.Level21 end)
		applyParticleScales(); applyShaderState(ActiveState)
	end
	API.getClock = function() return CurrentClockTime end
	API.setTime = setShaderTime
	API.setWeather = function(name, v)
		v = v and true or false
		WeatherState[name] = v
		if name == "Cherry" then
			if v then ShaderEnabled = true; setShaderTime(12.5) else applyShaderState(ActiveState) end
			applyWeatherEffects()
		elseif name == "Storm" then
			SkyFlashTimer = v and 1.0 or SkyFlashTimer
			if not v then SkyFlashIntensity = 0 end
			applyWeatherEffects(); applyShaderState(ActiveState)
		elseif name == "Heliopolis" then
			if v then ShaderEnabled = true; SkyFlashTimer = 1.4 end
			applyWeatherEffects(); applyShaderState(ActiveState); updateVisualColors(ActiveState)
		elseif name == "Nullscapes" then
			if v then ShaderEnabled = true end
			applyWeatherEffects(); applyShaderState(ActiveState); updateVisualColors(ActiveState)
		elseif name == "Moon" then
			if v then
				ShaderEnabled = true
				setShaderTime(2.0)
				applyWeatherEffects()
				applyMoonVisuals(true)
			else
				applyMoonVisuals(false)
				applyWeatherEffects()
				applyShaderState(ActiveState)
			end
		else
			applyWeatherEffects(); applyShaderState(ActiveState)
		end
	end
	API.clearWeather = function()
		resetAllWeathersSilently(); applyPeakVisuals(false); applyWeatherEffects(); applyShaderState(ActiveState); updateVisualColors(ActiveState)
	end
	API.preset = function(name)
		resetAllWeathersSilently()
		ShaderEnabled = true
		if name == "Peak" then
			setShaderTime(16.8); applyWeatherEffects(); applyPeakVisuals(true)
		elseif name == "Golden" then
			applyPeakVisuals(false); setShaderTime(17.4); applyWeatherEffects()
		elseif name == "Toxic" then
			WeatherState.Heliopolis = true; SkyFlashTimer = 1.2
			applyWeatherEffects(); applyShaderState(ActiveState); updateVisualColors(ActiveState)
		elseif name == "Null" then
			WeatherState.Nullscapes = true
			applyWeatherEffects(); applyShaderState(ActiveState); updateVisualColors(ActiveState)
		end
	end
	API.pickColor = pickColorAndEnable
	API.setColorEnabled = function(v) ColorShaderState.Enabled = v and true or false; syncColorVisuals() end
	API.setRgb = function(v)
		ColorShaderState.RgbCycle = v and true or false
		if v and not ColorShaderState.Enabled then ColorShaderState.Enabled = true end
	end
	API.setColorize = function(kind, v)
		if kind == "Beams" then ColorShaderState.ApplyBeams = v; updateVisualColors(ActiveState)
		elseif kind == "Motes" then ColorShaderState.ApplyMotes = v; updateVisualColors(ActiveState)
		else ColorShaderState.ApplyAtmosphere, ColorShaderState.ApplyTint = v, v; applyShaderState(ActiveState) end
	end
	API.setGear = function(key, v)
		GearSettings[key] = v
		if key == "WeatherBlurScale" then applyWeatherEffects(); applyShaderState(ActiveState)
		elseif key == "ParticleRateScale" or key == "ParticleSizeScale" then applyParticleScales()
		elseif key == "BeamStrengthScale" then -- applied in render loop
		else applyShaderState(ActiveState) end
	end
	API.resetGear = function()
		for k in pairs(GearSettings) do GearSettings[k] = (k:find("Offset")) and 0.0 or 1.0 end
		ActiveFlowSpeed = (Config.TimeFlowSpeed and Config.TimeFlowSpeed > 0) and Config.TimeFlowSpeed or 0.08
		applyParticleScales(); applyWeatherEffects(); applyShaderState(ActiveState)
	end

	local baseCleanup = env._ChillAestheticCleanup
	API.cleanup = function()
		pcall(baseCleanup)
		if origQuality then pcall(function() settings().Rendering.QualityLevel = origQuality end) end
		Hub.shader = nil
		if Hub.shaderRefresh then pcall(Hub.shaderRefresh) end
	end

	-- Use hub input boxes so the shader auto-updates time / color
	UI.TimeBox, UI.HexBox, UI.PreviewSwatch = Hub.ui.shTimeBox, Hub.ui.shHexBox, Hub.ui.shSwatch
	if UI.TimeBox then UI.TimeBox.Text = formatClockTime(CurrentClockTime) end

	Hub.shader = API
	return API

end

function Hub.shaderEnsure()
	if Hub.shader then return Hub.shader end
	local ok, res = pcall(Hub.shaderLoad)
	if ok and res then return res end
	warn("[Hub] Shader load error: " .. tostring(res))
	pcall(function()
		if Hub.env._ChillAestheticCleanup then Hub.env._ChillAestheticCleanup() end
	end)
	Hub.shader = nil
	return nil
end

-- Terrible Onyx GUI
local function getGuiParent()
	local ok, hui = pcall(function() return gethui and gethui() end)
	return (ok and hui) and hui or player:WaitForChild("PlayerGui", 10)
end

local function round(o, r) local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, r) c.Parent = o end
local function stroke(o, col, th, tr)
	local s = Instance.new("UIStroke")
	s.Color, s.Thickness, s.Transparency, s.ApplyStrokeMode, s.Parent = col, th or 1, tr or 0, Enum.ApplyStrokeMode.Border, o
	return s
end

local function drag(frame, onTap, isLockedFn, isDragOnlyLockedFn)
	frame.Active = true
	local dragging, moved, dInp, dStart, sPos = false, false, nil, nil, nil
	frame.InputBegan:Connect(function(inp)
		if isLockedFn and isLockedFn() then return end
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, dInp, dStart, sPos = true, false, inp, inp.Position, frame.Position
			inp.Changed:Connect(function()
				if inp.UserInputState == Enum.UserInputState.End then
					local tap = dragging and not moved
					dragging = false
					if tap and onTap and not (isLockedFn and isLockedFn()) then onTap() end
				end
			end)
		end
	end)
	frame.InputChanged:Connect(function(inp)
		if isLockedFn and isLockedFn() then return end
		if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then dInp = inp end
	end)
	Hub.track(UIS.InputChanged:Connect(function(inp)
		if isLockedFn and isLockedFn() then dragging = false return end
		if dragging and inp == dInp and dStart and sPos then
			if isDragOnlyLockedFn and isDragOnlyLockedFn() then return end
			local d = inp.Position - dStart
			if d.Magnitude > 5 then moved = true end
			frame.Position = UDim2.new(sPos.X.Scale, sPos.X.Offset + d.X, sPos.Y.Scale, sPos.Y.Offset + d.Y)
		end
	end))
end

local function createGui()
	Hub.ui = {}
	local pg = getGuiParent()
	if not pg then return end
	local old = pg:FindFirstChild("UniversalGuiV7")
	if old then pcall(function() old:Destroy() end) end

	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.ZIndexBehavior, gui.Parent = "UniversalGuiV7", false, Enum.ZIndexBehavior.Sibling, pg

	local blk = Instance.new("Frame")
	blk.Name, blk.Size, blk.Position, blk.BackgroundColor3, blk.BorderSizePixel, blk.ZIndex, blk.Active, blk.Visible, blk.Parent =
		"BlackOverlay", UDim2.fromScale(1.2, 1.2), UDim2.fromScale(-0.1, -0.1), Color3.new(), 0, 1, false, false, gui
	blackScreenOverlay = blk

	local aimMenuOpen = false
	local lockedFramePos = nil
	local function isGuiLocked() return aimMenuOpen or Hub.draggingScale end
	Hub.isDragLocked = function() return isGuiLocked() or Hub.dragLocked == true end

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name, toggleBtn.Size, toggleBtn.Position, toggleBtn.BackgroundColor3, toggleBtn.Text, toggleBtn.AutoButtonColor, toggleBtn.BorderSizePixel, toggleBtn.ClipsDescendants, toggleBtn.ZIndex, toggleBtn.Parent =
		"ToggleBtn", UDim2.fromOffset(58, 58), UDim2.new(0, 12, 0.36, 0), T.panelBg, "", false, 0, true, 10, gui
	round(toggleBtn, 14) stroke(toggleBtn, T.borderFocus, 1.5, 0.05)

	do
		local tIcon = Instance.new("ImageLabel")
		tIcon.Name = "GameThumb"
		tIcon.Size = UDim2.fromScale(1, 1)
		tIcon.BackgroundTransparency = 1
		tIcon.ScaleType = Enum.ScaleType.Crop
		tIcon.Image = (game.GameId and game.GameId > 0) and ("rbxthumb://type=GameIcon&id=" .. tostring(game.GameId) .. "&w=150&h=150") or ""
		tIcon.ZIndex = 10
		tIcon.Parent = toggleBtn
		round(tIcon, 14)
	end

	local dot = Instance.new("Frame")
	dot.Position, dot.Size, dot.BackgroundColor3, dot.BorderSizePixel, dot.ZIndex, dot.Parent = UDim2.new(1, -13, 1, -13), UDim2.fromOffset(11, 11), T.dotIdle, 0, 12, toggleBtn
	round(dot, 99) stroke(dot, Color3.fromRGB(255, 255, 255), 1, 0.1)

	local tLbl = Instance.new("TextLabel")
	tLbl.Visible = false
	tLbl.Size, tLbl.BackgroundTransparency, tLbl.TextColor3, tLbl.Font, tLbl.TextSize, tLbl.Text, tLbl.ZIndex, tLbl.Parent =
		UDim2.fromScale(1, 1), 1, T.textInk, Enum.Font.GothamBold, 9, "", 11, toggleBtn

	local pad, gap, hh, bh, tbh, pw = 6, 4, 24, 74, 23, 390
	local ph = pad * 2 + hh + gap + bh + gap + tbh
	local centerPos = UDim2.new(0.5, 0, 0.5, 0)
	local startPos = UDim2.new(0.5, 0, 0.5, 14)

	local mf = Instance.new("Frame")
	mf.AnchorPoint = Vector2.new(0.5, 0.5)
	mf.Size, mf.Position, mf.BackgroundColor3, mf.BackgroundTransparency, mf.BorderSizePixel, mf.ZIndex, mf.Parent =
		UDim2.fromOffset(pw, ph), centerPos, T.panelBg, 0.03, 0, 5, gui
	round(mf, 14) stroke(mf, T.borderFocus, 1.4, 0.35) drag(mf, nil, isGuiLocked, function() return Hub.dragLocked == true end)
	local mfGrad = Instance.new("UIGradient", mf)
	mfGrad.Rotation = 90
	mfGrad.Color = ColorSequence.new(Color3.fromRGB(252, 254, 255), Color3.fromRGB(235, 244, 255))

	-- Right-edge Vertical UI Scale Slider (attached directly to `mf`)
	Hub.ui.uiScale = Instance.new("UIScale")
	Hub.ui.uiScale.Scale = Hub.uiScaleVal
	Hub.ui.uiScale.Parent = mf

	Hub.ui.scaleBar = Instance.new("Frame")
	Hub.ui.scaleBar.Name = "UiScaleBar"
	Hub.ui.scaleBar.Position = UDim2.fromOffset(pad, pad)
	Hub.ui.scaleBar.Size = UDim2.new(0, 14, 1, -pad * 2)
	Hub.ui.scaleBar.BackgroundColor3 = T.headerBg
	Hub.ui.scaleBar.BackgroundTransparency = 0.05
	Hub.ui.scaleBar.BorderSizePixel = 0
	Hub.ui.scaleBar.Active = true
	Hub.ui.scaleBar.ZIndex = 7
	Hub.ui.scaleBar.Parent = mf
	round(Hub.ui.scaleBar, 7)
	stroke(Hub.ui.scaleBar, T.borderSoft, 0.9, 0.15)
	Hub.ui.scaleBarGrad = Instance.new("UIGradient", Hub.ui.scaleBar)
	Hub.ui.scaleBarGrad.Rotation = 90
	Hub.ui.scaleBarGrad.Color = ColorSequence.new(Color3.fromRGB(224, 241, 255), Color3.fromRGB(205, 230, 255))

	Hub.ui.scaleTrack = Instance.new("Frame")
	Hub.ui.scaleTrack.Name = "Track"
	Hub.ui.scaleTrack.AnchorPoint = Vector2.new(0.5, 0.5)
	Hub.ui.scaleTrack.Position = UDim2.fromScale(0.5, 0.5)
	Hub.ui.scaleTrack.Size = UDim2.new(0, 4, 1, -22)
	Hub.ui.scaleTrack.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	Hub.ui.scaleTrack.BackgroundTransparency = 0.35
	Hub.ui.scaleTrack.BorderSizePixel = 0
	Hub.ui.scaleTrack.ZIndex = 8
	Hub.ui.scaleTrack.Parent = Hub.ui.scaleBar
	round(Hub.ui.scaleTrack, 99)

	Hub.ui.scaleFill = Instance.new("Frame")
	Hub.ui.scaleFill.Name = "Fill"
	Hub.ui.scaleFill.AnchorPoint = Vector2.new(0.5, 1)
	Hub.ui.scaleFill.Position = UDim2.new(0.5, 0, 1, 0)
	Hub.ui.scaleFill.Size = UDim2.new(1, 0, 0.2, 0)
	Hub.ui.scaleFill.BackgroundColor3 = T.btnActive
	Hub.ui.scaleFill.BorderSizePixel = 0
	Hub.ui.scaleFill.ZIndex = 8
	Hub.ui.scaleFill.Parent = Hub.ui.scaleTrack
	round(Hub.ui.scaleFill, 99)

	Hub.ui.scaleKnob = Instance.new("Frame")
	Hub.ui.scaleKnob.Name = "Knob"
	Hub.ui.scaleKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	Hub.ui.scaleKnob.Position = UDim2.new(0.5, 0, 0.8, 0)
	Hub.ui.scaleKnob.Size = UDim2.fromOffset(10, 18)
	Hub.ui.scaleKnob.BackgroundColor3 = T.btnActive
	Hub.ui.scaleKnob.BorderSizePixel = 0
	Hub.ui.scaleKnob.ZIndex = 9
	Hub.ui.scaleKnob.Parent = Hub.ui.scaleTrack
	round(Hub.ui.scaleKnob, 5)
	stroke(Hub.ui.scaleKnob, T.textLight, 1.1, 0.15)


	Hub.ui.scaleTip = Instance.new("TextLabel")
	Hub.ui.scaleTip.Name = "ScaleTip"
	Hub.ui.scaleTip.AnchorPoint = Vector2.new(0.5, 1)
	Hub.ui.scaleTip.Position = UDim2.new(0.5, 0, 0, -4)
	Hub.ui.scaleTip.Size = UDim2.fromOffset(34, 14)
	Hub.ui.scaleTip.BackgroundColor3 = T.btnActive
	Hub.ui.scaleTip.TextColor3 = T.textLight
	Hub.ui.scaleTip.Font = Enum.Font.GothamBold
	Hub.ui.scaleTip.TextSize = 8
	Hub.ui.scaleTip.Text = "1.00x"
	Hub.ui.scaleTip.Visible = false
	Hub.ui.scaleTip.ZIndex = 12
	Hub.ui.scaleTip.Parent = Hub.ui.scaleBar
	round(Hub.ui.scaleTip, 5)

	local hdr = Instance.new("Frame")
	local cx = pad + 18
	local railW = 10
	hdr.Position, hdr.Size, hdr.BackgroundColor3, hdr.BorderSizePixel, hdr.ZIndex, hdr.Parent =
		UDim2.fromOffset(cx, pad), UDim2.fromOffset(pw - cx - pad, hh), T.headerBg, 0, 6, mf
	round(hdr, 10) stroke(hdr, T.borderSoft, 0.9, 0.15)
	local hdrGrad = Instance.new("UIGradient", hdr)
	hdrGrad.Rotation = 0
	hdrGrad.Color = ColorSequence.new(Color3.fromRGB(210, 233, 255), Color3.fromRGB(232, 245, 255))

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Position, titleLbl.Size, titleLbl.BackgroundTransparency, titleLbl.TextColor3, titleLbl.Font, titleLbl.TextSize, titleLbl.TextXAlignment, titleLbl.Text, titleLbl.ZIndex, titleLbl.Parent =
		UDim2.fromOffset(6, 0), UDim2.fromOffset(64, hh), 1, T.textInk, Enum.Font.GothamBold, 8, Enum.TextXAlignment.Left, "Terrible Onyx", 7, hdr

	local fpsLbl = Instance.new("TextLabel")
	fpsLbl.Position, fpsLbl.Size, fpsLbl.BackgroundTransparency, fpsLbl.TextColor3, fpsLbl.Font, fpsLbl.TextSize, fpsLbl.TextXAlignment, fpsLbl.Text, fpsLbl.ZIndex, fpsLbl.Parent =
		UDim2.fromOffset(71, 0), UDim2.fromOffset(50, hh), 1, T.textSub, Enum.Font.GothamBold, 7, Enum.TextXAlignment.Left, "60 FPS|0ms", 7, hdr

	local pill = Instance.new("Frame")
	pill.Visible = false
	pill.Position, pill.Size, pill.BackgroundColor3, pill.BorderSizePixel, pill.ZIndex, pill.Parent =
		UDim2.new(1, -148, 0.5, -8), UDim2.fromOffset(60, 16), T.pillBg, 0, 7, hdr
	round(pill, 6) stroke(pill, T.borderSoft, 0.75, 0.25)

	local stLbl = Instance.new("TextLabel")
	stLbl.Size, stLbl.BackgroundTransparency, stLbl.TextColor3, stLbl.Font, stLbl.TextSize, stLbl.Text, stLbl.ZIndex, stLbl.Parent =
		UDim2.fromScale(1, 1), 1, T.textSub, Enum.Font.GothamBold, 8.5, "FLY • 50", 8, pill

	Hub.ui.hdrSearchBox = Instance.new("TextBox")
	Hub.ui.hdrSearchBox.Name = "HdrSearchBox"
	Hub.ui.hdrSearchBox.Position = UDim2.new(0, 123, 0.5, -8)
	Hub.ui.hdrSearchBox.Size = UDim2.new(1, -288, 0, 16)
	Hub.ui.hdrSearchBox.BackgroundColor3 = T.pillBg
	Hub.ui.hdrSearchBox.BackgroundTransparency = 0.08
	Hub.ui.hdrSearchBox.BorderSizePixel = 0
	Hub.ui.hdrSearchBox.ClearTextOnFocus = false
	Hub.ui.hdrSearchBox.Font = Enum.Font.Gotham
	Hub.ui.hdrSearchBox.TextSize = 8
	Hub.ui.hdrSearchBox.TextXAlignment = Enum.TextXAlignment.Left
	Hub.ui.hdrSearchBox.TextColor3 = T.textInk
	Hub.ui.hdrSearchBox.PlaceholderColor3 = T.textSub
	Hub.ui.hdrSearchBox.PlaceholderText = "Search..."
	Hub.ui.hdrSearchBox.Text = ""
	Hub.ui.hdrSearchBox.ZIndex = 9
	Hub.ui.hdrSearchBox.Parent = hdr
	round(Hub.ui.hdrSearchBox, 5)
	Hub.ui.hdrSearchStroke = stroke(Hub.ui.hdrSearchBox, T.borderSoft, 0.75, 0.2)
	do
		local p = Instance.new("UIPadding", Hub.ui.hdrSearchBox)
		p.PaddingLeft = UDim.new(0, 5)
		p.PaddingRight = UDim.new(0, 4)
	end

	Hub.pin = Hub.pin or { mode = false, count = 0, items = {} }
	Hub.ui.pinBtn = Instance.new("TextButton")
	Hub.ui.pinBtn.Name = "PinShortcutBtn"
	Hub.ui.pinBtn.Position, Hub.ui.pinBtn.Size, Hub.ui.pinBtn.BackgroundColor3, Hub.ui.pinBtn.TextColor3, Hub.ui.pinBtn.Font, Hub.ui.pinBtn.TextSize, Hub.ui.pinBtn.Text, Hub.ui.pinBtn.BorderSizePixel, Hub.ui.pinBtn.ZIndex, Hub.ui.pinBtn.Parent =
		UDim2.new(1, -85, 0.5, -8), UDim2.fromOffset(42, 16), T.btnSkyDeep, T.textInk, Enum.Font.GothamBold, 8, "Set Key", 0, 7, hdr
	round(Hub.ui.pinBtn, 5) stroke(Hub.ui.pinBtn, T.borderSoft, 0.75, 0.2)
	Hub.tweenCancelToken = Hub.tweenCancelToken or 0
	Hub.stopAllTweens = function()
		Hub.tweenCancelToken = (Hub.tweenCancelToken or 0) + 1
		if Hub.tweenCfg and Hub.tweenCfg.activeTween then
			pcall(function() Hub.tweenCfg.activeTween:Cancel() end)
			Hub.tweenCfg.activeTween = nil
		end
		if Hub.farm and Hub.farm.activeTween then
			pcall(function() Hub.farm.activeTween:Cancel() end)
			Hub.farm.activeTween = nil
		end
		local _, hrp = getChar()
		if hrp then
			pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
		end
	end
	Hub.ui.stopTweenBtn = Instance.new("TextButton")
	Hub.ui.stopTweenBtn.Name = "StopTweenBtn"
	Hub.ui.stopTweenBtn.Position, Hub.ui.stopTweenBtn.Size, Hub.ui.stopTweenBtn.BackgroundColor3, Hub.ui.stopTweenBtn.TextColor3, Hub.ui.stopTweenBtn.Font, Hub.ui.stopTweenBtn.TextSize, Hub.ui.stopTweenBtn.Text, Hub.ui.stopTweenBtn.BorderSizePixel, Hub.ui.stopTweenBtn.ZIndex, Hub.ui.stopTweenBtn.Parent =
		UDim2.new(1, -121, 0.5, -8), UDim2.fromOffset(33, 16), Color3.fromRGB(220, 38, 38), Color3.fromRGB(255, 255, 255), Enum.Font.GothamBold, 7.5, "Stop", 0, 8, hdr
	round(Hub.ui.stopTweenBtn, 5) stroke(Hub.ui.stopTweenBtn, Color3.fromRGB(248, 113, 113), 0.75, 0.2)
	Hub.ui.stopTweenBtn.MouseButton1Click:Connect(function()
		if Hub.stopAllTweens then Hub.stopAllTweens() end
		Hub.ui.stopTweenBtn.Text = "OK"
		task.delay(0.6, function()
			if Hub.ui.stopTweenBtn then Hub.ui.stopTweenBtn.Text = "Stop" end
		end)
	end)
	Hub.dragLocked = Hub.dragLocked or false
	Hub.ui.lockDragBtn = Instance.new("TextButton")
	Hub.ui.lockDragBtn.Name = "LockDragBtn"
	Hub.ui.lockDragBtn.Position, Hub.ui.lockDragBtn.Size, Hub.ui.lockDragBtn.BackgroundColor3, Hub.ui.lockDragBtn.TextColor3, Hub.ui.lockDragBtn.Font, Hub.ui.lockDragBtn.TextSize, Hub.ui.lockDragBtn.Text, Hub.ui.lockDragBtn.BorderSizePixel, Hub.ui.lockDragBtn.ZIndex, Hub.ui.lockDragBtn.Parent =
		UDim2.new(1, -162, 0.5, -8), UDim2.fromOffset(38, 16), T.btnSky, T.textInk, Enum.Font.GothamBold, 7.5, "Drag", 0, 8, hdr
	round(Hub.ui.lockDragBtn, 5)
	Hub.ui.lockDragStroke = stroke(Hub.ui.lockDragBtn, T.borderSoft, 0.75, 0.2)
	Hub.syncLockDragBtn = function()
		local b = Hub.ui.lockDragBtn
		if not b then return end
		if Hub.dragLocked then
			b.Text = "Lock"
			b.BackgroundColor3 = Color3.fromRGB(245, 158, 11)
			b.TextColor3 = Color3.fromRGB(15, 23, 42)
			Hub.ui.lockDragStroke.Color = Color3.fromRGB(253, 224, 71)
		else
			b.Text = "Drag"
			b.BackgroundColor3 = T.btnSky
			b.TextColor3 = T.textInk
			Hub.ui.lockDragStroke.Color = T.borderSoft
		end
	end
	Hub.ui.lockDragBtn.MouseButton1Click:Connect(function()
		Hub.dragLocked = not Hub.dragLocked
		Hub.syncLockDragBtn()
	end)
	Hub.syncLockDragBtn()
	Hub.ui.hdrPickPill = Instance.new("TextButton")
	Hub.ui.hdrPickPill.Name = "HdrPickStatusPill"
	Hub.ui.hdrPickPill.AnchorPoint = Vector2.new(0.5, 1)
	Hub.ui.hdrPickPill.Position = UDim2.new(0.5, 0, 0, -4)
	Hub.ui.hdrPickPill.Size = UDim2.fromOffset(118, 17)
	Hub.ui.hdrPickPill.BackgroundColor3 = Color3.fromRGB(37, 99, 235)
	Hub.ui.hdrPickPill.TextColor3 = Color3.fromRGB(255, 255, 255)
	Hub.ui.hdrPickPill.Font = Enum.Font.GothamBold
	Hub.ui.hdrPickPill.TextSize = 8.5
	Hub.ui.hdrPickPill.Text = "Picking... (Tap to cancel)"
	Hub.ui.hdrPickPill.BorderSizePixel = 0
	Hub.ui.hdrPickPill.ZIndex = 20
	Hub.ui.hdrPickPill.Visible = false
	Hub.ui.hdrPickPill.Parent = hdr
	round(Hub.ui.hdrPickPill, 8)
	stroke(Hub.ui.hdrPickPill, Color3.fromRGB(147, 197, 253), 1, 0.1)
	local minBtn = Instance.new("TextButton")
	minBtn.Position, minBtn.Size, minBtn.BackgroundColor3, minBtn.TextColor3, minBtn.Font, minBtn.TextSize, minBtn.Text, minBtn.BorderSizePixel, minBtn.ZIndex, minBtn.Parent =
		UDim2.new(1, -40, 0.5, -8), UDim2.fromOffset(17, 16), T.closeBg, T.closeText, Enum.Font.GothamBold, 11.5, "−", 0, 7, hdr
	round(minBtn, 5) stroke(minBtn, T.borderSoft, 0.75, 0.2)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Position, closeBtn.Size, closeBtn.BackgroundColor3, closeBtn.TextColor3, closeBtn.Font, closeBtn.TextSize, closeBtn.Text, closeBtn.BorderSizePixel, closeBtn.ZIndex, closeBtn.Parent =
		UDim2.new(1, -20, 0.5, -8), UDim2.fromOffset(17, 16), Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), Enum.Font.GothamBold, 10, "×", 0, 7, hdr
	round(closeBtn, 5) stroke(closeBtn, Color3.fromRGB(252, 165, 165), 0.75, 0.2)

	local iw, by, tby = pw - cx - pad - railW - 2, pad + hh + gap, pad + hh + gap + bh + gap
	local function mkPage(name)
		local p = Instance.new("Frame")
		p.Name, p.Position, p.Size, p.BackgroundTransparency, p.BorderSizePixel, p.ZIndex, p.Visible, p.Parent =
			name, UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
		return p
	end

	local pages = {
		Fly = mkPage("FlyPage"), Walk = mkPage("WalkPage"), Jump = mkPage("JumpPage"),
		Anti = mkPage("AntiPage"), Player = mkPage("PlayerPage"),
	}

	local scrollHints = {}
	local scrollThemeUpdaters = {}
	local function attachScrollHint(sf)
		sf.ScrollBarThickness = 0

		local trackW = 8
		local track = Instance.new("Frame")
		track.Name = sf.Name .. "ScrollLever"
		track.AnchorPoint = Vector2.new(1, 0)
		track.Position = UDim2.fromOffset(pw - pad, by + 1)
		track.Size = UDim2.fromOffset(trackW, bh - 2)
		track.BackgroundColor3 = T.headerBg
		track.BackgroundTransparency = 0.2
		track.BorderSizePixel = 0
		track.ClipsDescendants = true
		track.Active = true
		track.ZIndex = 12
		track.Visible = false
		track.Parent = mf
		round(track, 99)
		local trackStroke = stroke(track, T.borderSoft, 0.75, 0.25)

		-- Pure Scale sizing/positioning so UIScale (0.5x..3.0x) NEVER overflows the GUI!
		local thumb = Instance.new("Frame")
		thumb.Name = "Thumb"
		thumb.AnchorPoint = Vector2.new(0.5, 0)
		thumb.Position = UDim2.new(0.5, 0, 0, 0)
		thumb.Size = UDim2.new(0, 5, 0.35, 0)
		thumb.BackgroundColor3 = T.btnActive
		thumb.BorderSizePixel = 0
		thumb.Active = false
		thumb.ZIndex = 13
		thumb.Parent = track
		round(thumb, 99)

		local endDot = Instance.new("Frame")
		endDot.Name = "EndDot"
		endDot.AnchorPoint = Vector2.new(0.5, 1)
		endDot.Position = UDim2.new(0.5, 0, 1, -1)
		endDot.Size = UDim2.fromOffset(3, 3)
		endDot.BackgroundColor3 = T.borderFocus
		endDot.BackgroundTransparency = 0.35
		endDot.BorderSizePixel = 0
		endDot.ZIndex = 12
		endDot.Parent = track
		round(endDot, 99)

		local dragging = false
		local dragInp = nil

		local function setScrollFromScreenY(screenY)
			local tTop = track.AbsolutePosition.Y
			local tH = math.max(1, track.AbsoluteSize.Y)
			local thumbH = thumb.AbsoluteSize.Y
			local travel = math.max(1, tH - thumbH)
			local ratio = math.clamp((screenY - tTop - thumbH * 0.5) / travel, 0, 1)
			local viewLocal = math.max(1, sf.Size.Y.Offset)
			local maxY = math.max(0, sf.CanvasSize.Y.Offset - viewLocal)
			sf.CanvasPosition = Vector2.new(0, ratio * maxY)
		end

		track.InputBegan:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragInp = inp
				setScrollFromScreenY(inp.Position.Y)
			end
		end)
		Hub.track(UIS.InputChanged:Connect(function(inp)
			if not dragging then return end
			if inp.UserInputType == Enum.UserInputType.MouseMovement or inp == dragInp then
				setScrollFromScreenY(inp.Position.Y)
			end
		end))
		Hub.track(UIS.InputEnded:Connect(function(inp)
			if dragging and (inp == dragInp or inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
				dragging = false
				dragInp = nil
			end
		end))

		local function updHint()
			-- Use local unscaled offsets so UIScale never doubles pixel heights
			local viewLocal = math.max(1, sf.Size.Y.Offset)
			local totalLocal = math.max(1, sf.CanvasSize.Y.Offset)
			local maxY = math.max(0, totalLocal - viewLocal)
			local canScroll = sf.Visible and maxY > 4
			track.Visible = canScroll
			if not canScroll then return end

			local thumbScaleH = math.clamp(viewLocal / totalLocal, 0.18, 0.85)
			local pct = math.clamp(sf.CanvasPosition.Y / math.max(1, maxY), 0, 1)
			local thumbScaleY = (1 - thumbScaleH) * pct
			thumb.Size = UDim2.new(0, 5, thumbScaleH, 0)
			thumb.Position = UDim2.new(0.5, 0, thumbScaleY, 0)
			endDot.Visible = pct < 0.96
		end

		local function updTheme()
			local dark = Hub.darkTheme
			track.BackgroundColor3 = dark and Color3.fromRGB(32, 46, 70) or T.headerBg
			if trackStroke then trackStroke.Color = dark and Color3.fromRGB(82, 120, 174) or T.borderSoft end
			thumb.BackgroundColor3 = dark and Color3.fromRGB(76, 162, 255) or T.btnActive
			endDot.BackgroundColor3 = dark and Color3.fromRGB(96, 180, 255) or T.borderFocus
		end

		sf:GetPropertyChangedSignal("CanvasPosition"):Connect(updHint)
		sf:GetPropertyChangedSignal("CanvasSize"):Connect(updHint)
		sf:GetPropertyChangedSignal("Visible"):Connect(updHint)
		scrollHints[sf] = updHint
		table.insert(scrollThemeUpdaters, updTheme)
		updTheme()
		updHint()
	end

	local cScroll = Instance.new("ScrollingFrame")
	cScroll.Name, cScroll.Position, cScroll.Size, cScroll.BackgroundTransparency, cScroll.BorderSizePixel, cScroll.ZIndex, cScroll.Visible, cScroll.Parent =
		"CombatPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
	cScroll.ScrollingDirection, cScroll.ScrollBarThickness, cScroll.ScrollBarImageColor3, cScroll.ScrollBarImageTransparency, cScroll.CanvasSize, cScroll.ElasticBehavior =
		Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 116), Enum.ElasticBehavior.WhenScrollable
	pages.Combat = cScroll
	attachScrollHint(cScroll)

	local vScroll = Instance.new("ScrollingFrame")
	vScroll.Name, vScroll.Position, vScroll.Size, vScroll.BackgroundTransparency, vScroll.BorderSizePixel, vScroll.ZIndex, vScroll.Visible, vScroll.Parent =
		"VisualPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
	vScroll.ScrollingDirection, vScroll.ScrollBarThickness, vScroll.ScrollBarImageColor3, vScroll.ScrollBarImageTransparency, vScroll.CanvasSize, vScroll.ElasticBehavior =
		Enum.ScrollingDirection.Y, 5, T.borderFocus, 0.06, UDim2.fromOffset(0, 282), Enum.ElasticBehavior.WhenScrollable
	pages.Visual = vScroll
	attachScrollHint(vScroll)

	local posTween = nil
	local function cancelPosTween()
		if posTween then pcall(function() posTween:Cancel() end) posTween = nil end
	end

	local function mkBtn(par, name, x, y, w, h, bg, fg, txt, fs)
		local b = Instance.new("TextButton")
		b.Name, b.Position, b.Size, b.BackgroundColor3, b.TextColor3, b.Font, b.TextSize, b.Text, b.BorderSizePixel, b.ZIndex, b.Parent =
			name, UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), bg, fg or T.textInk, Enum.Font.GothamBold, fs or 10, txt, 0, 7, par
		b.AutoButtonColor = false
		round(b, 7) stroke(b, T.borderSoft, 0.85, 0.18)
		local ts = game:GetService("TweenService")
		local ti = TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local hover = false
		b.MouseEnter:Connect(function()
			hover = true
			ts:Create(b, ti, { BackgroundTransparency = 0.14 }):Play()
		end)
		b.MouseLeave:Connect(function()
			hover = false
			ts:Create(b, ti, { BackgroundTransparency = 0 }):Play()
		end)
		b.MouseButton1Down:Connect(function()
			ts:Create(b, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.26 }):Play()
		end)
		b.MouseButton1Up:Connect(function()
			ts:Create(b, ti, { BackgroundTransparency = hover and 0.14 or 0 }):Play()
		end)
		return b
	end

	local function mkBox(par, name, x, y, w, h, val, fs)
		local bx = Instance.new("TextBox")
		bx.Name, bx.Position, bx.Size, bx.BackgroundColor3, bx.TextColor3, bx.Font, bx.TextSize, bx.ClearTextOnFocus, bx.Text, bx.BorderSizePixel, bx.ZIndex, bx.Parent =
			name, UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), T.pillBg, T.textInk, Enum.Font.GothamBold, fs or 10.5, false, tostring(val), 0, 7, par
		round(bx, 7) stroke(bx, T.borderFocus, 1.05, 0)
		return bx
	end


	-- Shared dropdown: scrolling list + search box
	Hub.closePicker = function()
		local P = Hub.ui.pop
		if P then
			P.frame.Visible = false
			P.catcher.Visible = false
		end
	end

	Hub.openPicker = function(anchor, cfg)
		local P = Hub.ui.pop
		if not P then
			P = {}
			Hub.ui.pop = P
			P.catcher = Instance.new("TextButton")
			P.catcher.Name, P.catcher.BackgroundTransparency, P.catcher.Text, P.catcher.AutoButtonColor, P.catcher.BorderSizePixel, P.catcher.ZIndex, P.catcher.Visible, P.catcher.Parent =
				"PickerCatcher", 1, "", false, 0, 18, false, mf
			P.frame = Instance.new("Frame")
			P.frame.Name, P.frame.BorderSizePixel, P.frame.ZIndex, P.frame.Visible, P.frame.Parent = "PickerPopup", 0, 20, false, mf
			round(P.frame, 8) stroke(P.frame, T.borderFocus, 1.2, 0.05)

			P.search = Instance.new("TextBox")
			P.search.Name, P.search.Position, P.search.Size, P.search.Font, P.search.TextSize, P.search.PlaceholderText, P.search.ClearTextOnFocus, P.search.Text, P.search.BorderSizePixel, P.search.ZIndex, P.search.Parent =
				"Search", UDim2.fromOffset(4, 4), UDim2.new(1, -8, 0, 20), Enum.Font.GothamBold, 9.5, "Search...", false, "", 0, 21, P.frame
			P.search.PlaceholderColor3 = T.textSub
			P.search.TextXAlignment = Enum.TextXAlignment.Left
			round(P.search, 6) stroke(P.search, T.borderSoft, 1, 0)
			local sPad = Instance.new("UIPadding")
			sPad.PaddingLeft, sPad.Parent = UDim.new(0, 6), P.search

			P.list = Instance.new("ScrollingFrame")
			P.list.Name, P.list.BackgroundTransparency, P.list.BorderSizePixel, P.list.ZIndex, P.list.Parent = "List", 1, 0, 21, P.frame
			P.list.ScrollingDirection, P.list.ScrollBarThickness, P.list.ScrollBarImageColor3, P.list.AutomaticCanvasSize, P.list.CanvasSize =
				Enum.ScrollingDirection.Y, 3, T.borderFocus, Enum.AutomaticSize.Y, UDim2.fromOffset(0, 0)
			local lLay = Instance.new("UIListLayout")
			lLay.Padding, lLay.SortOrder, lLay.Parent = UDim.new(0, 2), Enum.SortOrder.LayoutOrder, P.list

			P.catcher.MouseButton1Click:Connect(function() Hub.closePicker() end)
			P.search:GetPropertyChangedSignal("Text"):Connect(function()
				if P.render then P.render() end
			end)
		end

		local dark = Hub.darkTheme
		local cBg = dark and Color3.fromRGB(28, 39, 58) or T.panelBg
		local cRow = dark and Color3.fromRGB(40, 54, 80) or T.btnIce
		local cInk = dark and T.textLight or T.textInk
		P.frame.BackgroundColor3 = cBg
		P.search.BackgroundColor3 = dark and Color3.fromRGB(36, 49, 72) or T.pillBg
		P.search.TextColor3 = cInk
		P.search.Visible = cfg.searchable and true or false
		local topY = cfg.searchable and 28 or 4

		P.render = nil
		P.search.Text = ""

		local function place(frameH)
			local sc = Hub.ui.uiScale.Scale
			local mfPos = mf.AbsolutePosition
			local aPos, aSize = anchor.AbsolutePosition, anchor.AbsoluteSize
			local screen = gui.AbsoluteSize
			local w = math.max(aSize.X / sc, 130)
			local x = (aPos.X - mfPos.X) / sc
			local y = (aPos.Y + aSize.Y - mfPos.Y) / sc + 2
			if aPos.Y + aSize.Y + (frameH + 4) * sc > screen.Y - 4 then
				y = (aPos.Y - mfPos.Y) / sc - frameH - 2
			end
			if aPos.X + w * sc > screen.X - 4 then
				x = x - ((aPos.X + w * sc) - (screen.X - 4)) / sc
			end
			P.frame.Position = UDim2.fromOffset(x, y)
			P.frame.Size = UDim2.fromOffset(w, frameH)
			P.catcher.Position = UDim2.fromOffset(-mfPos.X / sc, -mfPos.Y / sc)
			P.catcher.Size = UDim2.fromOffset(screen.X / sc, screen.Y / sc)
		end

		P.render = function()
			for _, ch in ipairs(P.list:GetChildren()) do
				if ch:IsA("GuiObject") then ch:Destroy() end
			end
			local q = P.search.Text:lower()
			local n = 0
			for i, o in ipairs(cfg.options()) do
				if q == "" or o.text:lower():find(q, 1, true) then
					n += 1
					local sel = (o.value == cfg.current)
					local b = Instance.new("TextButton")
					b.Name, b.LayoutOrder, b.Size, b.BackgroundColor3, b.TextColor3, b.Font, b.TextSize, b.Text, b.BorderSizePixel, b.ZIndex, b.Parent =
						"Opt" .. i, i, UDim2.new(1, -6, 0, 18), sel and T.btnActive or cRow, sel and T.textLight or cInk, Enum.Font.GothamBold, 9, o.text, 0, 22, P.list
					b.TextXAlignment = Enum.TextXAlignment.Left
					b.TextTruncate = Enum.TextTruncate.AtEnd
					round(b, 5)
					local bp = Instance.new("UIPadding")
					bp.PaddingLeft, bp.Parent = UDim.new(0, 6), b
					b.MouseButton1Click:Connect(function()
						Hub.closePicker()
						cfg.onPick(o.value)
					end)
				end
			end
			if n == 0 then
				local e = Instance.new("TextLabel")
				e.Name, e.Size, e.BackgroundTransparency, e.TextColor3, e.Font, e.TextSize, e.Text, e.ZIndex, e.Parent =
					"Empty", UDim2.new(1, -6, 0, 18), 1, T.textSub, Enum.Font.GothamBold, 9, "No results found", 22, P.list
			end
			local listH = math.min(math.max(n, 1), 6) * 20
			P.list.Position = UDim2.fromOffset(4, topY)
			P.list.Size = UDim2.new(1, -8, 0, listH)
			place(topY + listH + 4)
		end

		P.catcher.Visible = true
		P.frame.Visible = true
		P.render()
	end

	-- Fly Tab
	local mw = math.floor((iw - 15) / 6)
	local cflyBtn = mkBtn(pages.Fly, "CFly", 0, 0, mw, 22, T.btnSky, T.textInk, "CFly", 9.5)
	local vflyBtn = mkBtn(pages.Fly, "VFly", mw + 3, 0, mw, 22, T.btnSky, T.textInk, "VFly", 9.5)
	local sflyBtn = mkBtn(pages.Fly, "SFly", (mw + 3)*2, 0, mw, 22, T.btnSky, T.textInk, "Sfly", 9.5)
	local oflyBtn = mkBtn(pages.Fly, "OFly", (mw + 3)*3, 0, mw, 22, T.btnSky, T.textInk, "Ofly", 9.5)
	local fcamBtn = mkBtn(pages.Fly, "FCam", (mw + 3)*4, 0, mw, 22, T.btnSky, T.textInk, "FCam", 9.5)
	local hflyBtn = mkBtn(pages.Fly, "HFly", (mw + 3)*5, 0, iw - (mw + 3)*5, 22, T.btnSky, T.textInk, "Hfly", 9.5)

	local bw = iw - 76
	local flyMinusBtn = mkBtn(pages.Fly, "FlyMinus", 0, 26, 34, 22, T.btnSky, T.textInk, "-", 12.5)
	local flySpeedBox = mkBox(pages.Fly, "FlySpeedBox", 38, 26, bw, 22, flySpeed, 10.5)
	local flyPlusBtn = mkBtn(pages.Fly, "FlyPlus", 42 + bw, 26, 34, 22, T.btnSkyDeep, T.textInk, "+", 12.5)

	local upBtn = mkBtn(pages.Fly, "Up", 0, 52, 44, 22, T.btnIce, T.textInk, "up", 9.5)
	local downBtn = mkBtn(pages.Fly, "Down", 48, 52, 44, 22, T.btnIce, T.textInk, "down", 9.5)
	local flyNoclipBtn = mkBtn(pages.Fly, "FlyNoclip", 96, 52, 54, 22, T.btnSky, T.textInk, "Noclip", 9)
	local keyBtn = mkBtn(pages.Fly, "KeyBtn", 154, 52, 38, 22, T.btnIce, T.textInk, toggleKey.Name, 9)
	local setKeyBtn = mkBtn(pages.Fly, "SetKey", 196, 52, iw - 196, 22, T.btnSky, T.textInk, "SetKey", 9)
	Hub.swimAir = Hub.swimAir or { enabled = false, savedGrav = nil }
	Hub.ui.swimAirBtn = mkBtn(pages.Fly, "SwimAir", 0, 78, iw, 22, T.btnSkyDeep, T.textInk, "Swim in Air: OFF", 9)

	-- Walk Tab
	local wbw = iw - 80
	Hub.ui.wScroll = Instance.new("ScrollingFrame")
	Hub.ui.wScroll.Name, Hub.ui.wScroll.Position, Hub.ui.wScroll.Size, Hub.ui.wScroll.BackgroundTransparency, Hub.ui.wScroll.BorderSizePixel, Hub.ui.wScroll.ZIndex, Hub.ui.wScroll.Visible, Hub.ui.wScroll.Parent =
		"WalkPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
	Hub.ui.wScroll.ScrollingDirection, Hub.ui.wScroll.ScrollBarThickness, Hub.ui.wScroll.ScrollBarImageColor3, Hub.ui.wScroll.ScrollBarImageTransparency, Hub.ui.wScroll.CanvasSize, Hub.ui.wScroll.ElasticBehavior =
		Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 104), Enum.ElasticBehavior.WhenScrollable
	pages.Walk:Destroy()
	pages.Walk = Hub.ui.wScroll
	attachScrollHint(Hub.ui.wScroll)
	local boostMinusBtn = mkBtn(Hub.ui.wScroll, "BoostMinus", 0, 0, 34, 22, T.btnSky, T.textInk, "-", 12.5)
	local boostSpeedBox = mkBox(Hub.ui.wScroll, "BoostSpeedBox", 38, 0, wbw - 2, 22, boostSpeedVal, 10.5)
	local boostPlusBtn = mkBtn(Hub.ui.wScroll, "BoostPlus", 40 + wbw, 0, 34, 22, T.btnSkyDeep, T.textInk, "+", 12.5)
	local whw = math.floor((iw - 4) / 2)
	local boostToggleBtn = mkBtn(Hub.ui.wScroll, "BoostToggle", 0, 26, whw - 3, 22, T.btnSky, T.textInk, "Boost: OFF", 9.5)
	local cfSpeedToggleBtn = mkBtn(Hub.ui.wScroll, "CFSpeedToggle", whw + 1, 26, iw - 6 - whw - 1, 22, T.btnSky, T.textInk, "CFrame Speed: OFF", 8.5)
	local airWalkBtn = mkBtn(Hub.ui.wScroll, "AirWalkToggle", 0, 52, iw - 6, 22, T.btnIce, T.textInk, "Air Walk: OFF", 9.5)
	Hub.ui.autoSprintBtn = mkBtn(Hub.ui.wScroll, "AutoSprint", 0, 78, whw - 3, 22, T.btnSky, T.textInk, "Auto Sprint: OFF", 8.5)
	Hub.ui.moonWalkBtn = mkBtn(Hub.ui.wScroll, "MoonWalk", whw + 1, 78, iw - 6 - whw - 1, 22, T.btnSkyDeep, T.textInk, "Moon Walk: OFF", 8.5)

	-- Jump Tab
	local jbw = iw - 164
	Hub.ui.jScroll = Instance.new("ScrollingFrame")
	Hub.ui.jScroll.Name, Hub.ui.jScroll.Position, Hub.ui.jScroll.Size, Hub.ui.jScroll.BackgroundTransparency, Hub.ui.jScroll.BorderSizePixel, Hub.ui.jScroll.ZIndex, Hub.ui.jScroll.Visible, Hub.ui.jScroll.Parent =
		"JumpPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
	Hub.ui.jScroll.ScrollingDirection, Hub.ui.jScroll.ScrollBarThickness, Hub.ui.jScroll.ScrollBarImageColor3, Hub.ui.jScroll.ScrollBarImageTransparency, Hub.ui.jScroll.CanvasSize, Hub.ui.jScroll.ElasticBehavior =
		Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 84), Enum.ElasticBehavior.WhenScrollable
	pages.Jump:Destroy()
	pages.Jump = Hub.ui.jScroll
	attachScrollHint(Hub.ui.jScroll)
	local jumpMinusBtn = mkBtn(Hub.ui.jScroll, "JumpMinus", 0, 0, 28, 23, T.btnSky, T.textInk, "-", 12)
	local jumpBoostBox = mkBox(Hub.ui.jScroll, "JumpBoostBox", 32, 0, jbw - 4, 23, jumpBoostVal, 10.5)
	local jumpPlusBtn = mkBtn(Hub.ui.jScroll, "JumpPlus", 32 + jbw, 0, 28, 23, T.btnSkyDeep, T.textInk, "+", 12)
	local jumpToggleBtn = mkBtn(Hub.ui.jScroll, "JumpToggle", 64 + jbw, 0, 92, 23, T.btnSky, T.textInk, "Jump Boost: OFF", 9.5)
	local jtw = math.floor((iw - 8) / 3)
	local cfJumpBtn = mkBtn(Hub.ui.jScroll, "CFJumpToggle", 0, 27, jtw - 2, 24, T.btnIce, T.textInk, "CFrame Jump: OFF", 8.5)
	local infJumpBtn = mkBtn(Hub.ui.jScroll, "InfJumpToggle", jtw + 2, 27, jtw - 2, 24, T.btnIce, T.textInk, "Infinite Jump: OFF", 8.5)
	local bhopBtn = mkBtn(Hub.ui.jScroll, "BHopToggle", (jtw + 2) * 2, 27, iw - 6 - (jtw + 2) * 2, 24, T.btnIce, T.textInk, "Bunny Hop: OFF", 9)
	Hub.ui.lowGravBtn = mkBtn(Hub.ui.jScroll, "LowGravity", 0, 55, iw - 76, 24, T.btnSky, T.textInk, "Low Gravity: OFF", 8.5)

	-- Combat Tab
	local cw = iw - 6
	local chw = math.floor((cw - 3) / 2)
	local ctw = math.floor((cw - 6) / 3)

	local aimPlrBtn = mkBtn(cScroll, "AimPlayer", 0, 0, chw, 20, T.btnActive, T.textLight, "Aim Player: ON", 9)
	local aimNpcBtn = mkBtn(cScroll, "AimNpc", chw + 3, 0, cw - chw - 3, 20, T.btnSky, T.textInk, "Aim NPC: OFF", 9)

	local aimLockBtn = mkBtn(cScroll, "AimLock", 0, 23, ctw, 20, T.btnSky, T.textInk, "Aim Lock: OFF", 8.5)
	local silentAimBtn = mkBtn(cScroll, "SilentAim", ctw + 3, 23, ctw, 20, T.btnSky, T.textInk, "Silent Aim: OFF", 8.5)
	local wallCheckBtn = mkBtn(cScroll, "WallCheck", (ctw + 3)*2, 23, cw - (ctw + 3)*2, 20, T.btnActive, T.textLight, "Wall Check: ON", 8.5)

	local targetDropBtn = Instance.new("TextButton")
	targetDropBtn.Name, targetDropBtn.Position, targetDropBtn.Size, targetDropBtn.BackgroundColor3, targetDropBtn.TextColor3, targetDropBtn.Font, targetDropBtn.TextSize, targetDropBtn.Text, targetDropBtn.BorderSizePixel, targetDropBtn.ZIndex, targetDropBtn.Parent =
		"AimTargetDrop", UDim2.fromOffset(0, 46), UDim2.fromOffset(cw, 20), T.pillBg, T.textInk, Enum.Font.GothamBold, 8.5, "Target: All Players ▼", 0, 7, cScroll
	round(targetDropBtn, 7) stroke(targetDropBtn, T.borderFocus, 1, 0)

	local dropMenu = Instance.new("ScrollingFrame")
	dropMenu.Name, dropMenu.Position, dropMenu.Size, dropMenu.BackgroundColor3, dropMenu.BorderSizePixel, dropMenu.ZIndex, dropMenu.Visible, dropMenu.Parent =
		"AimTargetMenu", UDim2.fromOffset(cx, by + 67), UDim2.fromOffset(cw, 78), T.panelBg, 0, 24, false, mf
	dropMenu.ScrollingDirection, dropMenu.ScrollBarThickness, dropMenu.ScrollBarImageColor3, dropMenu.ScrollBarImageTransparency, dropMenu.CanvasSize, dropMenu.ElasticBehavior =
		Enum.ScrollingDirection.Y, 3, T.borderFocus, 0.25, UDim2.fromOffset(0, 22), Enum.ElasticBehavior.WhenScrollable
	round(dropMenu, 7) stroke(dropMenu, T.borderFocus, 1.1, 0.05)

	local menuLay = Instance.new("UIListLayout")
	menuLay.Padding, menuLay.SortOrder, menuLay.Parent = UDim.new(0, 2), Enum.SortOrder.LayoutOrder, dropMenu
	local menuPad = Instance.new("UIPadding")
	menuPad.PaddingTop, menuPad.PaddingBottom, menuPad.PaddingLeft, menuPad.PaddingRight, menuPad.Parent =
		UDim.new(0, 2), UDim.new(0, 2), UDim.new(0, 2), UDim.new(0, 2), dropMenu

	local shiftLockBtn = mkBtn(cScroll, "ShiftLock", 0, 69, chw, 20, T.btnIce, T.textInk, "Shift Lock: OFF", 9)
	local crosshairBtn = mkBtn(cScroll, "Crosshair", chw + 3, 69, cw - chw - 3, 20, T.btnIce, T.textInk, "Crosshair: OFF", 9)
	Hub.strongLockEnabled = Hub.strongLockEnabled or false
	Hub.ui.strongLockBtn = mkBtn(cScroll, "StrongLock", 0, 92, cw, 20, T.btnSky, T.textInk, "Strong Lock: OFF", 8.5)

	-- Visual Tab
	local vw = iw - 6
	local vhw = math.floor((vw - 3) / 2)
	local vtw = math.floor((vw - 6) / 3)
	Hub.ui.espItemBtn = mkBtn(vScroll, "EspItem", 0, 0, vw, 21, T.btnSkyDeep, T.textInk, "ESP Item: OFF", 9)
	local espPlrBtn = mkBtn(vScroll, "EspPlayer", 0, 24, vhw, 21, T.btnActive, T.textLight, "ESP Player: ON", 9)
	local espNpcBtn = mkBtn(vScroll, "EspNpc", vhw + 3, 24, vw - vhw - 3, 21, T.btnSky, T.textInk, "ESP NPC: OFF", 9)
	local espHlBtn = mkBtn(vScroll, "EspHighlight", 0, 48, vtw, 21, T.btnSky, T.textInk, "Highlight: OFF", 9)
	local espNameBtn = mkBtn(vScroll, "EspName", vtw + 3, 48, vtw, 21, T.btnSky, T.textInk, "Name: OFF", 9)
	local espHpBtn = mkBtn(vScroll, "EspHp", (vtw + 3)*2, 48, vw - (vtw + 3)*2, 21, T.btnIce, T.textInk, "HP: OFF", 9)
	local espDistBtn = mkBtn(vScroll, "EspDist", 0, 72, vtw, 21, T.btnIce, T.textInk, "Distance: OFF", 8.5)
	local espBoxBtn = mkBtn(vScroll, "EspBox", vtw + 3, 72, vtw, 21, T.btnIce, T.textInk, "Box: OFF", 9)
	local espSkelBtn = mkBtn(vScroll, "EspSkeleton", (vtw + 3)*2, 72, vw - (vtw + 3)*2, 21, T.btnSky, T.textInk, "Skeleton: OFF", 9)
	Hub.ui.espLineBtn = mkBtn(vScroll, "EspLine", 0, 96, vtw, 21, T.btnSky, T.textInk, "Line: OFF", 9)
	Hub.ui.lineOrigBtn = mkBtn(vScroll, "LineOrigin", vtw + 3, 96, vtw, 21, T.btnIce, T.textInk, "From: Bot", 9)
	local xrayBtn = mkBtn(vScroll, "XrayToggle", (vtw + 3)*2, 96, vw - (vtw + 3)*2, 21, T.btnSky, T.textInk, "X-Ray: OFF", 9)

	local selW = vw - 131
	local targetPickerBtn = Instance.new("TextButton")
	targetPickerBtn.Name, targetPickerBtn.Position, targetPickerBtn.Size, targetPickerBtn.BackgroundColor3, targetPickerBtn.TextColor3, targetPickerBtn.Font, targetPickerBtn.TextSize, targetPickerBtn.Text, targetPickerBtn.BorderSizePixel, targetPickerBtn.ZIndex, targetPickerBtn.Parent =
		"TargetPicker", UDim2.fromOffset(0, 122), UDim2.fromOffset(selW + 27, 22), T.pillBg, T.textInk, Enum.Font.GothamBold, 9, "Player: Random", 0, 7, vScroll
	round(targetPickerBtn, 7) stroke(targetPickerBtn, T.borderFocus, 1, 0)
	local nextPlrBtn = mkBtn(vScroll, "NextPlr", 30 + selW, 122, 24, 22, T.btnSky, T.textInk, "▼", 9)
	local spectateBtn = mkBtn(vScroll, "SpectateToggle", 57 + selW, 122, 74, 22, T.btnSkyDeep, T.textInk, "Spectate: OFF", 9)
	Hub.ui.fbBtn = mkBtn(vScroll, "Fullbright", 0, 148, vhw, 21, T.btnSky, T.textInk, "Fullbright: OFF", 8.5)
	Hub.ui.fogBtn = mkBtn(vScroll, "NoFog", vhw + 3, 148, vw - vhw - 3, 21, T.btnSky, T.textInk, "No Fog: OFF", 8.5)
	Hub.ui.dayBtn = mkBtn(vScroll, "TimeDay", 0, 172, vhw, 21, T.btnIce, T.textInk, "Day (14h)", 9)
	Hub.ui.nightBtn = mkBtn(vScroll, "TimeNight", vhw + 3, 172, vw - vhw - 3, 21, T.btnIce, T.textInk, "Night (0h)", 9)
	Hub.ui.visFpsPingBtn = mkBtn(vScroll, "ShowFpsPing", 0, 196, vw, 21, T.btnSkyDeep, T.textInk, "Show FPS & Ping: OFF", 9)
	Hub.visExtra = Hub.visExtra or { hideNames = false, liftShadows = false, savedAmbient = nil }
	Hub.ui.hideNamesBtn = mkBtn(vScroll, "HideNames", 0, 220, vw, 21, T.btnSky, T.textInk, "Hide Overhead Names: OFF", 8.5)
	Hub.ui.liftShadowsBtn = mkBtn(vScroll, "LiftShadows", 0, 244, vw, 21, T.btnIce, T.textInk, "Brighten Shadows: OFF", 8.5)
	do
		Hub.espItemEnabled = false
		local itemTags = {}
		Hub.itemTags = itemTags
		local itemAcc = 0
		function Hub.clearItemEsp()
			for inst, guiObj in pairs(itemTags) do
				if guiObj then pcall(function() guiObj:Destroy() end) end
				itemTags[inst] = nil
			end
		end
		local function getItemPart(inst)
			if inst:IsA("Tool") then
				local p = inst.Parent
				if p and p:IsA("Model") and p:FindFirstChildOfClass("Humanoid") then return nil end
				return inst:FindFirstChild("Handle") or inst:FindFirstChildWhichIsA("BasePart")
			elseif inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector") then
				local p = inst.Parent
				if not p then return nil end
				if p:IsA("BasePart") then
					local mdl = p:FindFirstAncestorOfClass("Model")
					if mdl and Players:GetPlayerFromCharacter(mdl) then return nil end
					return p
				elseif p:IsA("Model") then
					if Players:GetPlayerFromCharacter(p) then return nil end
					return p.PrimaryPart or p:FindFirstChildWhichIsA("BasePart")
				end
			end
			return nil
		end
		Hub.track(RunService.Heartbeat:Connect(function(dt)
			if not Hub.espItemEnabled then return end
			itemAcc += dt
			if itemAcc < 0.85 then return end
			itemAcc = 0
			local _, myHrp = getChar()
			local myPos = myHrp and myHrp.Position
			local alive = {}
			local cands = {}
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("Tool") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
					local part = getItemPart(d)
					if part and part.Parent then
						local dist = myPos and (part.Position - myPos).Magnitude or 0
						if dist <= 600 then
							local lbl = d:IsA("Tool") and d.Name or ((d:IsA("ProximityPrompt") and d.ObjectText ~= "" and d.ObjectText) or (d.Parent and d.Parent.Name) or d.Name)
							table.insert(cands, { key = part, part = part, name = lbl, dist = dist })
						end
					end
				end
			end
			table.sort(cands, function(a, b) return a.dist < b.dist end)
			local limit = math.min(#cands, 60)
			for i = 1, limit do
				local c = cands[i]
				alive[c.key] = true
				local bb = itemTags[c.key]
				if not bb or not bb.Parent then
					bb = Instance.new("BillboardGui")
					bb.Name = "UniHub_ItemEsp"
					bb.AlwaysOnTop = true
					bb.Size = UDim2.fromOffset(140, 22)
					bb.StudsOffset = Vector3.new(0, 2.2, 0)
					bb.Adornee = c.part
					bb.Parent = c.part
					local tl = Instance.new("TextLabel")
					tl.Name = "Txt"
					tl.Size = UDim2.fromScale(1, 1)
					tl.BackgroundTransparency = 1
					tl.Font = Enum.Font.GothamBold
					tl.TextSize = 11
					tl.TextColor3 = Color3.fromRGB(250, 204, 21)
					tl.TextStrokeTransparency = 0.25
					tl.Parent = bb
					itemTags[c.key] = bb
				end
				local tl = bb:FindFirstChild("Txt")
				if tl then
					tl.Text = string.format("%s [%dm]", tostring(c.name), math.floor(c.dist + 0.5))
				end
			end
			for k, bb in pairs(itemTags) do
				if not alive[k] or not k.Parent then
					if bb then pcall(function() bb:Destroy() end) end
					itemTags[k] = nil
				end
			end
		end))
	end

	-- Anti, Player, Graphic Tabs
	Hub.ui.aScroll = Instance.new("ScrollingFrame")
	Hub.ui.aScroll.Name, Hub.ui.aScroll.Position, Hub.ui.aScroll.Size, Hub.ui.aScroll.BackgroundTransparency, Hub.ui.aScroll.BorderSizePixel, Hub.ui.aScroll.ZIndex, Hub.ui.aScroll.Visible, Hub.ui.aScroll.Parent =
		"AntiPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
	Hub.ui.aScroll.ScrollingDirection, Hub.ui.aScroll.ScrollBarThickness, Hub.ui.aScroll.ScrollBarImageColor3, Hub.ui.aScroll.ScrollBarImageTransparency, Hub.ui.aScroll.CanvasSize, Hub.ui.aScroll.ElasticBehavior =
		Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 134), Enum.ElasticBehavior.WhenScrollable
	pages.Anti:Destroy()
	pages.Anti = Hub.ui.aScroll
	attachScrollHint(Hub.ui.aScroll)
	Hub.ui.ahw = math.floor((iw - 10) / 2)
	Hub.ui.awR = iw - 6 - Hub.ui.ahw - 4
	local antiAfkBtn = mkBtn(Hub.ui.aScroll, "AntiAfk", 0, 0, Hub.ui.ahw, 23, T.btnSky, T.textInk, "Anti AFK: OFF", 9)
	local antiFlingBtn = mkBtn(Hub.ui.aScroll, "AntiFling", Hub.ui.ahw + 4, 0, Hub.ui.awR, 23, T.btnSky, T.textInk, "Anti Fling: OFF", 9)
	local antiVoidBtn = mkBtn(Hub.ui.aScroll, "AntiVoid", 0, 26, Hub.ui.ahw, 23, T.btnIce, T.textInk, "Anti Void: OFF", 9)
	local antiHitBtn = mkBtn(Hub.ui.aScroll, "AntiHit", Hub.ui.ahw + 4, 26, Hub.ui.awR, 23, T.btnIce, T.textInk, "Anti Hit: OFF", 9)
	Hub.ui.antiRagdollBtn = mkBtn(Hub.ui.aScroll, "AntiRagdoll", 0, 52, Hub.ui.ahw, 23, T.btnSky, T.textInk, "Anti Ragdoll: OFF", 8.5)
	Hub.ui.antiStunBtn = mkBtn(Hub.ui.aScroll, "AntiStun", Hub.ui.ahw + 4, 52, Hub.ui.awR, 23, T.btnSky, T.textInk, "Anti Stun: OFF", 9)
	Hub.ui.antiShakeBtn = mkBtn(Hub.ui.aScroll, "AntiShake", 0, 78, Hub.ui.ahw, 23, T.btnIce, T.textInk, "Anti Shake: OFF", 8.5)
	Hub.ui.antiBlindBtn = mkBtn(Hub.ui.aScroll, "AntiBlind", Hub.ui.ahw + 4, 78, Hub.ui.awR, 23, T.btnIce, T.textInk, "Anti Blind: OFF", 8.5)
	Hub.ui.antiSlowBtn = mkBtn(Hub.ui.aScroll, "AntiSlow", 0, 104, Hub.ui.ahw, 23, T.btnSky, T.textInk, "Anti Slow: OFF", 9)
	Hub.ui.antiSwimBtn = mkBtn(Hub.ui.aScroll, "AntiSwim", Hub.ui.ahw + 4, 104, Hub.ui.awR, 23, T.btnSky, T.textInk, "Anti Swim: OFF", 9)

	Hub.antiExt = { ragdoll = false, stun = false, shake = false, blind = false, slow = false, swim = false }
	Hub.track(RunService.Heartbeat:Connect(function()
		local ae = Hub.antiExt
		if not (ae.ragdoll or ae.stun or ae.shake or ae.blind or ae.slow or ae.swim) then return end
		local _, _, hum = getChar()
		if hum then
			if ae.ragdoll then
				pcall(function()
					hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
					hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
				end)
			end
			if ae.stun and hum.PlatformStand then pcall(function() hum.PlatformStand = false end) end
			if ae.shake and hum.CameraOffset.Magnitude > 0.001 then pcall(function() hum.CameraOffset = Vector3.zero end) end
			if ae.slow and hum.WalkSpeed < 16 then pcall(function() hum.WalkSpeed = 16 end) end
			if ae.swim then pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false) end) end
		end
		if ae.blind and not (Hub.shader and Hub.shader.isShaderOn and Hub.shader.isShaderOn()) then
			pcall(function()
				for _, fx in ipairs(game:GetService("Lighting"):GetChildren()) do
					if fx:IsA("BlurEffect") and fx.Enabled and fx.Name ~= "UniShaderBlur" then
						fx.Enabled = false
					end
				end
			end)
		end
	end))

	Hub.ui.pScroll = Instance.new("ScrollingFrame")
	Hub.ui.pScroll.Name, Hub.ui.pScroll.Position, Hub.ui.pScroll.Size, Hub.ui.pScroll.BackgroundTransparency, Hub.ui.pScroll.BorderSizePixel, Hub.ui.pScroll.ZIndex, Hub.ui.pScroll.Visible, Hub.ui.pScroll.Parent =
		"PlayerPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
	Hub.ui.pScroll.ScrollingDirection, Hub.ui.pScroll.ScrollBarThickness, Hub.ui.pScroll.ScrollBarImageColor3, Hub.ui.pScroll.ScrollBarImageTransparency, Hub.ui.pScroll.CanvasSize, Hub.ui.pScroll.ElasticBehavior =
		Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 612), Enum.ElasticBehavior.WhenScrollable
	pages.Player:Destroy()
	pages.Player = Hub.ui.pScroll
	attachScrollHint(Hub.ui.pScroll)
	Hub.mkSectionHdr = function(parent, txt, yPos)
		local lbl = Instance.new("TextLabel")
		lbl.Name = "Hdr_" .. txt
		lbl.Position = UDim2.fromOffset(0, yPos)
		lbl.Size = UDim2.fromOffset(iw - 6, 15)
		lbl.BackgroundColor3 = T.pillBg
		lbl.BackgroundTransparency = 0.35
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 8
		lbl.TextColor3 = T.textInk
		lbl.Text = "— " .. txt .. " —"
		lbl.ZIndex = 7
		lbl.Parent = parent
		round(lbl, 4)
		return lbl
	end
	-- ── PLAYER SECTION ──
	Hub.mkSectionHdr(Hub.ui.pScroll, "PLAYER", 0)
	local phw = math.floor((iw - 10) / 2)
	local plrNoclipBtn = mkBtn(Hub.ui.pScroll, "PlrNoclip", 0, 17, phw, 23, T.btnSky, T.textInk, "Noclip: OFF", 9)
	local plrWallTpBtn = mkBtn(Hub.ui.pScroll, "PlrWallTp", phw + 4, 17, iw - 6 - phw - 4, 23, T.btnSky, T.textInk, "Wall Teleport: OFF", 8.5)
	local plrAnchorBtn = mkBtn(Hub.ui.pScroll, "PlrAnchor", 0, 43, phw, 23, T.btnIce, T.textInk, "Anchor: OFF", 9)
	local safeFallBtn = mkBtn(Hub.ui.pScroll, "PlrSafeFall", phw + 4, 43, iw - 6 - phw - 4, 23, T.btnIce, T.textInk, "Safe Fall: OFF", 9)
	Hub.ui.safeModeBtn = mkBtn(Hub.ui.pScroll, "SafeMode", 0, 69, iw - 6, 24, T.btnSkyDeep, T.textInk, "Safe Mode (<25% HP): OFF", 8.5)
	Hub.ui.safeModeRetBtn = mkBtn(Hub.ui.pScroll, "SafeModeReturn", 0, 96, iw - 6, 22, T.btnIce, T.textInk, "Return & Remove Platform", 8.5)
	-- Auto Equip Tool (Multi-select; >= 2 tools swaps continuously)
	Hub.autoEquip = Hub.autoEquip or { enabled = false, selected = {}, order = {}, idx = 1, acc = 0, interval = 0.35, menuOpen = false, lastTap = 0 }
	Hub.ui.autoEquipBtn = mkBtn(Hub.ui.pScroll, "AutoEquipToggle", 0, 121, iw - 68, 24, T.btnSky, T.textInk, "Auto Equip Tool: OFF", 8.5)
	Hub.ui.autoEquipMsBox = mkBox(Hub.ui.pScroll, "AutoEquipMs", iw - 64, 121, 58, 24, "350", 8.5)
	Hub.ui.autoEquipMsBox.PlaceholderText = "ms"
	Hub.ui.autoEquipBtn.ZIndex = 9; Hub.ui.autoEquipBtn.Active = true; Hub.ui.autoEquipBtn.AutoButtonColor = true
	Hub.ui.autoEquipDropBtn = mkBtn(Hub.ui.pScroll, "AutoEquipDrop", 0, 148, iw - 33, 23, T.pillBg, T.textInk, "Tools: None", 8.5)
	Hub.ui.autoEquipDropBtn.TextTruncate = Enum.TextTruncate.AtEnd
	Hub.ui.autoEquipDropBtn.ZIndex = 9; Hub.ui.autoEquipDropBtn.Active = true
	stroke(Hub.ui.autoEquipDropBtn, T.borderSoft, 0.85, 0.15)
	Hub.ui.autoEquipArrowBtn = mkBtn(Hub.ui.pScroll, "AutoEquipArrow", iw - 30, 148, 24, 23, T.btnSkyDeep, T.textInk, "▼", 9)
	Hub.ui.autoEquipArrowBtn.ZIndex = 9; Hub.ui.autoEquipArrowBtn.Active = true; Hub.ui.autoEquipArrowBtn.AutoButtonColor = true
	Hub.ui.autoEquipMenu = Instance.new("ScrollingFrame")
	Hub.ui.autoEquipMenu.Name = "AutoEquipMenu"
	Hub.ui.autoEquipMenu.Position = UDim2.fromOffset(cx, by + 26)
	Hub.ui.autoEquipMenu.Size = UDim2.fromOffset(iw - 6, math.min(bh - 20, 128))
	Hub.ui.autoEquipMenu.BackgroundColor3 = T.panelBg
	Hub.ui.autoEquipMenu.BorderSizePixel = 0
	Hub.ui.autoEquipMenu.ZIndex = 35
	Hub.ui.autoEquipMenu.Visible = false
	Hub.ui.autoEquipMenu.ScrollingDirection = Enum.ScrollingDirection.Y
	Hub.ui.autoEquipMenu.ScrollBarThickness = 3
	Hub.ui.autoEquipMenu.ScrollBarImageColor3 = T.borderFocus
	Hub.ui.autoEquipMenu.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	Hub.ui.autoEquipMenu.Parent = mf
	round(Hub.ui.autoEquipMenu, 7)
	stroke(Hub.ui.autoEquipMenu, T.borderFocus, 1.1, 0.05)
	-- ── WALK SECTION (moved from Walk tab) ──
	Hub.mkSectionHdr(Hub.ui.pScroll, "WALK", 176)
	boostMinusBtn.Parent = Hub.ui.pScroll; boostMinusBtn.Position = UDim2.fromOffset(0, 193)
	boostSpeedBox.Parent = Hub.ui.pScroll; boostSpeedBox.Position = UDim2.fromOffset(38, 193)
	boostPlusBtn.Parent = Hub.ui.pScroll; boostPlusBtn.Position = UDim2.fromOffset(40 + wbw, 193)
	boostToggleBtn.Parent = Hub.ui.pScroll; boostToggleBtn.Position = UDim2.fromOffset(0, 219)
	cfSpeedToggleBtn.Parent = Hub.ui.pScroll; cfSpeedToggleBtn.Position = UDim2.fromOffset(whw + 1, 219)
	airWalkBtn.Parent = Hub.ui.pScroll; airWalkBtn.Position = UDim2.fromOffset(0, 245)
	Hub.ui.autoSprintBtn.Parent = Hub.ui.pScroll; Hub.ui.autoSprintBtn.Position = UDim2.fromOffset(0, 271)
	Hub.ui.moonWalkBtn.Parent = Hub.ui.pScroll; Hub.ui.moonWalkBtn.Position = UDim2.fromOffset(whw + 1, 271)
	-- ── JUMP SECTION (moved from Jump tab) ──
	Hub.mkSectionHdr(Hub.ui.pScroll, "JUMP", 298)
	jumpMinusBtn.Parent = Hub.ui.pScroll; jumpMinusBtn.Position = UDim2.fromOffset(0, 315)
	jumpBoostBox.Parent = Hub.ui.pScroll; jumpBoostBox.Position = UDim2.fromOffset(32, 315)
	jumpPlusBtn.Parent = Hub.ui.pScroll; jumpPlusBtn.Position = UDim2.fromOffset(32 + jbw, 315)
	jumpToggleBtn.Parent = Hub.ui.pScroll; jumpToggleBtn.Position = UDim2.fromOffset(64 + jbw, 315)
	cfJumpBtn.Parent = Hub.ui.pScroll; cfJumpBtn.Position = UDim2.fromOffset(0, 342)
	infJumpBtn.Parent = Hub.ui.pScroll; infJumpBtn.Position = UDim2.fromOffset(jtw + 2, 342)
	bhopBtn.Parent = Hub.ui.pScroll; bhopBtn.Position = UDim2.fromOffset((jtw + 2) * 2, 342)
	Hub.ui.lowGravBtn.Parent = Hub.ui.pScroll; Hub.ui.lowGravBtn.Position = UDim2.fromOffset(0, 370); Hub.ui.lowGravBtn.Size = UDim2.fromOffset(iw - 76, 24)
	Hub.ui.lowGravBox = mkBox(Hub.ui.pScroll, "LowGravBox", iw - 72, 370, 66, 24, "60", 9)
	Hub.ui.lowGravBox.PlaceholderText = "Gravity"
	-- ── TOOLS & ACTIONS SECTION ──
	Hub.mkSectionHdr(Hub.ui.pScroll, "TOOLS & ACTIONS", 400)
	Hub.clickTp = Hub.clickTp or { tool = nil, hasTool = false }
	Hub.plrExtra = Hub.plrExtra or { walkWater = false, waterPlat = nil, camFace = false }
	Hub.ui.clickTpToolBtn = mkBtn(Hub.ui.pScroll, "ClickTpTool", 0, 417, iw - 6, 23, T.btnSkyDeep, T.textInk, "Click TP Tool: OFF", 8.5)
	Hub.ui.sitStandBtn = mkBtn(Hub.ui.pScroll, "SitStand", 0, 443, phw, 23, T.btnIce, T.textInk, "Sit / Stand", 8.5)
	Hub.ui.plrRespawnBtn = mkBtn(Hub.ui.pScroll, "PlrRespawn", phw + 4, 443, iw - 6 - phw - 4, 23, Color3.fromRGB(254, 226, 226), Color3.fromRGB(153, 27, 27), "Instant Respawn", 8.5)
	Hub.ui.unstuckBtn = mkBtn(Hub.ui.pScroll, "UnstuckBtn", 0, 469, phw, 23, T.btnSky, T.textInk, "Unstuck (Stop)", 8.5)
	Hub.ui.plrCopyPosBtn = mkBtn(Hub.ui.pScroll, "PlrCopyPos", phw + 4, 469, iw - 6 - phw - 4, 23, T.btnIce, T.textInk, "Copy Position", 8.5)
	Hub.ui.walkWaterBtn = mkBtn(Hub.ui.pScroll, "WalkWater", 0, 495, iw - 6, 23, T.btnSkyDeep, T.textInk, "Walk on Water: OFF", 8.5)
	Hub.ui.giveBtoolsBtn = mkBtn(Hub.ui.pScroll, "GiveBTools", 0, 521, phw, 23, T.btnSkyDeep, T.textInk, "Give BTools", 8.5)
	Hub.ui.clearBtoolsBtn = mkBtn(Hub.ui.pScroll, "ClearBTools", phw + 4, 521, iw - 6 - phw - 4, 23, T.btnIce, T.textInk, "Clear BTools", 8.5)
	Hub.plrExtra.invisLocal = false
	Hub.plrExtra.invisSaved = {}
	Hub.plrExtra.walkAround = false
	Hub.plrExtra.walkAroundRadius = 18
	Hub.plrExtra.walkAroundOrigin = nil
	Hub.ui.invisBtn = mkBtn(Hub.ui.pScroll, "InvisLocal", 0, 547, iw - 6, 23, T.btnSkyDeep, T.textInk, "Invisible (Local): OFF", 8.5)
	Hub.ui.walkAroundBtn = mkBtn(Hub.ui.pScroll, "WalkAround", 0, 573, iw - 76, 23, T.btnSky, T.textInk, "Walk Around: OFF", 8.5)
	Hub.ui.walkAroundRadBox = mkBox(Hub.ui.pScroll, "WalkAroundRad", iw - 72, 573, 66, 23, "18", 9)
	Hub.ui.walkAroundRadBox.PlaceholderText = "Radius"
	if Hub.ui.wScroll then Hub.ui.wScroll.Visible = false; Hub.ui.wScroll:Destroy() end
	if Hub.ui.jScroll then Hub.ui.jScroll.Visible = false; Hub.ui.jScroll:Destroy() end
	pages.Walk = nil
	pages.Jump = nil
	Hub.updateAutoEquipLabel = function()
		local ae = Hub.autoEquip
		local cnt = #ae.order
		if cnt == 0 then
			Hub.ui.autoEquipDropBtn.Text = "Tools: None"
		elseif cnt == 1 then
			Hub.ui.autoEquipDropBtn.Text = "Tool: " .. ae.order[1]
		else
			Hub.ui.autoEquipDropBtn.Text = string.format("Swap (%d tools)", cnt)
		end
		if Hub.ui.autoEquipArrowBtn then
			Hub.ui.autoEquipArrowBtn.Text = ae.menuOpen and "▲" or "▼"
		end
	end
	Hub.getAvailableTools = function()
		local seen, list = {}, {}
		local bp = player:FindFirstChildOfClass("Backpack")
		local ch = player.Character
		for _, container in ipairs({ ch, bp }) do
			if container then
				for _, obj in ipairs(container:GetChildren()) do
					if obj:IsA("Tool") and not seen[obj.Name] then
						seen[obj.Name] = true
						table.insert(list, obj.Name)
					end
				end
			end
		end
		table.sort(list)
		return list
	end
	Hub.rebuildAutoEquipMenu = function()
		local menu = Hub.ui.autoEquipMenu
		if not menu then return end
		for _, child in ipairs(menu:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
		local ae = Hub.autoEquip
		local mw = math.max(120, iw - 16)
		local tools = Hub.getAvailableTools()
		local y = 4
		-- Top quick actions: Select All / Clear / Close
		local bw3 = math.floor((mw - 8) / 3)
		local bAll = mkBtn(menu, "AeAll", 4, y, bw3, 19, T.btnSky, T.textInk, "All", 8)
		bAll.ZIndex = 36
		local bClr = mkBtn(menu, "AeClear", 4 + bw3 + 4, y, bw3, 19, T.btnIce, T.textInk, "Clear", 8)
		bClr.ZIndex = 36
		local bCls = mkBtn(menu, "AeClose", 4 + (bw3 + 4) * 2, y, mw - (bw3 + 4) * 2 - 4, 19, Color3.fromRGB(254, 226, 226), Color3.fromRGB(153, 27, 27), "Close", 8)
		bCls.ZIndex = 36
		bAll.MouseButton1Click:Connect(function()
			ae.selected = {}; ae.order = {}
			for _, nm in ipairs(Hub.getAvailableTools()) do
				ae.selected[nm] = true; table.insert(ae.order, nm)
			end
			Hub.updateAutoEquipLabel(); Hub.rebuildAutoEquipMenu()
		end)
		bClr.MouseButton1Click:Connect(function()
			ae.selected = {}; ae.order = {}; ae.idx = 1
			Hub.updateAutoEquipLabel(); Hub.rebuildAutoEquipMenu()
		end)
		bCls.MouseButton1Click:Connect(function()
			ae.menuOpen = false; menu.Visible = false; Hub.updateAutoEquipLabel()
		end)
		y = y + 23
		if #tools == 0 then
			local empty = Instance.new("TextLabel")
			empty.Position = UDim2.fromOffset(6, y)
			empty.Size = UDim2.fromOffset(mw - 8, 20)
			empty.BackgroundTransparency = 1
			empty.Font = Enum.Font.GothamMedium
			empty.TextSize = 8.5
			empty.TextColor3 = T.textSub
			empty.Text = "No tools found in Backpack"
			empty.ZIndex = 36
			empty.Parent = menu
			y = y + 24
		else
			for _, nm in ipairs(tools) do
				local isOn = ae.selected[nm] == true
				local row = mkBtn(menu, "Ae_" .. nm, 4, y, mw - 4, 20, isOn and T.btnActive or T.pillBg, isOn and T.textLight or T.textInk, (isOn and "☑ " or "☐ ") .. nm, 8.5)
				row.TextXAlignment = Enum.TextXAlignment.Left
				row.ZIndex = 36
				local padR = Instance.new("UIPadding", row); padR.PaddingLeft = UDim.new(0, 6)
				row.MouseButton1Click:Connect(function()
					if ae.selected[nm] then
						ae.selected[nm] = nil
						for k = #ae.order, 1, -1 do if ae.order[k] == nm then table.remove(ae.order, k) end end
					else
						ae.selected[nm] = true
						table.insert(ae.order, nm)
					end
					ae.idx = 1
					Hub.updateAutoEquipLabel(); Hub.rebuildAutoEquipMenu()
				end)
				y = y + 23
			end
		end
		menu.CanvasSize = UDim2.fromOffset(0, y + 4)
	end
	Hub.ui.autoEquipToggleFn = function()
		local ae = Hub.autoEquip
		local now = os.clock()
		if now - (ae.lastTap or 0) < 0.12 then return end
		ae.lastTap = now
		ae.enabled = not ae.enabled
		ae.acc = 0; ae.idx = 1
		if Hub.styleTgl then Hub.styleTgl(Hub.ui.autoEquipBtn, ae.enabled, "Auto Equip Tool: ON", "Auto Equip Tool: OFF", T.btnSky) end
	end
	Hub.ui.autoEquipBtn.Activated:Connect(Hub.ui.autoEquipToggleFn)
	Hub.ui.autoEquipOpenFn = function()
		local ae = Hub.autoEquip
		local now = os.clock()
		if now - (ae.lastDropTap or 0) < 0.12 then return end
		ae.lastDropTap = now
		ae.menuOpen = not ae.menuOpen
		if ae.menuOpen then
			local sc = math.max(0.01, Hub.ui.uiScale and Hub.ui.uiScale.Scale or 1)
			local relX = (Hub.ui.autoEquipDropBtn.AbsolutePosition.X - mf.AbsolutePosition.X) / sc
			local relY = (Hub.ui.autoEquipDropBtn.AbsolutePosition.Y + Hub.ui.autoEquipDropBtn.AbsoluteSize.Y - mf.AbsolutePosition.Y) / sc + 2
			local maxH = math.max(66, math.min(130, (mf.AbsoluteSize.Y / sc) - relY - 8))
			Hub.ui.autoEquipMenu.Position = UDim2.fromOffset(relX, relY)
			Hub.ui.autoEquipMenu.Size = UDim2.fromOffset(iw - 6, maxH)
			Hub.rebuildAutoEquipMenu()
		end
		Hub.ui.autoEquipMenu.Visible = ae.menuOpen
		Hub.updateAutoEquipLabel()
	end
	Hub.ui.autoEquipDropBtn.Activated:Connect(Hub.ui.autoEquipOpenFn)
	Hub.ui.autoEquipArrowBtn.Activated:Connect(Hub.ui.autoEquipOpenFn)

	Hub.moveExt = { autoSprint = false, moonWalk = false, lowGrav = false, savedGrav = workspace.Gravity }
	Hub.safeMode = { enabled = false, active = false, prevCF = nil, plat = nil }

	Hub.clearSafePlatform = function(tpBack)
		local sm = Hub.safeMode
		local _, hrp = getChar()
		if tpBack and sm.prevCF and hrp then
			pcall(function()
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.CFrame = sm.prevCF
			end)
		end
		if sm.plat then
			pcall(function() sm.plat:Destroy() end)
			sm.plat = nil
		end
		sm.prevCF = nil
		sm.active = false
	end

	Hub.track(RunService.Heartbeat:Connect(function(dt)
		local _, hrp, hum = getChar()
		if not hrp or not hum then return end
		local me = Hub.moveExt
		-- Walk tab extras
		if me.autoSprint then
			local moving = hum.MoveDirection.Magnitude > 0.05
			if moving and hum.WalkSpeed < 28 then pcall(function() hum.WalkSpeed = 28 end) end
		end
		if me.moonWalk then
			if hum.AutoRotate then pcall(function() hum.AutoRotate = false end) end
		end
		-- Player tab Safe Mode (<25% HP -> TP high + big platform, pull back if falling off, auto-return at 100% HP)
		local sm = Hub.safeMode
		if sm.enabled and hum.MaxHealth > 0 then
			local ratio = hum.Health / hum.MaxHealth
			if sm.active then
				if hum.Health >= hum.MaxHealth then
					Hub.clearSafePlatform(true)
				elseif sm.plat and sm.plat.Parent then
					local pPos = sm.plat.Position
					local dx = hrp.Position.X - pPos.X
					local dz = hrp.Position.Z - pPos.Z
					if hrp.Position.Y < pPos.Y - 4 or (dx * dx + dz * dz) > (24 * 24) then
						pcall(function()
							hrp.AssemblyLinearVelocity = Vector3.zero
							hrp.AssemblyAngularVelocity = Vector3.zero
							hrp.CFrame = CFrame.new(pPos + Vector3.new(0, 3.5, 0))
						end)
					end
				end
			elseif ratio > 0 and ratio < 0.25 then
				sm.active = true
				sm.prevCF = hrp.CFrame
				local targetPos = hrp.Position + Vector3.new(0, 260, 0)
				local plat = sm.plat
				if not plat or not plat.Parent then
					plat = Instance.new("Part")
					plat.Name = "UniHub_SafePlatform"
					plat.Size = Vector3.new(50, 2, 50)
					plat.Anchored = true
					plat.CanCollide = true
					plat.Material = Enum.Material.ForceField
					plat.Color = Color3.fromRGB(56, 189, 248)
					plat.Transparency = 0.25
					plat.Parent = workspace
					sm.plat = plat
				end
				plat.CFrame = CFrame.new(targetPos - Vector3.new(0, 3.5, 0))
				pcall(function()
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
					hrp.CFrame = CFrame.new(targetPos)
				end)
			end
		end
		-- Auto Equip Tool (single keep-equipped, >= 2 continuous swap)
		local ae = Hub.autoEquip
		if ae and ae.enabled and #ae.order > 0 and hum.Health > 0 then
			local bp = player:FindFirstChildOfClass("Backpack")
			local ch = player.Character
			if #ae.order == 1 then
				local nm = ae.order[1]
				if ch and not ch:FindFirstChild(nm) and bp then
					local t = bp:FindFirstChild(nm)
					if t and t:IsA("Tool") then pcall(function() hum:EquipTool(t) end) end
				end
			else
				ae.acc = (ae.acc or 0) + (dt or 0.016)
				if ae.acc >= (ae.interval or 0.35) then
					ae.acc = 0
					local nm = ae.order[ae.idx] or ae.order[1]
					ae.idx = (ae.idx % #ae.order) + 1
					if bp then
						local t = bp:FindFirstChild(nm)
						if t and t:IsA("Tool") then pcall(function() hum:EquipTool(t) end) end
					end
				end
			end
		end
	end))

	Hub.ui.bScroll = Instance.new("ScrollingFrame")
	Hub.ui.bScroll.Name, Hub.ui.bScroll.Position, Hub.ui.bScroll.Size, Hub.ui.bScroll.BackgroundTransparency, Hub.ui.bScroll.BorderSizePixel, Hub.ui.bScroll.ZIndex, Hub.ui.bScroll.Visible, Hub.ui.bScroll.Parent =
		"BoostPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
	Hub.ui.bScroll.ScrollingDirection, Hub.ui.bScroll.ScrollBarThickness, Hub.ui.bScroll.ScrollBarImageColor3, Hub.ui.bScroll.ScrollBarImageTransparency, Hub.ui.bScroll.CanvasSize, Hub.ui.bScroll.ElasticBehavior =
		Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 102), Enum.ElasticBehavior.WhenScrollable
	pages.Boost = Hub.ui.bScroll
	attachScrollHint(Hub.ui.bScroll)
	Hub.ui.bScroll.CanvasSize = UDim2.fromOffset(0, 156)
	Hub.ui.fpsBoostBtn = mkBtn(Hub.ui.bScroll, "FpsBoost", 0, 0, iw - 6, 26, T.btnSky, T.textInk, "FPS Boost (No Texture • Graphics 3)", 9)
	Hub.ui.ultraLowBtn = mkBtn(Hub.ui.bScroll, "UltraLow", 0, 30, iw - 6, 26, T.btnSkyDeep, T.textInk, "Ultra Low Detail (Graphics 1 • No Effects)", 8.5)
	Hub.ui.blackScrBtn = mkBtn(Hub.ui.bScroll, "BlackScreen", 0, 60, iw - 6, 26, T.btnIce, T.textInk, "Black Screen: OFF", 9)
	Hub.ui.restoreGfxBtn = mkBtn(Hub.ui.bScroll, "RestoreGfx", 0, 90, iw - 6, 26, T.btnSky, T.textInk, "Restore Default Graphics", 9)
	Hub.ui.noParticlesBtn = mkBtn(Hub.ui.bScroll, "NoParticles", 0, 120, iw - 6, 26, T.btnIce, T.textInk, "Disable Particles & Trails Only", 8.5)

	-- Waypt Tab (Per-PlaceId named waypoints: input + Create + Save Config + Scrollable list)
	local wpHalf = math.floor((iw - 4) / 2)
	pages.Waypt = mkPage("WayptPage")
	local wpNameBox = Instance.new("TextBox")
	wpNameBox.Name = "WpNameBox"
	wpNameBox.Position = UDim2.fromOffset(0, 0)
	wpNameBox.Size = UDim2.fromOffset(iw - 79, 21)
	wpNameBox.BackgroundColor3 = T.pillBg
	wpNameBox.TextColor3 = T.textInk
	wpNameBox.PlaceholderColor3 = T.textSub
	wpNameBox.PlaceholderText = "Waypoint name..."
	wpNameBox.ClearTextOnFocus = false
	wpNameBox.Font = Enum.Font.GothamBold
	wpNameBox.TextSize = 8.5
	wpNameBox.Text = ""
	wpNameBox.TextXAlignment = Enum.TextXAlignment.Left
	wpNameBox.BorderSizePixel = 0
	wpNameBox.ZIndex = 7
	wpNameBox.Parent = pages.Waypt
	round(wpNameBox, 6)
	stroke(wpNameBox, T.borderSoft, 0.85, 0.2)
	local wpNamePad = Instance.new("UIPadding", wpNameBox)
	wpNamePad.PaddingLeft = UDim.new(0, 6)
	Hub.ui.wpNameBox = wpNameBox

	Hub.ui.wpCreateBtn = mkBtn(pages.Waypt, "WpCreate", iw - 76, 0, 39, 21, T.btnActive, T.textLight, "Create", 8.5)
	Hub.ui.wpCopyBtn = mkBtn(pages.Waypt, "WpCopyAll", iw - 34, 0, 34, 21, T.btnIce, T.textInk, "Copy", 8)

	local wpScroll = Instance.new("ScrollingFrame")
	wpScroll.Name = "WpListScroll"
	wpScroll.Position = UDim2.fromOffset(0, 24)
	wpScroll.Size = UDim2.fromOffset(iw, bh - 24)
	wpScroll.BackgroundTransparency = 1
	wpScroll.BorderSizePixel = 0
	wpScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	wpScroll.ScrollBarThickness = 0
	wpScroll.CanvasSize = UDim2.fromOffset(0, 0)
	wpScroll.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	wpScroll.ZIndex = 6
	wpScroll.Visible = false
	wpScroll.Parent = pages.Waypt
	-- Attach UIScale-safe vertical lever to wpScroll (synced with pages.Waypt visibility)
	wpScroll.Parent = mf
	wpScroll.Position = UDim2.fromOffset(cx, by + 24)
	wpScroll.Size = UDim2.fromOffset(iw, bh - 24)
	Hub.ui.wpScroll = wpScroll
	attachScrollHint(wpScroll)

	local wpEmptyLbl = Instance.new("TextLabel")
	wpEmptyLbl.Name = "WpEmpty"
	wpEmptyLbl.Size = UDim2.fromOffset(iw - 10, 44)
	wpEmptyLbl.Position = UDim2.fromOffset(0, 26)
	wpEmptyLbl.BackgroundTransparency = 1
	wpEmptyLbl.Font = Enum.Font.GothamMedium
	wpEmptyLbl.TextSize = 8.5
	wpEmptyLbl.TextColor3 = T.textSub
	wpEmptyLbl.TextWrapped = true
	wpEmptyLbl.Text = "No waypoints for PlaceId " .. Hub.placeKey .. "\nEnter a name & click Create (auto-save)."
	wpEmptyLbl.ZIndex = 7
	wpEmptyLbl.Parent = pages.Waypt

	function Hub.renderWaypoints()
		for _, ch in ipairs(wpScroll:GetChildren()) do
			if ch:IsA("Frame") then ch:Destroy() end
		end
		local list = Hub.waypoints or {}
		wpEmptyLbl.Visible = (#list == 0)
		local dark = Hub.darkTheme
		local rowW = iw - 10
		local y = 0
		for idx, wp in ipairs(list) do
			local row = Instance.new("Frame")
			row.Name = "WpRow" .. idx
			row.Position = UDim2.fromOffset(0, y)
			row.Size = UDim2.fromOffset(rowW, 24)
			row.BackgroundColor3 = dark and Color3.fromRGB(30, 41, 59) or T.pillBg
			row.BorderSizePixel = 0
			row.ZIndex = 7
			row.Parent = wpScroll
			round(row, 6)
			stroke(row, dark and Color3.fromRGB(70, 96, 138) or T.borderSoft, 0.75, 0.25)

			local nm = Instance.new("TextLabel")
			nm.Position = UDim2.fromOffset(6, 1)
			nm.Size = UDim2.fromOffset(rowW - 62, 12)
			nm.BackgroundTransparency = 1
			nm.Font = Enum.Font.GothamBold
			nm.TextSize = 8.5
			nm.TextXAlignment = Enum.TextXAlignment.Left
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			nm.TextColor3 = dark and Color3.fromRGB(235, 243, 255) or T.textInk
			nm.Text = tostring(wp.name or ("WP " .. idx))
			nm.ZIndex = 8
			nm.Parent = row

			local crd = Instance.new("TextLabel")
			crd.Position = UDim2.fromOffset(6, 12)
			crd.Size = UDim2.fromOffset(rowW - 62, 11)
			crd.BackgroundTransparency = 1
			crd.Font = Enum.Font.GothamMedium
			crd.TextSize = 7.5
			crd.TextXAlignment = Enum.TextXAlignment.Left
			crd.TextColor3 = dark and Color3.fromRGB(148, 175, 214) or T.textSub
			crd.Text = string.format("%.0f, %.0f, %.0f", wp.x or 0, wp.y or 0, wp.z or 0)
			crd.ZIndex = 8
			crd.Parent = row

			local wpTitle = tostring(wp.name or ("WP " .. idx))
			local rowPinBtn = Instance.new("TextButton")
			rowPinBtn.Name = "WpRowPin" .. idx
			rowPinBtn.Position = UDim2.fromOffset(0, 0)
			rowPinBtn.Size = UDim2.fromOffset(rowW - 56, 24)
			rowPinBtn.BackgroundTransparency = 1
			rowPinBtn.Text = ""
			rowPinBtn.BorderSizePixel = 0
			rowPinBtn.ZIndex = 9
			rowPinBtn.Parent = row
			rowPinBtn:SetAttribute("UniPinLabel", "TP: " .. wpTitle)
			rowPinBtn:SetAttribute("UniPinWpIdx", idx)
			local tpBtn = mkBtn(row, "Tp" .. idx, rowW - 53, 3, 28, 18, T.btnActive, T.textLight, "TP", 8)
			tpBtn:SetAttribute("UniPinLabel", "TP: " .. wpTitle)
			tpBtn:SetAttribute("UniPinWpIdx", idx)
			local delBtn = mkBtn(row, "Del" .. idx, rowW - 22, 3, 19, 18, Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), "×", 9.5)
			tpBtn.MouseButton1Click:Connect(function() Hub.tpWaypoint(idx) end)
			delBtn.MouseButton1Click:Connect(function()
				Hub.deleteWaypoint(idx)
				Hub.renderWaypoints()
			end)
			y += 27
		end
		-- Below waypoint list: Player & NPC Dropdown Pickers + TP buttons
		if #list == 0 then
			wpEmptyLbl.Visible = false
			local emptyHint = Instance.new("Frame")
			emptyHint.Name = "WpEmptyInline"
			emptyHint.Position = UDim2.fromOffset(0, y)
			emptyHint.Size = UDim2.fromOffset(rowW, 18)
			emptyHint.BackgroundTransparency = 1
			emptyHint.ZIndex = 7
			emptyHint.Parent = wpScroll
			local el = Instance.new("TextLabel")
			el.Size = UDim2.fromScale(1, 1)
			el.BackgroundTransparency = 1
			el.Font = Enum.Font.GothamMedium
			el.TextSize = 8
			el.TextColor3 = dark and Color3.fromRGB(148, 175, 214) or T.textSub
			el.Text = "No waypoints (PlaceId " .. Hub.placeKey .. ") — enter name & click Create"
			el.ZIndex = 8
			el.Parent = emptyHint
			y += 21
		else
			wpEmptyLbl.Visible = false
		end

		if not Hub.moveToPos then
			function Hub.moveToPos(pos)
				if typeof(pos) ~= "Vector3" then return false end
				local ch, hrp, hum = getChar()
				if not hrp and ch then
					hrp = ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Head")
				end
				if not hrp then return false end
				if (Hub.wpMoveMode == "Tween" or Hub.wpMoveMode == "Walk" or Hub.tweenAllFeatures) and Hub.tweenMoveTo then
					task.spawn(function()
						pcall(function()
							if hum and hum.Sit then hum.Sit = false end
						end)
						Hub.tweenMoveTo(hrp, pos)
					end)
					return true
				end
				local ok = pcall(function()
					if hum and hum.Sit then hum.Sit = false end
					hrp.CFrame = CFrame.new(pos)
					hrp.AssemblyLinearVelocity = Vector3.zero
				end)
				return ok
			end
		end

		if not Hub.findMapExtremePos then
			function Hub.findMapExtremePos(isHighest)
				local charSet = {}
				for _, p in ipairs(Players:GetPlayers()) do
					if p.Character then charSet[p.Character] = true end
				end
				local okFd, fdVal = pcall(function() return workspace.FallenPartsDestroyHeight end)
				local voidY = (okFd and typeof(fdVal) == "number" and fdVal == fdVal) and (fdVal + 12) or -488
				local badWords = { "kill", "lava", "void", "death", "hurt", "damage", "barrier", "border", "skybox", "cloud", "clip", "invisible", "effect", "debris", "hitbox" }
				local bestY = isHighest and -math.huge or math.huge
				local bestPos = nil
				local fallbackY = isHighest and -math.huge or math.huge
				local fallbackPos = nil

				for _, inst in ipairs(workspace:GetDescendants()) do
					if inst:IsA("BasePart") and inst ~= workspace.Terrain then
						local skip = false
						local anc = inst.Parent
						while anc and anc ~= workspace do
							if charSet[anc] or anc:FindFirstChildOfClass("Humanoid") then
								skip = true
								break
							end
							anc = anc.Parent
						end
						if not skip then
							local nm = string.lower(inst.Name)
							for _, bw in ipairs(badWords) do
								if string.find(nm, bw, 1, true) then skip = true break end
							end
						end
						local sz = inst.Size
						if not skip and sz.X >= 3 and sz.Z >= 3 and sz.X < 900 and sz.Z < 900 and sz.Y < 900 then
							local surfY = inst.Position.Y + sz.Y * 0.5
							if surfY > voidY and surfY < 5000 then
								local stand = Vector3.new(inst.Position.X, surfY + 3.5, inst.Position.Z)
								if inst.Anchored and inst.CanCollide and inst.Transparency < 0.9 then
									if (isHighest and surfY > bestY) or (not isHighest and surfY < bestY) then
										bestY = surfY
										bestPos = stand
									end
								elseif (isHighest and surfY > fallbackY) or (not isHighest and surfY < fallbackY) then
									fallbackY = surfY
									fallbackPos = stand
								end
							end
						end
					end
				end
				return bestPos or fallbackPos
			end
		end

		if not Hub.refreshWpStructList then
			function Hub.refreshWpStructList(query)
				local q = string.lower((query or Hub.wpStructQuery or ""):match("^%s*(.-)%s*$"))
				local lpChar = player.Character
				local myHrp = lpChar and (lpChar:FindFirstChild("HumanoidRootPart") or lpChar:FindFirstChild("Head"))
				local myPos = myHrp and myHrp.Position
				local ignoreWords = {
					"effect", "vfx", "fx", "debris", "rubble", "bullet", "projectile", "hitbox",
					"camera", "sound", "spawn", "grass", "bush", "leaf", "flower", "trash",
					"lamp", "fence", "rail", "wire", "coin", "drop", "item", "tool", "weapon",
					"pet", "npc", "enemy", "bot", "char", "particle", "beam", "trail", "thrown",
				}
				local genericNames = { model = true, folder = true, part = true, meshpart = true, union = true, map = true, structures = true, buildings = true, world = true, assets = true, props = true, workspace = true }
				local containerHints = { map = true, structures = true, buildings = true, world = true, city = true, town = true, area = true, locations = true, landmarks = true, environment = true, arena = true, district = true, zones = true, stages = true, assets = true, destructible = true, rooms = true, floors = true }

				local function hasIgnoreWord(name)
					local ln = string.lower(name)
					for _, w in ipairs(ignoreWords) do
						if string.find(ln, w, 1, true) then return true end
					end
					return false
				end

				local function analyzeContainer(obj)
					if obj:FindFirstChildOfClass("Humanoid") then return nil end
					local count = 0
					local minX, minY, minZ = math.huge, math.huge, math.huge
					local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
					local topPart = nil
					local topSurfY = -math.huge
					local desc = obj:GetDescendants()
					if #desc > 1200 then return nil end -- descend into huge whole-map wrappers instead
					for _, d in ipairs(desc) do
						if d:IsA("BasePart") and d.Transparency < 0.95 then
							local p, s = d.Position, d.Size
							if s.X < 600 and s.Z < 600 then
								count += 1
								local hx, hy, hz = s.X * 0.5, s.Y * 0.5, s.Z * 0.5
								if p.X - hx < minX then minX = p.X - hx end
								if p.Y - hy < minY then minY = p.Y - hy end
								if p.Z - hz < minZ then minZ = p.Z - hz end
								if p.X + hx > maxX then maxX = p.X + hx end
								if p.Y + hy > maxY then maxY = p.Y + hy end
								if p.Z + hz > maxZ then maxZ = p.Z + hz end
								if d.CanCollide and d.Anchored and (p.Y + hy) > topSurfY then
									topSurfY = p.Y + hy
									topPart = d
								end
							end
						end
					end
					if count == 0 then return nil end
					local sx, sy, sz = maxX - minX, maxY - minY, maxZ - minZ
					local vol = sx * sy * sz
					local maxDim = math.max(sx, sy, sz)
					if (count < 2 and maxDim < 18) or vol < 350 or sx > 550 or sz > 550 then return nil end

					local cx = (minX + maxX) * 0.5
					local cz = (minZ + maxZ) * 0.5
					local standY = (topSurfY > -math.huge) and (topSurfY + 3.5) or (maxY + 3.5)
					local standPos = Vector3.new(cx, standY, cz)
					local rp = RaycastParams.new()
					rp.FilterType = Enum.RaycastFilterType.Exclude
					rp.FilterDescendantsInstances = lpChar and { lpChar } or {}
					local rayHit = workspace:Raycast(Vector3.new(cx, maxY + 12, cz), Vector3.new(0, -(sy + 24), 0), rp)
					if rayHit then
						standPos = rayHit.Position + Vector3.new(0, 3.5, 0)
					elseif topPart then
						standPos = Vector3.new(topPart.Position.X, topSurfY + 3.5, topPart.Position.Z)
					end

					local rawName = tostring(obj.Name or "")
					local isNamed = not genericNames[string.lower(rawName)] and #rawName >= 3
					local displayName = rawName
					if not isNamed then
						local pn = obj.Parent and obj.Parent.Name or ""
						local tag = (sy >= 38) and "Tower" or ((sx >= 40 or sz >= 40) and "Hall" or "Building")
						if #pn >= 3 and not genericNames[string.lower(pn)] then
							displayName = pn .. " " .. tag
						else
							displayName = string.format("%s (%dx%d)", tag, math.floor(sx), math.floor(sz))
						end
					end
					return {
						name = displayName,
						rawName = rawName,
						pos = standPos,
						parts = count,
						height = math.floor(sy + 0.5),
						isNamed = isNamed,
						dist = myPos and (standPos - myPos).Magnitude or 0,
						model = obj,
					}
				end

				local candidates = {}
				local seenPos = {}
				local function visit(parent, depth)
					if depth > 4 or #candidates >= 150 then return end
					for _, ch in ipairs(parent:GetChildren()) do
						if (ch:IsA("Model") or ch:IsA("Folder")) and not hasIgnoreWord(ch.Name) and not Players:GetPlayerFromCharacter(ch) then
							local ln = string.lower(ch.Name)
							if containerHints[ln] or (ch:IsA("Folder") and #ch:GetChildren() >= 2 and depth < 3) then
								visit(ch, depth + 1)
							else
								local info = analyzeContainer(ch)
								if info then
									local key = string.lower(info.name) .. ":" .. tostring(math.floor(info.pos.X / 12)) .. "," .. tostring(math.floor(info.pos.Z / 12))
									if not seenPos[key] then
										seenPos[key] = true
										if q == "" or string.find(string.lower(info.name), q, 1, true) or string.find(string.lower(info.rawName), q, 1, true) then
											table.insert(candidates, info)
										end
									end
								elseif depth < 4 then
									visit(ch, depth + 1)
								end
							end
						end
					end
				end
				visit(workspace, 0)

				table.sort(candidates, function(a, b)
					if a.isNamed ~= b.isNamed then return a.isNamed end
					return a.dist < b.dist
				end)
				while #candidates > 60 do table.remove(candidates) end
				Hub.wpStructList = candidates
				return candidates
			end
		end

		local tpBox = Instance.new("Frame")
		tpBox.Name = "WpTpTargets"
		tpBox.Position = UDim2.fromOffset(0, y + 2)
		tpBox.Size = UDim2.fromOffset(rowW, 147)
		tpBox.BackgroundTransparency = 1
		tpBox.ZIndex = 7
		tpBox.Parent = wpScroll

		local halfW = math.floor((rowW - 4) / 2)
		local pName = (Hub.wpSelPlayer and Hub.wpSelPlayer.Parent == Players) and Hub.wpSelPlayer.Name or "Select Player"
		local nName = (Hub.wpSelNpc and Hub.wpSelNpc.Parent) and Hub.wpSelNpc.Name or "Select NPC"
		local sName = (Hub.wpSelStruct and Hub.wpSelStruct.name) or "Select Structure"

		local plrArrow = (Hub.wpDropKind == "plr") and " ▲" or " ▼"
		local npcArrow = (Hub.wpDropKind == "npc") and " ▲" or " ▼"
		local structArrow = (Hub.wpDropKind == "struct") and " ▲" or " ▼"
		local moveMode = (Hub.wpMoveMode == "Tween" or Hub.wpMoveMode == "Walk") and Hub.wpMoveMode or "TP"
		local moveArrow = (Hub.wpDropKind == "move") and " ▲" or " ▼"

		local moveW = math.min(138, rowW)
		local moveX = math.floor((rowW - moveW) / 2)
		local movePickBtn = mkBtn(tpBox, "WpMoveModeBtn", moveX, 0, moveW, 21, dark and Color3.fromRGB(30, 41, 59) or T.pillBg, dark and Color3.fromRGB(235, 243, 255) or T.textInk, "Move Mode: " .. moveMode .. moveArrow, 8)
		movePickBtn.TextTruncate = Enum.TextTruncate.AtEnd

		local plrPickBtn = mkBtn(tpBox, "WpPickPlr", 0, 24, halfW, 21, dark and Color3.fromRGB(30, 41, 59) or T.pillBg, dark and Color3.fromRGB(235, 243, 255) or T.textInk, "Player: " .. pName .. plrArrow, 8)
		plrPickBtn.TextTruncate = Enum.TextTruncate.AtEnd
		local npcPickBtn = mkBtn(tpBox, "WpPickNpc", halfW + 4, 24, rowW - halfW - 4, 21, dark and Color3.fromRGB(30, 41, 59) or T.pillBg, dark and Color3.fromRGB(235, 243, 255) or T.textInk, "NPC: " .. nName .. npcArrow, 8)
		npcPickBtn.TextTruncate = Enum.TextTruncate.AtEnd

		local tpPlrBtn = mkBtn(tpBox, "WpTpSelPlr", 0, 48, halfW, 21, T.btnActive, T.textLight, "Teleport Player", 8.5)
		tpPlrBtn:SetAttribute("UniPinAction", "tpSelPlr")
		local tpNpcBtn = mkBtn(tpBox, "WpTpSelNpc", halfW + 4, 48, rowW - halfW - 4, 21, T.btnSkyDeep, T.textInk, "Teleport NPC", 8.5)
		tpNpcBtn:SetAttribute("UniPinAction", "tpSelNpc")

		-- Row 4: Highest / Lowest point teleports
		local tpHighBtn = mkBtn(tpBox, "WpTpHighest", 0, 74, halfW, 21, T.btnIce, T.textInk, "Teleport Highest Point", 8)
		local tpLowBtn = mkBtn(tpBox, "WpTpLowest", halfW + 4, 74, rowW - halfW - 4, 21, T.btnSky, T.textInk, "Teleport Lowest Point", 8)

		-- Row 5: Smart Structure selector + search filter
		local pickW = math.floor(rowW * 0.64)
		local structPickBtn = mkBtn(tpBox, "WpPickStruct", 0, 99, pickW, 21, dark and Color3.fromRGB(30, 41, 59) or T.pillBg, dark and Color3.fromRGB(235, 243, 255) or T.textInk, "Structure: " .. sName .. structArrow, 8)
		structPickBtn.TextTruncate = Enum.TextTruncate.AtEnd
		local structSearch = mkBox(tpBox, "WpStructSearch", pickW + 4, 99, rowW - pickW - 4, 21, Hub.wpStructQuery or "", 8)
		structSearch.PlaceholderText = "Search structure..."
		structSearch.PlaceholderColor3 = dark and Color3.fromRGB(148, 175, 214) or T.textSub
		structSearch.FocusLost:Connect(function()
			Hub.wpStructQuery = structSearch.Text or ""
			if Hub.wpDropKind == "struct" and Hub.ui and Hub.ui.wpDropMenu and Hub.ui.wpDropMenu.Visible then
				if Hub.closeWpDropdown then Hub.closeWpDropdown() end
				if Hub.toggleWpDropdown then Hub.toggleWpDropdown("struct") end
			end
		end)

		-- Row 6: Teleport to selected Structure
		local tpStructBtn = mkBtn(tpBox, "WpTpStruct", 0, 123, rowW, 21, T.btnActive, T.textLight, "Teleport to Structure", 8.5)

		plrPickBtn.MouseButton1Click:Connect(function()
			Hub.toggleWpDropdown("plr")
		end)
		npcPickBtn.MouseButton1Click:Connect(function()
			Hub.toggleWpDropdown("npc")
		end)
		movePickBtn.MouseButton1Click:Connect(function()
			Hub.toggleWpDropdown("move")
		end)
		structPickBtn.MouseButton1Click:Connect(function()
			Hub.wpStructQuery = structSearch.Text or ""
			Hub.toggleWpDropdown("struct")
		end)
		tpPlrBtn.MouseButton1Click:Connect(function()
			if not (Hub.wpSelPlayer and Hub.wpSelPlayer.Parent == Players) then Hub.cycleWpPlayer() end
			if Hub.wpSelPlayer and Hub.wpSelPlayer.Character then
				Hub.tpToModel(Hub.wpSelPlayer.Character)
			end
		end)
		tpNpcBtn.MouseButton1Click:Connect(function()
			if not (Hub.wpSelNpc and Hub.wpSelNpc.Parent) then Hub.cycleWpNpc() end
			if Hub.wpSelNpc then
				Hub.tpToModel(Hub.wpSelNpc)
			end
		end)
		tpHighBtn.MouseButton1Click:Connect(function()
			tpHighBtn.Text = "Scanning..."
			task.spawn(function()
				local ok, p = pcall(Hub.findMapExtremePos, true)
				if ok and p then
					Hub.moveToPos(p)
					tpHighBtn.Text = "Teleport Highest Point"
				else
					tpHighBtn.Text = "Not Found"
					task.wait(1.1)
					if tpHighBtn and tpHighBtn.Parent then tpHighBtn.Text = "Teleport Highest Point" end
				end
			end)
		end)
		tpLowBtn.MouseButton1Click:Connect(function()
			tpLowBtn.Text = "Scanning..."
			task.spawn(function()
				local ok, p = pcall(Hub.findMapExtremePos, false)
				if ok and p then
					Hub.moveToPos(p)
					tpLowBtn.Text = "Teleport Lowest Point"
				else
					tpLowBtn.Text = "Not Found"
					task.wait(1.1)
					if tpLowBtn and tpLowBtn.Parent then tpLowBtn.Text = "Teleport Lowest Point" end
				end
			end)
		end)
		tpStructBtn.MouseButton1Click:Connect(function()
			local origTxt = "Teleport to Structure"
			if not Hub.wpSelStruct or not Hub.wpSelStruct.pos then
				tpStructBtn.Text = "Scanning..."
				local ok, list = pcall(Hub.refreshWpStructList, structSearch.Text or "")
				if ok and list and list[1] then Hub.wpSelStruct = list[1] end
			end
			if Hub.wpSelStruct and Hub.wpSelStruct.pos then
				Hub.moveToPos(Hub.wpSelStruct.pos)
				tpStructBtn.Text = origTxt
			else
				tpStructBtn.Text = "No Structure Found"
				task.delay(1.1, function()
					if tpStructBtn and tpStructBtn.Parent then tpStructBtn.Text = origTxt end
				end)
			end
		end)

		y += 151
		wpScroll.CanvasSize = UDim2.fromOffset(0, math.max(0, y))
		if scrollHints[wpScroll] then scrollHints[wpScroll]() end
	end

	-- Floating Popup Dropdown Table for Waypt Player / NPC selection
	Hub.wpDropKind = nil
	local wpDropMenu = Instance.new("ScrollingFrame")
	wpDropMenu.Name = "WpDropMenu"
	wpDropMenu.Position = UDim2.fromOffset(cx, by + bh + 4)
	wpDropMenu.Size = UDim2.fromOffset(iw, 94)
	wpDropMenu.BackgroundColor3 = T.panelBg
	wpDropMenu.BorderSizePixel = 0
	wpDropMenu.ScrollingDirection = Enum.ScrollingDirection.Y
	wpDropMenu.ScrollBarThickness = 4
	wpDropMenu.ScrollBarImageColor3 = T.borderFocus
	wpDropMenu.ScrollBarImageTransparency = 0.1
	wpDropMenu.CanvasSize = UDim2.fromOffset(0, 0)
	wpDropMenu.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	wpDropMenu.ZIndex = 24
	wpDropMenu.Visible = false
	wpDropMenu.Parent = mf
	round(wpDropMenu, 8)
	local wpDropStroke = stroke(wpDropMenu, T.borderFocus, 1.2, 0.08)
	local wpDropPad = Instance.new("UIPadding", wpDropMenu)
	wpDropPad.PaddingLeft, wpDropPad.PaddingRight, wpDropPad.PaddingTop, wpDropPad.PaddingBottom =
		UDim.new(0, 4), UDim.new(0, 6), UDim.new(0, 4), UDim.new(0, 4)
	local wpDropLay = Instance.new("UIListLayout", wpDropMenu)
	wpDropLay.Padding = UDim.new(0, 3)
	wpDropLay.SortOrder = Enum.SortOrder.LayoutOrder
	Hub.ui.wpDropMenu = wpDropMenu

	function Hub.closeWpDropdown()
		Hub.wpDropKind = nil
		wpDropMenu.Visible = false
	end

	function Hub.toggleWpDropdown(kind)
		if Hub.wpDropKind == kind and wpDropMenu.Visible then
			Hub.closeWpDropdown()
			Hub.renderWaypoints()
			return
		end
		Hub.wpDropKind = kind
		local dark = Hub.darkTheme
		wpDropMenu.BackgroundColor3 = dark and Color3.fromRGB(22, 31, 48) or T.panelBg
		if wpDropStroke then wpDropStroke.Color = dark and Color3.fromRGB(96, 180, 255) or T.borderFocus end

		for _, ch in ipairs(wpDropMenu:GetChildren()) do
			if ch:IsA("TextButton") or ch:IsA("TextLabel") then ch:Destroy() end
		end

		local items = {}
		if kind == "move" then
			table.insert(items, { label = "TP (Instant)", obj = "TP" })
			table.insert(items, { label = "Tween (Uses Extra Flight)", obj = "Tween" })
			table.insert(items, { label = "Walk (Auto Raycast)", obj = "Walk" })
		elseif kind == "struct" then
			local list = Hub.refreshWpStructList and Hub.refreshWpStructList(Hub.wpStructQuery or "") or {}
			for _, s in ipairs(list) do
				local lbl = string.format("%s (%.0fm • %dp • h%d)", tostring(s.name), s.dist or 0, s.parts or 0, s.height or 0)
				table.insert(items, { label = lbl, obj = s })
			end
		elseif kind == "plr" then
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= player then table.insert(items, { label = p.Name, obj = p }) end
			end
			table.sort(items, function(a, b) return a.label < b.label end)
		else
			local lpChar = player.Character
			local myHrp = lpChar and (lpChar:FindFirstChild("HumanoidRootPart") or lpChar:FindFirstChild("Head"))
			local myPos = myHrp and myHrp.Position
			for _, m in ipairs(Hub.refreshWpNpcList()) do
				local dTxt = ""
				if myPos then
					local h = m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Head")
					if h then dTxt = string.format(" (%.0fm)", (h.Position - myPos).Magnitude) end
				end
				table.insert(items, { label = tostring(m.Name) .. dTxt, obj = m })
			end
		end

		local count = #items
		if count == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, 0, 0, 22)
			empty.BackgroundTransparency = 1
			empty.Font = Enum.Font.GothamMedium
			empty.TextSize = 8.5
			empty.TextColor3 = dark and Color3.fromRGB(148, 175, 214) or T.textSub
			empty.Text = (kind == "plr") and "No other players" or ((kind == "struct") and "No matching structures found" or "No living NPCs found")
			empty.ZIndex = 25
			empty.Parent = wpDropMenu
			count = 1
		else
			for idx, it in ipairs(items) do
				local sel = (kind == "move" and (Hub.wpMoveMode or "TP") == it.obj) or (kind == "plr" and Hub.wpSelPlayer == it.obj) or (kind == "npc" and Hub.wpSelNpc == it.obj) or (kind == "struct" and Hub.wpSelStruct and it.obj and Hub.wpSelStruct.model == it.obj.model)
				local btn = Instance.new("TextButton")
				btn.LayoutOrder = idx
				btn.Size = UDim2.new(1, 0, 0, 20)
				btn.BackgroundColor3 = sel and T.btnActive or (dark and Color3.fromRGB(34, 48, 72) or T.pillBg)
				btn.TextColor3 = sel and T.textLight or (dark and Color3.fromRGB(235, 243, 255) or T.textInk)
				btn.Font = Enum.Font.GothamBold
				btn.TextSize = 8.5
				btn.TextXAlignment = Enum.TextXAlignment.Left
				btn.TextTruncate = Enum.TextTruncate.AtEnd
				btn.Text = (sel and "✓ " or "  ") .. it.label
				btn.BorderSizePixel = 0
				btn.ZIndex = 25
				btn.Parent = wpDropMenu
				round(btn, 5)
				btn.MouseButton1Click:Connect(function()
					if kind == "move" then
						Hub.wpMoveMode = it.obj
						if it.obj == "Walk" and Hub.tweenCfg then
							Hub.tweenCfg.mode = "Raycast"
							if Hub.syncExtraTweenBtn then Hub.syncExtraTweenBtn() end
						end
						if Hub.saveUiSelections then Hub.saveUiSelections() end
					elseif kind == "struct" then
						Hub.wpSelStruct = it.obj
					elseif kind == "plr" then
						Hub.wpSelPlayer = it.obj
					else
						Hub.wpSelNpc = it.obj
					end
					Hub.closeWpDropdown()
					Hub.renderWaypoints()
				end)
			end
		end

		local totalH = count * 23 + 6
		wpDropMenu.CanvasSize = UDim2.fromOffset(0, totalH)
		wpDropMenu.Size = UDim2.fromOffset(iw, math.min(96, math.max(30, totalH)))
		wpDropMenu.Position = UDim2.fromOffset(cx, by + bh + 3)
		wpDropMenu.Visible = true
		Hub.renderWaypoints()
	end

	Hub.renderWaypoints()

	-- Extra Tab (All Instant ProximityPrompt / Auto Prompt controls + Extra toggles)
	;(function()
		local eS = Instance.new("ScrollingFrame")
		eS.Name, eS.Position, eS.Size, eS.BackgroundTransparency, eS.BorderSizePixel, eS.ZIndex, eS.Visible, eS.Parent =
			"ExtraPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
		eS.ScrollingDirection, eS.ScrollBarThickness, eS.ScrollBarImageColor3, eS.ScrollBarImageTransparency, eS.CanvasSize, eS.ElasticBehavior =
			Enum.ScrollingDirection.Y, 4, T.borderFocus, 0.08, UDim2.fromOffset(0, 268), Enum.ElasticBehavior.WhenScrollable
		pages.Extra = eS
		attachScrollHint(eS)
		local ew = iw - 6
		local ehalf = math.floor((ew - 4) / 2)

		Hub.mkSectionHdr(eS, "INSTANT PROMPT & INTERACT", 0)
		Hub.ui.extraInstantPromptBtn = mkBtn(eS, "ExtraInstantPrompt", 0, 17, ehalf, 22, T.btnSkyDeep, T.textInk, "Instant Prompt: OFF", 8)
		Hub.ui.extraAutoPromptBtn = mkBtn(eS, "ExtraAutoPrompt", ehalf + 4, 17, ew - ehalf - 4, 22, T.btnSky, T.textInk, "Auto Prompt: OFF", 8)

		Hub.ui.extraPromptBoostBtn = mkBtn(eS, "ExtraPromptBoost", 0, 42, ew - 118, 21, T.btnIce, T.textInk, "No Line of Sight / Range: OFF", 7.8)
		local prBox = mkBox(eS, "ExtraPromptRange", ew - 114, 42, 54, 21, "24", 8)
		prBox.PlaceholderText = "studs"
		Hub.ui.extraPromptRangeBox = prBox
		local pdBox = mkBox(eS, "ExtraPromptDelay", ew - 56, 42, 56, 21, "150", 8)
		pdBox.PlaceholderText = "ms"
		Hub.ui.extraPromptDelayBox = pdBox

		Hub.ui.extraTrigNearBtn = mkBtn(eS, "ExtraTrigNearest", 0, 66, ehalf, 21, T.btnActive, T.textLight, "Trigger Nearest", 8)
		Hub.ui.extraAutoClickDetBtn = mkBtn(eS, "ExtraAutoCD", ehalf + 4, 66, ew - ehalf - 4, 21, T.btnSky, T.textInk, "Auto ClickDetector: OFF", 8)

		Hub.tweenCfg = Hub.tweenCfg or { mode = "Normal", speed = 80, flatHeight = 60 }
		Hub.mkSectionHdr(eS, "TWEEN FLIGHT", 93)
		local twBtnW = ew - 86
		Hub.ui.extraTweenModeBtn = mkBtn(eS, "ExtraTweenMode", 0, 110, twBtnW, 22, T.pillBg, T.textInk, "Tween: " .. tostring(Hub.tweenCfg.mode), 8)
		Hub.ui.extraTweenModeBtn.TextXAlignment = Enum.TextXAlignment.Left
		Hub.ui.extraTweenModeBtn.TextTruncate = Enum.TextTruncate.AtEnd
		do local p = Instance.new("UIPadding", Hub.ui.extraTweenModeBtn); p.PaddingLeft = UDim.new(0, 6) end
		Hub.ui.extraTweenArrowBtn = mkBtn(eS, "ExtraTweenArrow", twBtnW + 3, 110, 22, 22, T.btnSky, T.textInk, "▼", 8.5)
		local tSpdBox = mkBox(eS, "ExtraTweenSpd", ew - 57, 110, 57, 22, tostring(Hub.tweenCfg.speed), 8)
		tSpdBox.PlaceholderText = "speed"
		Hub.ui.extraTweenSpdBox = tSpdBox

		local tweenMenuW = twBtnW + 25
		local tweenMenuH = 88
		local tweenMenuOpen = false
		local tweenMenuAnim = nil
		local tweenMenuTok = 0

		local tweenMenu = Instance.new("Frame")
		tweenMenu.Name = "ExtraTweenMenu"
		tweenMenu.Size = UDim2.fromOffset(tweenMenuW, 0)
		tweenMenu.BackgroundColor3 = T.panelBg
		tweenMenu.BackgroundTransparency = 0.04
		tweenMenu.BorderSizePixel = 0
		tweenMenu.ClipsDescendants = true
		tweenMenu.Visible = false
		tweenMenu.ZIndex = 65
		tweenMenu.Parent = mf
		round(tweenMenu, 7)
		local tweenMenuStroke = stroke(tweenMenu, T.borderFocus, 1, 0.2)
		Hub.ui.extraTweenMenu = tweenMenu

		local tweenOptions = {
			{ id = "Normal",  label = "Normal (Default)" },
			{ id = "Raycast", label = "Raycast (Avoid Walls)" },
			{ id = "Walk",    label = "Walk (Auto Raycast)" },
			{ id = "Flat",    label = "Flat (Air Cruise)" },
		}

		local function cancelTweenMenuAnim()
			if tweenMenuAnim then
				pcall(function() tweenMenuAnim:Cancel() end)
				tweenMenuAnim = nil
			end
		end

		local function syncTweenModeBtn()
			local mode = (Hub.tweenCfg and Hub.tweenCfg.mode) or "Normal"
			local isDark = Hub.darkTheme or Hub.rainbowTheme
			if Hub.ui.extraTweenModeBtn then
				Hub.ui.extraTweenModeBtn.Text = (mode == "Walk") and "Tween: Walk (RC)" or ("Tween: " .. tostring(mode))
				Hub.ui.extraTweenModeBtn.BackgroundColor3 = isDark and Color3.fromRGB(30, 41, 59) or T.pillBg
				Hub.ui.extraTweenModeBtn.TextColor3 = isDark and Color3.fromRGB(235, 243, 255) or T.textInk
			end
			if Hub.ui.extraTweenArrowBtn then
				Hub.ui.extraTweenArrowBtn.Text = tweenMenuOpen and "▲" or "▼"
				Hub.ui.extraTweenArrowBtn.BackgroundColor3 = isDark and Color3.fromRGB(38, 56, 84) or T.btnSky
				Hub.ui.extraTweenArrowBtn.TextColor3 = isDark and Color3.fromRGB(235, 243, 255) or T.textInk
			end
		end
		Hub.syncExtraTweenBtn = syncTweenModeBtn

		local function closeExtraTweenMenu(instant)
			tweenMenuTok += 1
			local tok = tweenMenuTok
			tweenMenuOpen = false
			cancelTweenMenuAnim()
			if Hub.ui.extraTweenArrowBtn then Hub.ui.extraTweenArrowBtn.Text = "▼" end
			if instant or not tweenMenu.Visible then
				tweenMenu.Size = UDim2.fromOffset(tweenMenuW, 0)
				tweenMenu.Visible = false
				return
			end
			local ok, tw = pcall(function()
				return TweenService:Create(
					tweenMenu,
					TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{ Size = UDim2.fromOffset(tweenMenuW, 0) }
				)
			end)
			if ok and tw then
				tweenMenuAnim = tw
				tw.Completed:Connect(function()
					if tweenMenuTok == tok and not tweenMenuOpen then
						tweenMenu.Visible = false
						tweenMenuAnim = nil
					end
				end)
				tw:Play()
			else
				tweenMenu.Size = UDim2.fromOffset(tweenMenuW, 0)
				tweenMenu.Visible = false
			end
		end
		Hub.closeExtraTweenMenu = closeExtraTweenMenu

		local function positionTweenMenu()
			local sc = (Hub.ui.uiScale and Hub.ui.uiScale.Scale) or 1
			local btnPos = Hub.ui.extraTweenModeBtn.AbsolutePosition
			local mfPos = mf.AbsolutePosition
			local rx = (btnPos.X - mfPos.X) / math.max(0.1, sc)
			local ry = (btnPos.Y - mfPos.Y) / math.max(0.1, sc) + 24
			-- Clamp cleanly inside mf vertically so it never clips off-screen
			local maxY = (mf.AbsoluteSize.Y / math.max(0.1, sc)) - tweenMenuH - 4
			if ry > maxY then ry = math.max(4, ry - tweenMenuH - 26) end
			tweenMenu.Position = UDim2.fromOffset(rx, ry)
		end

		local function rebuildTweenMenu()
			for _, ch in ipairs(tweenMenu:GetChildren()) do
				if ch:IsA("TextButton") then ch:Destroy() end
			end
			local isDark = Hub.darkTheme or Hub.rainbowTheme
			tweenMenu.BackgroundColor3 = isDark and Color3.fromRGB(22, 31, 48) or T.panelBg
			tweenMenuStroke.Color = isDark and Color3.fromRGB(96, 180, 255) or T.borderFocus
			local y = 4
			for _, opt in ipairs(tweenOptions) do
				local sel = (Hub.tweenCfg.mode or "Normal") == opt.id
				local ob = mkBtn(
					tweenMenu, "TwOpt_" .. opt.id, 4, y, tweenMenuW - 8, 19,
					sel and T.btnActive or (isDark and Color3.fromRGB(32, 44, 68) or T.btnSky),
					sel and T.textLight or (isDark and Color3.fromRGB(235, 243, 255) or T.textInk),
					(sel and "✓ " or "   ") .. opt.label, 7.8
				)
				ob.TextXAlignment = Enum.TextXAlignment.Left
				ob.ZIndex = 66
				do local op = Instance.new("UIPadding", ob); op.PaddingLeft = UDim.new(0, 4) end
				ob.MouseButton1Click:Connect(function()
					Hub.tweenCfg.mode = opt.id
					if Hub.saveUiSelections then Hub.saveUiSelections() end
					-- Update button label immediately with zero lag
					syncTweenModeBtn()
					closeExtraTweenMenu(false)
				end)
				y += 20
			end
		end

		local function toggleTweenMenu(force)
			local open = (force ~= nil) and force or (not tweenMenuOpen)
			if open then
				if not eS.Visible or not mf.Visible then
					closeExtraTweenMenu(true)
					return
				end
				tweenMenuTok += 1
				tweenMenuOpen = true
				cancelTweenMenuAnim()
				rebuildTweenMenu()
				positionTweenMenu()
				tweenMenu.Size = UDim2.fromOffset(tweenMenuW, 0)
				tweenMenu.Visible = true
				if Hub.ui.extraTweenArrowBtn then Hub.ui.extraTweenArrowBtn.Text = "▲" end
				local ok, tw = pcall(function()
					return TweenService:Create(
						tweenMenu,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Size = UDim2.fromOffset(tweenMenuW, tweenMenuH) }
					)
				end)
				if ok and tw then
					tweenMenuAnim = tw
					tw:Play()
				else
					tweenMenu.Size = UDim2.fromOffset(tweenMenuW, tweenMenuH)
				end
			else
				closeExtraTweenMenu(false)
			end
		end
		Hub.ui.extraTweenModeBtn.MouseButton1Click:Connect(function() toggleTweenMenu() end)
		Hub.ui.extraTweenArrowBtn.MouseButton1Click:Connect(function() toggleTweenMenu() end)
		eS:GetPropertyChangedSignal("Visible"):Connect(function()
			if not eS.Visible then closeExtraTweenMenu(true) end
		end)
		eS:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			if tweenMenuOpen then closeExtraTweenMenu(true) end
		end)
		mf:GetPropertyChangedSignal("Visible"):Connect(function()
			if not mf.Visible then closeExtraTweenMenu(true) end
		end)
		syncTweenModeBtn()
		tSpdBox.FocusLost:Connect(function()
			local v = tonumber(tSpdBox.Text:match("%d+"))
			if v then
				local clamped = math.clamp(math.floor(v), 10, 500)
				Hub.tweenCfg.speed = clamped
				if Hub.farm then Hub.farm.tweenSpeed = clamped end
				if Hub.saveUiSelections then Hub.saveUiSelections() end
			end
			tSpdBox.Text = tostring(Hub.tweenCfg.speed)
		end)

		-- Shared Tween flight helper (Normal / Raycast dodge / Flat air path)
		local function tweenLeg(hrp, destPos, spd, stopFn, guardRp)
			if not hrp or not hrp.Parent then return false, false end
			local dist = (destPos - hrp.Position).Magnitude
			if dist < 1.2 then return true, false end
			local dur = math.clamp(dist / math.max(10, spd), 0.05, 12.0)
			local okTw, tw = pcall(function()
				return TweenService:Create(hrp, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = CFrame.new(destPos) })
			end)
			if not (okTw and tw) then return false, false end
			if Hub.tweenCfg.activeTween then
				pcall(function() Hub.tweenCfg.activeTween:Cancel() end)
			end
			Hub.tweenCfg.activeTween = tw
			if Hub.farm then Hub.farm.activeTween = tw end
			local myCancelTok = Hub.tweenCancelToken or 0
			local done = false
			local hitWall = false
			local conn
			conn = tw.Completed:Connect(function() done = true end)
			tw:Play()
			while not done and not Hub.unloaded do
				if (Hub.tweenCancelToken or 0) ~= myCancelTok or (stopFn and stopFn()) then
					pcall(function() tw:Cancel() end)
					break
				end
				if not hrp or not hrp.Parent then
					pcall(function() tw:Cancel() end)
					break
				end
				-- Live forward whisker guard so Raycast mode NEVER slams into a wall
				if guardRp then
					local rem = destPos - hrp.Position
					if rem.Magnitude > 1.8 then
						local stepDir = rem.Unit
						local lookDist = math.min(rem.Magnitude, 3.8)
						local wHit = workspace:Raycast(hrp.Position, stepDir * lookDist, guardRp)
						if wHit then
							hitWall = true
							pcall(function() tw:Cancel() end)
							break
						end
					end
				end
				task.wait(0.03)
			end
			if conn then pcall(function() conn:Disconnect() end) end
			if Hub.tweenCfg.activeTween == tw then Hub.tweenCfg.activeTween = nil end
			if Hub.farm and Hub.farm.activeTween == tw then Hub.farm.activeTween = nil end
			return done, hitWall
		end

		Hub.tweenMoveTo = function(hrp, targetPos, stopFn)
			if not hrp or not hrp.Parent or not targetPos then return false end
			if stopFn ~= nil and typeof(stopFn) ~= "function" then stopFn = nil end
			local cfg = Hub.tweenCfg or { mode = "Normal", speed = 80, flatHeight = 60 }
			local spd = math.max(10, tonumber(cfg.speed) or (Hub.farm and Hub.farm.tweenSpeed) or 80)
			local mode = cfg.mode or "Normal"

			if mode == "Flat" then
				local startP = hrp.Position
				local cruiseY = math.max(startP.Y, targetPos.Y) + (cfg.flatHeight or 60)
				local upPos = Vector3.new(startP.X, cruiseY, startP.Z)
				local overPos = Vector3.new(targetPos.X, cruiseY, targetPos.Z)
				if not tweenLeg(hrp, upPos, spd, stopFn) then return false end
				if stopFn and stopFn() then return false end
				if not tweenLeg(hrp, overPos, spd, stopFn) then return false end
				if stopFn and stopFn() then return false end
				return tweenLeg(hrp, targetPos, spd, stopFn)
			elseif mode == "Raycast" or mode == "Walk" then
				-- Smart indoor-aware Raycast navigation:
				-- Narrow doorway clearance, 16-ray open-exit finder for tight buildings,
				-- cell visit-count anti-oscillation, ceiling-aware climb (never rams roof),
				-- and PathfindingService navmesh with tight AgentRadius for doors/stairs.
				local RunSvc = game:GetService("RunService")
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Exclude
				rp.RespectCanCollide = true
				local ch = player.Character
				rp.FilterDescendantsInstances = ch and { ch } or {}

				local WALL_PAD = 1.5
				local minFloorY = math.min(hrp.Position.Y, targetPos.Y) - 4.0
				local deadEnds = {}
				local visitCount = {}
				local sideBias = 1
				local steerLockUntil = 0

				local function cellKey(p)
					return tostring(math.floor(p.X / 5)) .. "," .. tostring(math.floor(p.Y / 5)) .. "," .. tostring(math.floor(p.Z / 5))
				end

				local function sweepBody(origin, delta)
					local mag = delta.Magnitude
					if mag < 0.05 then return nil end
					local dir = delta / mag
					local side = dir:Cross(Vector3.yAxis)
					if side.Magnitude < 0.1 then side = Vector3.xAxis else side = side.Unit end
					local upVec = side:Cross(dir)
					if upVec.Magnitude > 0.1 then upVec = upVec.Unit else upVec = Vector3.yAxis end

					-- Tighter offsets so narrow building doors and hallways stay passable
					local offsets = {
						Vector3.zero,
						side * 1.15,
						-side * 1.15,
						upVec * 1.1,
						-upVec * 0.9,
					}
					local bestHit, bestDist = nil, math.huge
					for _, o in ipairs(offsets) do
						local h = workspace:Raycast(origin + o, delta, rp)
						if h and h.Distance < bestDist then
							bestHit = h
							bestDist = h.Distance
						end
					end
					return bestHit
				end

				local function isSegmentClear(a, b)
					return sweepBody(a, b - a) == nil
				end

				local function hasCeilingAbove(p, dist)
					return workspace:Raycast(p, Vector3.new(0, dist or 10, 0), rp) ~= nil
				end

				local function computeNavPath(fromP)
					local ok, wps = pcall(function()
						local pfs = game:GetService("PathfindingService")
						local path = pfs:CreatePath({
							AgentRadius = 2.0,
							AgentHeight = 5.0,
							AgentCanJump = true,
							WaypointSpacing = 6,
						})
						path:ComputeAsync(fromP, targetPos)
						if path.Status == Enum.PathStatus.Success then
							return path:GetWaypoints()
						end
						return nil
					end)
					if not (ok and wps and #wps >= 2) then return nil end
					local list = {}
					for i = 2, #wps do
						local pt = wps[i].Position + Vector3.new(0, 2.8, 0)
						if pt.Y >= minFloorY - 6 then
							table.insert(list, pt)
						else
							return nil
						end
					end
					return (#list > 0) and list or nil
				end

				-- 16-ray radial exit finder: locates real doors, windows, and hallways out of narrow buildings
				local function findOpenExit(fromP)
					local bestScore, bestExit, bestOut = -math.huge, nil, nil
					local toTargetFlat = Vector3.new(targetPos.X - fromP.X, 0, targetPos.Z - fromP.Z)
					local tDir = (toTargetFlat.Magnitude > 0.2) and toTargetFlat.Unit or Vector3.xAxis
					local rayCount = 16
					for i = 0, rayCount - 1 do
						local ang = (i / rayCount) * math.pi * 2
						local d = Vector3.new(math.cos(ang), 0, math.sin(ang))
						local h = workspace:Raycast(fromP, d * 42, rp)
						local freeDist = h and (h.Distance - 1.6) or 42
						if freeDist >= 4.5 then
							local stepD = math.min(freeDist, 24)
							local cand = fromP + d * stepD
							if isSegmentClear(fromP, cand) then
								local k = cellKey(cand)
								local visits = visitCount[k] or 0
								local deadPen = deadEnds[k] and 120 or 0
								-- Huge bonus for reaching open sky (outdoors exit)
								local isOutdoor = not hasCeilingAbove(cand, 32)
								local clearToTarget = isSegmentClear(cand, targetPos)
								-- Also check perpendicular clearance at candidate (wider corridor = better exit)
								local perp = Vector3.new(-d.Z, 0, d.X)
								local hl = workspace:Raycast(cand, perp * 12, rp)
								local hr = workspace:Raycast(cand, -perp * 12, rp)
								local widthBonus = ((hl and hl.Distance or 12) + (hr and hr.Distance or 12)) * 0.8
								local alignBonus = d:Dot(tDir) * 6
								local score = freeDist * 1.4
									+ widthBonus
									+ alignBonus
									+ (isOutdoor and 55 or 0)
									+ (clearToTarget and 90 or 0)
									- visits * 18
									- deadPen
								if score > bestScore then
									bestScore = score
									bestExit = cand
									bestOut = isOutdoor
								end
							end
						end
					end
					return bestExit, bestOut
				end

				local function findUpwardExit(fromP)
					local rise = math.clamp(targetPos.Y - fromP.Y + 4, 10, 48)
					local diff = targetPos - fromP
					local flat = Vector3.new(diff.X, 0, diff.Z)
					local fwd = (flat.Magnitude > 0.2) and flat.Unit or Vector3.xAxis
					local right = fwd:Cross(Vector3.yAxis)
					if right.Magnitude < 0.1 then right = Vector3.xAxis else right = right.Unit end
					local dirs = {
						fwd, right, -right,
						(fwd + right).Unit, (fwd - right).Unit,
						-fwd, (-fwd + right).Unit, (-fwd - right).Unit,
					}
					local bestScore, bestExit, bestTop = math.huge, nil, nil
					for _, dist in ipairs({ 8, 16, 28, 38 }) do
						for _, d in ipairs(dirs) do
							local cand = fromP + d * dist
							if not deadEnds[cellKey(cand)] and isSegmentClear(fromP, cand) then
								local top = cand + Vector3.new(0, rise, 0)
								if isSegmentClear(cand, top) then
									local sc = (top - targetPos).Magnitude + dist * 0.5
									if sc < bestScore then
										bestScore = sc
										bestExit = cand
										bestTop = top
									end
								end
							end
						end
						if bestExit then break end
					end
					return bestExit, bestTop
				end

				local function pickSteerPoint(fromP)
					local diff = targetPos - fromP
					local wantUp = (targetPos.Y > fromP.Y + 4)
					local underRoof = hasCeilingAbove(fromP, 9)
					-- If target is above and there is open sky overhead, climb smoothly
					if wantUp then
						if not underRoof then
							local upGoal = fromP + Vector3.new(0, math.min(targetPos.Y - fromP.Y + 1, 24), 0)
							if isSegmentClear(fromP, upGoal) then
								return upGoal, nil
							end
						else
							local ex, top = findUpwardExit(fromP)
							if ex and top then return ex, top end
						end
					end

					-- Prefer finding a real open exit (handles doorways, windows, hallways, behind walls)
					local openEx, isOut = findOpenExit(fromP)
					if openEx and (underRoof or isOut) then
						return openEx, nil
					end

					local flat = Vector3.new(diff.X, 0, diff.Z)
					local fwd = (flat.Magnitude > 0.2) and flat.Unit or diff.Unit
					local right = fwd:Cross(Vector3.yAxis)
					if right.Magnitude < 0.1 then right = Vector3.xAxis else right = right.Unit end
					local rxList = { -6, 6, -12, 12, -18, 18, -26, 26 }
					local ryList = (wantUp and not underRoof) and { 0, 6, 12, 18 } or { 0, 4 }
					local bestScore, bestPt, bestRx = math.huge, nil, 0
					for _, ry in ipairs(ryList) do
						for _, rx in ipairs(rxList) do
							local entry = fromP + right * rx + Vector3.new(0, ry, 0)
							if isSegmentClear(fromP, entry) then
								local fwdProbe = entry + fwd * math.min(diff.Magnitude, 18)
								local fHit = sweepBody(entry, fwdProbe - entry)
								local goalP = fHit and (fHit.Position - fwd * WALL_PAD) or fwdProbe
								local k = cellKey(entry)
								local deadPen = (deadEnds[k] or deadEnds[cellKey(goalP)]) and 999 or 0
								local visPen = (visitCount[k] or 0) * 14
								local vertCost = wantUp and (-ry * 0.5) or (math.abs(ry) * 1.5)
								local score = (goalP - targetPos).Magnitude + vertCost + ((rx * sideBias < 0) and 4 or 0) + (fHit and 0 or -8) + deadPen + visPen
								if score < bestScore then
									bestScore = score
									bestPt = entry
									bestRx = rx
								end
							end
						end
					end
					if bestPt and bestScore < 900 then
						if bestRx ~= 0 then sideBias = (bestRx > 0) and 1 or -1 end
						return bestPt, nil
					end
					return openEx, nil
				end

				if Hub.tweenCfg.activeTween then
					pcall(function() Hub.tweenCfg.activeTween:Cancel() end)
					Hub.tweenCfg.activeTween = nil
				end

				local myCancelTok = Hub.tweenCancelToken or 0
				local route = isSegmentClear(hrp.Position, targetPos) and { targetPos } or (computeNavPath(hrp.Position) or { targetPos })
				local wpIdx = 1
				local frameCount = 0
				local stallTimer = 0
				local stallAnchor = hrp.Position
				local rerouteCount = 0
				local startTick = os.clock()
				local maxDuration = math.clamp((targetPos - hrp.Position).Magnitude / math.max(10, spd) * 4.5 + 6, 6, 40)

				while not Hub.unloaded do
					if (Hub.tweenCancelToken or 0) ~= myCancelTok or (stopFn and stopFn()) then return false end
					if not hrp or not hrp.Parent then return false end
					local nowT = os.clock()
					if nowT - startTick > maxDuration then return false end

					local curPos = hrp.Position
					local curKey = cellKey(curPos)
					if frameCount % 10 == 0 then
						visitCount[curKey] = (visitCount[curKey] or 0) + 1
					end

					if (targetPos - curPos).Magnitude <= 3.0 then
						if isSegmentClear(curPos, targetPos) then
							hrp.CFrame = CFrame.new(targetPos)
							hrp.AssemblyLinearVelocity = Vector3.zero
						end
						return true
					end

					local dt = math.min(RunSvc.Heartbeat:Wait(), 0.05)
					frameCount += 1

					-- Every 6 frames, cut directly to target if a clear line opened up
					if frameCount % 6 == 0 and wpIdx < #route and isSegmentClear(curPos, targetPos) then
						route = { targetPos }
						wpIdx = 1
					end

					local goal = route[wpIdx] or targetPos
					local toGoal = goal - curPos
					local distGoal = toGoal.Magnitude
					if distGoal <= 4.0 and wpIdx < #route then
						wpIdx += 1
						goal = route[wpIdx]
						toGoal = goal - curPos
						distGoal = toGoal.Magnitude
					end

					if distGoal > 0.2 then
						local dir = toGoal / distGoal
						local stepDist = math.min(distGoal, spd * dt)
						local hit = sweepBody(curPos, dir * (stepDist + WALL_PAD))
						if not hit then
							local nextPos = curPos + dir * stepDist
							if nextPos.Y < minFloorY then nextPos = Vector3.new(nextPos.X, minFloorY, nextPos.Z) end
							hrp.CFrame = CFrame.new(nextPos)
							hrp.AssemblyLinearVelocity = Vector3.zero
						else
							-- Slide smoothly along wall tangent; pick the more open horizontal side instead of jittering
							local n = hit.Normal
							local proj = dir:Dot(n)
							local tangent = dir - n * proj
							if tangent.Magnitude > 0.08 then
								tangent = tangent.Unit
								if tangent.Y < 0 and curPos.Y <= minFloorY + 2 then
									local flatT = Vector3.new(tangent.X, 0, tangent.Z)
									if flatT.Magnitude > 0.08 then tangent = flatT.Unit end
								end
							end
							local sHit = (tangent.Magnitude > 0.08) and sweepBody(curPos, tangent * (stepDist + WALL_PAD)) or true
							if not sHit then
								local sPos = curPos + tangent * stepDist
								if sPos.Y < minFloorY then sPos = Vector3.new(sPos.X, minFloorY, sPos.Z) end
								hrp.CFrame = CFrame.new(sPos)
								hrp.AssemblyLinearVelocity = Vector3.zero
							elseif nowT >= steerLockUntil then
								-- Corner hit: commit to an open doorway/corridor exit for 0.35s (stops corner jitter)
								deadEnds[cellKey(goal)] = true
								local flatN = Vector3.new(n.X, 0, n.Z)
								local wallLeft = (flatN.Magnitude > 0.1) and Vector3.new(-flatN.Z, 0, flatN.X).Unit or Vector3.xAxis
								local lRay = workspace:Raycast(curPos, wallLeft * 14, rp)
								local rRay = workspace:Raycast(curPos, -wallLeft * 14, rp)
								sideBias = ((lRay and lRay.Distance or 14) >= (rRay and rRay.Distance or 14)) and 1 or -1
								local alt, altTop = pickSteerPoint(curPos)
								if alt then
									route = altTop and { alt, altTop, targetPos } or { alt, targetPos }
									wpIdx = 1
									steerLockUntil = nowT + 0.35
								end
							end
						end
					end

					-- Stuck detector: if progress stalls < 2.2 studs in 0.4s, blacklist cell & escape out of building
					stallTimer += dt
					if stallTimer >= 0.40 then
						if (hrp.Position - stallAnchor).Magnitude < 2.2 then
							deadEnds[cellKey(hrp.Position)] = true
							visitCount[cellKey(hrp.Position)] = (visitCount[cellKey(hrp.Position)] or 0) + 3
							rerouteCount += 1
							local underRoof = hasCeilingAbove(hrp.Position, 10)
							local newNav = (rerouteCount <= 2) and computeNavPath(hrp.Position) or nil
							if newNav then
								route = newNav
								wpIdx = 1
								steerLockUntil = nowT + 0.35
							elseif underRoof then
								-- Never fly straight into ceiling when indoors: find actual doorway/corridor exit first
								local exPt = findOpenExit(hrp.Position)
								if exPt then
									route = { exPt, targetPos }
									wpIdx = 1
									steerLockUntil = nowT + 0.45
								else
									local uEx, uTop = findUpwardExit(hrp.Position)
									if uEx and uTop then
										route = { uEx, uTop, targetPos }
										wpIdx = 1
										steerLockUntil = nowT + 0.45
									end
								end
							else
								-- Outdoors under open sky: safe high-arc over obstacle
								local arcY = math.max(hrp.Position.Y, targetPos.Y) + 38
								local upPt = Vector3.new(hrp.Position.X, arcY, hrp.Position.Z)
								local overPt = Vector3.new(targetPos.X, arcY, targetPos.Z)
								route = { upPt, overPt, targetPos }
								wpIdx = 1
								minFloorY = math.min(minFloorY, targetPos.Y - 4)
							end
							if rerouteCount >= 12 then
								return false
							end
						else
							rerouteCount = 0
						end
						stallAnchor = hrp.Position
						stallTimer = 0
					end
				end
				return false
			else
				return tweenLeg(hrp, targetPos, spd, stopFn)
			end
		end

		Hub.ui.tweenAllBtn = mkBtn(eS, "TweenAllFeatures", 0, 136, ew, 22, T.btnSkyDeep, T.textInk, "Tween All Features: OFF", 8.5)
		Hub.ui.tweenAllBtn.MouseButton1Click:Connect(function()
			Hub.tweenAllFeatures = not (Hub.tweenAllFeatures == true)
			if Hub.saveUiSelections then Hub.saveUiSelections() end
			if Hub.refreshUi then
				Hub.refreshUi()
			else
				Hub.ui.tweenAllBtn.Text = Hub.tweenAllFeatures and "Tween All Features: ON" or "Tween All Features: OFF"
			end
		end)

		Hub.mkSectionHdr(eS, "EXTRA TOGGLES", 164)
		Hub.ui.antiSitBtn = mkBtn(eS, "AntiSit", 0, 181, ew, 22, T.btnSky, T.textInk, "Anti Sit", 9)
		Hub.ui.spinBtn = mkBtn(eS, "SpinDodge", 0, 207, ew, 22, T.btnSky, T.textInk, "Spin Dodge", 9)
		Hub.ui.coreGuiBtn = mkBtn(eS, "CoreGuiOn", 0, 233, ew, 21, T.btnIce, T.textInk, "Show CoreGUI", 8.5)
	end)()

	-- Dedicated FOV & Camera View Tab (1st / 3rd Person + Zoom + Rotate + Lock FOV)
	do
		local fS = Instance.new("ScrollingFrame")
		fS.Name, fS.Position, fS.Size, fS.BackgroundTransparency, fS.BorderSizePixel, fS.ZIndex, fS.Visible, fS.Parent =
			"FOVPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
		fS.ScrollingDirection, fS.ScrollBarThickness, fS.ScrollBarImageColor3, fS.ScrollBarImageTransparency, fS.CanvasSize, fS.ElasticBehavior =
			Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 208), Enum.ElasticBehavior.WhenScrollable
		pages.FOV = fS
		attachScrollHint(fS)

		local fw = iw - 12
		local fw3 = math.floor((fw - 6) / 3)
		local function rowLbl(y, txt, w)
			local l = Instance.new("TextLabel")
			l.Position, l.Size, l.BackgroundTransparency, l.TextColor3, l.Font, l.TextSize, l.TextXAlignment, l.Text, l.ZIndex, l.Parent =
				UDim2.fromOffset(2, y), UDim2.fromOffset(w or 34, 21), 1, T.textSub, Enum.Font.GothamBold, 8.5, Enum.TextXAlignment.Left, txt, 7, fS
			return l
		end

		-- Row 1: FOV Slider/Stepper
		rowLbl(0, "FOV", 30)
		Hub.ui.fovMinBtn = mkBtn(fS, "FovMin", 30, 0, 26, 21, T.btnSky, T.textInk, "-", 11)
		Hub.ui.fovBox = mkBox(fS, "FovBox", 59, 0, fw - 134, 21, Hub.fovVal, 9.5)
		Hub.ui.fovMaxBtn = mkBtn(fS, "FovMax", fw - 72, 0, 26, 21, T.btnSkyDeep, T.textInk, "+", 11)
		Hub.ui.fovResetBtn = mkBtn(fS, "FovReset", fw - 43, 0, 43, 21, T.btnIce, T.textInk, "70", 8.5)

		-- Row 2: Camera View Mode (1st Person / 3rd Person / Default)
		Hub.ui.cam1stBtn = mkBtn(fS, "Cam1st", 0, 25, fw3, 22, T.btnSky, T.textInk, "1st Person", 8.5)
		Hub.ui.cam3rdBtn = mkBtn(fS, "Cam3rd", fw3 + 3, 25, fw3, 22, T.btnSky, T.textInk, "3rd Person", 8.5)
		Hub.ui.camResetBtn = mkBtn(fS, "CamReset", (fw3 + 3) * 2, 25, fw - (fw3 + 3) * 2, 22, T.btnIce, T.textInk, "Default", 8.5)

		-- Row 3: 3rd-Person Zoom Distance
		rowLbl(51, "Zoom", 34)
		Hub.ui.camZoomMinus = mkBtn(fS, "CamZoomMin", 34, 51, 26, 21, T.btnSky, T.textInk, "-", 11)
		Hub.ui.camZoomBox = mkBox(fS, "CamZoomBox", 63, 51, fw - 134, 21, Hub.camZoomDist, 9.5)
		Hub.ui.camZoomPlus = mkBtn(fS, "CamZoomPlus", fw - 68, 51, 26, 21, T.btnSkyDeep, T.textInk, "+", 11)
		Hub.ui.camZoomDef = mkBtn(fS, "CamZoomDef", fw - 39, 51, 39, 21, T.btnIce, T.textInk, "14m", 8.5)

		-- Row 4: 3rd-Person Rotate Camera Yaw
		rowLbl(76, "Rot", 34)
		local rw = math.floor((fw - 34 - 6) / 3)
		Hub.ui.camRotL = mkBtn(fS, "CamRotL", 34, 76, rw, 21, T.btnSky, T.textInk, "⟲ -30°", 8.5)
		Hub.ui.camRotC = mkBtn(fS, "CamRotC", 34 + rw + 3, 76, rw, 21, T.btnIce, T.textInk, "0°", 8.5)
		Hub.ui.camRotR = mkBtn(fS, "CamRotR", 34 + (rw + 3) * 2, 76, fw - 34 - (rw + 3) * 2, 21, T.btnSkyDeep, T.textInk, "⟳ +30°", 8.5)

		-- Row 5: Unlock Max Zoom (iOS Toggle)
		Hub.ui.zoomBtn = mkBtn(fS, "ZoomUnlock", 0, 101, fw, 22, T.btnIce, T.textInk, "Unlock Max Zoom", 9)

		-- Row 6: Lock FOV (iOS Toggle)
		Hub.ui.fovLockBtn = mkBtn(fS, "FovLock", 0, 127, fw, 22, T.btnSky, T.textInk, "Lock FOV", 9)
		-- Row 7: Face Camera (moved from Player tab)
		Hub.ui.camFaceBtn = mkBtn(fS, "CamFaceLock", 0, 153, fw, 22, T.btnSkyDeep, T.textInk, "Face Camera: OFF", 8.5)
		-- Row 8: Reset All Camera (FOV 70 + Zoom 14m + Rot 0°)
		Hub.ui.camResetAllBtn = mkBtn(fS, "CamResetAll", 0, 179, fw, 22, T.btnIce, T.textInk, "Reset All Camera (70° • 14m • 0°)", 8.5)
	end

	-- Target Tab (stick behind player: manual or Auto)
	do
		local tS = Instance.new("ScrollingFrame")
		tS.Name, tS.Position, tS.Size, tS.BackgroundTransparency, tS.BorderSizePixel, tS.ZIndex, tS.Visible, tS.Parent =
			"TargetPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
		tS.ScrollingDirection, tS.ScrollBarThickness, tS.ScrollBarImageColor3, tS.ScrollBarImageTransparency, tS.CanvasSize, tS.ElasticBehavior =
			Enum.ScrollingDirection.Y, 5, T.borderFocus, 0.06, UDim2.fromOffset(0, 136), Enum.ElasticBehavior.WhenScrollable
		pages.Target = tS
		attachScrollHint(tS)

		local cw2 = iw - 6
		local pickW = cw2 - 27
		Hub.ui.tgtPicker = mkBtn(tS, "TgtPicker", 0, 0, pickW, 22, T.pillBg, T.textInk, "Player: Auto", 9)
		Hub.ui.tgtPicker.TextTruncate = Enum.TextTruncate.AtEnd
		Hub.ui.tgtArrow = mkBtn(tS, "TgtArrow", pickW + 3, 0, 24, 22, T.btnSky, T.textInk, "▼", 9)
		Hub.ui.tgtNpcPicker = mkBtn(tS, "TgtNpcPicker", 0, 26, pickW, 22, T.pillBg, T.textInk, "NPC: Off", 9)
		Hub.ui.tgtNpcPicker.TextTruncate = Enum.TextTruncate.AtEnd
		Hub.ui.tgtNpcArrow = mkBtn(tS, "TgtNpcArrow", pickW + 3, 26, 24, 22, T.btnSkyDeep, T.textInk, "▼", 9)
		Hub.ui.tgtToggle = mkBtn(tS, "TgtToggle", 0, 52, cw2, 24, T.btnSky, T.textInk, "Target: OFF", 10)

		local half = math.floor((cw2 - 4) / 2)
		local function lbl(x, w, txt)
			local l = Instance.new("TextLabel")
			l.Name, l.Position, l.Size, l.BackgroundTransparency, l.TextColor3, l.Font, l.TextSize, l.Text, l.ZIndex, l.Parent =
				"TgtLbl" .. txt, UDim2.fromOffset(x, 80), UDim2.fromOffset(w, 22), 1, T.textSub, Enum.Font.GothamBold, 9, txt, 7, tS
			l.TextXAlignment = Enum.TextXAlignment.Left
		end
		lbl(2, 30, "Dist")
		Hub.ui.tgtDistBox = mkBox(tS, "TgtDist", 32, 80, half - 32, 22, Hub.tgt.dist, 10)
		lbl(half + 6, 38, "Height")
		Hub.ui.tgtHeightBox = mkBox(tS, "TgtHeight", half + 44, 80, cw2 - half - 44, 22, Hub.tgt.height, 10)

		Hub.ui.tgtAutoBtn = mkBtn(tS, "TgtAuto", 0, 106, half, 22, T.btnSky, T.textInk, "Auto: Random ▼", 9)
		Hub.ui.tgtMoveBtn = mkBtn(tS, "TgtMove", half + 4, 106, cw2 - half - 4, 22, T.btnIce, T.textInk, "Move: Teleport ▼", 9)
		Hub.ui.tgtStyleBtn = mkBtn(tS, "TgtStyle", 0, 132, half, 22, T.btnIce, T.textInk, "Style: Behind ▼", 9)
		Hub.ui.tgtSpamBtn = mkBtn(tS, "TgtSpam", half + 4, 132, cw2 - half - 4, 22, T.btnSky, T.textInk, "Spam TP: OFF", 9)

		-- Auto Click (turn ON -> hide GUI -> tap target point -> auto-clicks that spot)
		Hub.autoClickOn = false
		Hub.autoClickPos = nil
		Hub.autoClickWaiting = false
		Hub.autoClickDelayMs = 250

		local acMarker = Instance.new("Frame")
		acMarker.Name = "AutoClickMarker"
		acMarker.AnchorPoint = Vector2.new(0.5, 0.5)
		acMarker.Size = UDim2.fromOffset(18, 18)
		acMarker.BackgroundTransparency = 1
		acMarker.BorderSizePixel = 0
		acMarker.ZIndex = 30
		acMarker.Visible = false
		acMarker.Parent = gui
		round(acMarker, 99)
		stroke(acMarker, Color3.fromRGB(56, 189, 248), 2, 0.1)

		local acDot = Instance.new("Frame")
		acDot.AnchorPoint = Vector2.new(0.5, 0.5)
		acDot.Position = UDim2.fromScale(0.5, 0.5)
		acDot.Size = UDim2.fromOffset(4, 4)
		acDot.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
		acDot.BorderSizePixel = 0
		acDot.ZIndex = 31
		acDot.Parent = acMarker
		round(acDot, 99)

		local acToggleBtn = mkBtn(tS, "AutoClickTgl", 0, 160, cw2 - 54, 22, T.pillBg, T.textInk, "Auto Click: OFF", 8.5)
		local acResetBtn = mkBtn(tS, "AutoClickReset", cw2 - 50, 160, 50, 22, T.btnIce, T.textInk, "Set Pos", 8)
		Hub.ui.autoClickBtn = acToggleBtn

		local function updAcUi()
			if Hub.styleTgl then
				Hub.styleTgl(acToggleBtn, Hub.autoClickOn, Hub.autoClickWaiting and "Tap spot..." or "Auto Click: ON", "Auto Click: OFF", T.pillBg)
			end
			acMarker.Visible = Hub.autoClickOn and (Hub.autoClickPos ~= nil)
			if Hub.autoClickPos then
				acMarker.Position = UDim2.fromOffset(Hub.autoClickPos.X, Hub.autoClickPos.Y)
			end
		end

		local function isInsideGui(p)
			if mf.Visible then
				local ap, as = mf.AbsolutePosition, mf.AbsoluteSize
				if p.X >= ap.X and p.X <= ap.X + as.X and p.Y >= ap.Y and p.Y <= ap.Y + as.Y then return true end
			end
			local tp, ts = toggleBtn.AbsolutePosition, toggleBtn.AbsoluteSize
			if p.X >= tp.X and p.X <= tp.X + ts.X and p.Y >= tp.Y and p.Y <= tp.Y + ts.Y then return true end
			return false
		end

		acToggleBtn.MouseButton1Click:Connect(function()
			Hub.autoClickOn = not Hub.autoClickOn
			if Hub.autoClickOn and not Hub.autoClickPos then
				Hub.autoClickWaiting = true
			else
				Hub.autoClickWaiting = false
			end
			updAcUi()
		end)
		acResetBtn.MouseButton1Click:Connect(function()
			Hub.autoClickPos = nil
			Hub.autoClickOn = true
			Hub.autoClickWaiting = true
			updAcUi()
		end)

		Hub.track(UIS.InputBegan:Connect(function(inp, gpe)
			if not (Hub.autoClickOn and Hub.autoClickWaiting) then return end
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				local pos = inp.Position
				if isInsideGui(pos) then return end
				Hub.autoClickPos = Vector2.new(math.floor(pos.X), math.floor(pos.Y))
				Hub.autoClickWaiting = false
				updAcUi()
			end
		end))

		local acAcc = 0
		local vimAc = nil
		pcall(function() vimAc = game:GetService("VirtualInputManager") end)
		Hub.track(RunService.Heartbeat:Connect(function(dt)
			if not (Hub.autoClickOn and Hub.autoClickPos and not Hub.autoClickWaiting) then return end
			acAcc += dt * 1000
			if acAcc >= Hub.autoClickDelayMs then
				acAcc = 0
				if vimAc then
					pcall(function()
						local ax, ay = Hub.autoClickPos.X, Hub.autoClickPos.Y
						if ax <= 6 and ay <= 6 then
							local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
							ax, ay = math.floor(vp.X * 0.5), math.floor(vp.Y * 0.5)
						end
						vimAc:SendMouseButtonEvent(ax, ay, 0, true, game, 0)
						task.delay(0.02, function()
							pcall(function() vimAc:SendMouseButtonEvent(ax, ay, 0, false, game, 0) end)
						end)
					end)
				end
			end
		end))

		-- Auto Skill (default Z, X, C, V, F + more selectable letters & numbers)
		Hub.autoSkillOn = false
		Hub.autoSkillDelayMs = 600
		Hub.autoSkillSel = { Z = true, X = true, C = true, V = true, F = true }
		local skillOrder = { "M1","Z","X","C","V","F","1","2","3","4","5","6","7","8","9","0","Q","E","R","T","G","H","Y","B","N","M" }
		local skillKC = {
			Z = Enum.KeyCode.Z, X = Enum.KeyCode.X, C = Enum.KeyCode.C, V = Enum.KeyCode.V, F = Enum.KeyCode.F,
			["1"] = Enum.KeyCode.One, ["2"] = Enum.KeyCode.Two, ["3"] = Enum.KeyCode.Three, ["4"] = Enum.KeyCode.Four, ["5"] = Enum.KeyCode.Five,
			["6"] = Enum.KeyCode.Six, ["7"] = Enum.KeyCode.Seven, ["8"] = Enum.KeyCode.Eight, ["9"] = Enum.KeyCode.Nine, ["0"] = Enum.KeyCode.Zero,
			Q = Enum.KeyCode.Q, E = Enum.KeyCode.E, R = Enum.KeyCode.R, T = Enum.KeyCode.T, G = Enum.KeyCode.G,
			H = Enum.KeyCode.H, Y = Enum.KeyCode.Y, B = Enum.KeyCode.B, N = Enum.KeyCode.N, M = Enum.KeyCode.M,
		}

		local function getSkillSummary()
			local picked = {}
			for _, k in ipairs(skillOrder) do
				if Hub.autoSkillSel[k] then table.insert(picked, k) end
			end
			if #picked == 0 then return "None" end
			local s = table.concat(picked, ",")
			return (#s > 18) and (string.sub(s, 1, 16) .. "..") or s
		end

		local skToggleBtn = mkBtn(tS, "AutoSkillTgl", 0, 186, cw2, 22, T.pillBg, T.textInk, "Auto Skill: OFF", 8.5)
		local skDropBtn = mkBtn(tS, "AutoSkillDrop", 0, 212, cw2, 21, T.btnSky, T.textInk, "Skills: Z,X,C,V,F ▼", 8.5)
		skDropBtn.TextTruncate = Enum.TextTruncate.AtEnd
		Hub.ui.autoSkillBtn = skToggleBtn

		-- Floating multi-select Skill picker menu on `mf`
		local skMenu = Instance.new("ScrollingFrame")
		skMenu.Name = "AutoSkillMenu"
		skMenu.Position = UDim2.fromOffset(cx, by + bh + 3)
		skMenu.Size = UDim2.fromOffset(iw, 94)
		skMenu.BackgroundColor3 = T.panelBg
		skMenu.BorderSizePixel = 0
		skMenu.ScrollingDirection = Enum.ScrollingDirection.Y
		skMenu.ScrollBarThickness = 4
		skMenu.ScrollBarImageColor3 = T.borderFocus
		skMenu.CanvasSize = UDim2.fromOffset(0, 150)
		skMenu.ZIndex = 24
		skMenu.Visible = false
		skMenu.Parent = mf
		round(skMenu, 8)
		stroke(skMenu, T.borderFocus, 1.2, 0.1)

		local skPad = Instance.new("UIPadding", skMenu)
		skPad.PaddingLeft, skPad.PaddingRight, skPad.PaddingTop, skPad.PaddingBottom =
			UDim.new(0, 4), UDim.new(0, 6), UDim.new(0, 4), UDim.new(0, 4)
		local skGrid = Instance.new("UIGridLayout", skMenu)
		skGrid.CellSize = UDim2.fromOffset(48, 20)
		skGrid.CellPadding = UDim2.fromOffset(4, 4)
		skGrid.SortOrder = Enum.SortOrder.LayoutOrder

		local skBtns = {}
		local function refreshSkillUi()
			if Hub.styleTgl then
				Hub.styleTgl(skToggleBtn, Hub.autoSkillOn, "Auto Skill: ON", "Auto Skill: OFF", T.pillBg)
			end
			skDropBtn.Text = "Skills: " .. getSkillSummary() .. (skMenu.Visible and " ▲" or " ▼")
			local d = Hub.darkTheme
			skMenu.BackgroundColor3 = d and Color3.fromRGB(22, 31, 48) or T.panelBg
			for k, b in pairs(skBtns) do
				local on = Hub.autoSkillSel[k] == true
				b.BackgroundColor3 = on and T.btnActive or (d and Color3.fromRGB(36, 49, 72) or T.pillBg)
				b.TextColor3 = on and T.textLight or (d and Color3.fromRGB(235, 243, 255) or T.textInk)
			end
		end

		for i, k in ipairs(skillOrder) do
			local b = Instance.new("TextButton")
			b.Name = "Sk_" .. k
			b.LayoutOrder = i
			b.Text = k
			b.Font = Enum.Font.GothamBold
			b.TextSize = 8.5
			b.BorderSizePixel = 0
			b.ZIndex = 25
			b.Parent = skMenu
			round(b, 5)
			skBtns[k] = b
			b.MouseButton1Click:Connect(function()
				Hub.autoSkillSel[k] = not Hub.autoSkillSel[k]
				refreshSkillUi()
			end)
		end

		skToggleBtn.MouseButton1Click:Connect(function()
			Hub.autoSkillOn = not Hub.autoSkillOn
			refreshSkillUi()
		end)
		skDropBtn.MouseButton1Click:Connect(function()
			skMenu.Visible = not skMenu.Visible
			refreshSkillUi()
		end)
		tS:GetPropertyChangedSignal("Visible"):Connect(function()
			if not tS.Visible then
				skMenu.Visible = false
				refreshSkillUi()
			end
		end)
		table.insert(scrollThemeUpdaters, function()
			refreshSkillUi()
			updAcUi()
		end)

		local skIdx = 0
		local skAcc = 0
		Hub.track(RunService.Heartbeat:Connect(function(dt)
			if not Hub.autoSkillOn or not vimAc then return end
			skAcc += dt * 1000
			if skAcc >= Hub.autoSkillDelayMs then
				skAcc = 0
				local active = {}
				for _, k in ipairs(skillOrder) do
					if Hub.autoSkillSel[k] and (k == "M1" or skillKC[k]) then table.insert(active, k) end
				end
				if #active > 0 then
					skIdx = (skIdx % #active) + 1
					local keyName = active[skIdx]
					if keyName == "M1" then
						pcall(function()
							local uis = game:GetService("UserInputService")
							local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
							local px, py = math.floor(vp.X * 0.5), math.floor(vp.Y * 0.5)
							if not uis.TouchEnabled then
								local pos = uis:GetMouseLocation()
								if pos.X > 10 and pos.Y > 10 then px, py = pos.X, pos.Y end
							end
							vimAc:SendMouseButtonEvent(px, py, 0, true, game, 0)
							task.delay(0.04, function()
								pcall(function() vimAc:SendMouseButtonEvent(px, py, 0, false, game, 0) end)
							end)
						end)
					else
						local kc = skillKC[keyName]
						pcall(function()
							vimAc:SendKeyEvent(true, kc, false, game)
							task.delay(0.04, function()
								pcall(function() vimAc:SendKeyEvent(false, kc, false, game) end)
							end)
						end)
					end
				end
			end
		end))

		tS.CanvasSize = UDim2.fromOffset(0, 240)
		if scrollHints[tS] then scrollHints[tS]() end
	end

	-- Shader Tab (Peak Chill Shader & Weather Suite)
	do
		local sS = Instance.new("ScrollingFrame")
		sS.Name, sS.Position, sS.Size, sS.BackgroundTransparency, sS.BorderSizePixel, sS.ZIndex, sS.Visible, sS.Parent =
			"ShaderPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
		sS.ScrollingDirection, sS.ScrollBarThickness, sS.ScrollBarImageColor3, sS.ScrollBarImageTransparency, sS.CanvasSize, sS.ElasticBehavior =
			Enum.ScrollingDirection.Y, 5, T.borderFocus, 0.06, UDim2.fromOffset(0, 498), Enum.ElasticBehavior.WhenScrollable
		pages.Shader = sS
		attachScrollHint(sS)

		local U = Hub.ui
		local cw3 = iw - 6
		local half3 = math.floor((cw3 - 4) / 2)
		local third = math.floor((cw3 - 8) / 3)

		local function lbl3(x, y, w, txt)
			local l = Instance.new("TextLabel")
			l.Name, l.Position, l.Size, l.BackgroundTransparency, l.TextColor3, l.Font, l.TextSize, l.Text, l.ZIndex, l.Parent =
				"ShLbl" .. txt, UDim2.fromOffset(x, y), UDim2.fromOffset(w, 22), 1, T.textSub, Enum.Font.GothamBold, 9, txt, 7, sS
			l.TextXAlignment = Enum.TextXAlignment.Left
		end

		U.shMaster = mkBtn(sS, "ShMaster", 0, 0, cw3, 24, T.btnSky, T.textInk, "Shader: OFF", 10)
		U.shLight = mkBtn(sS, "ShLight", 0, 26, half3, 22, T.btnIce, T.textInk, "Light FX: OFF", 9)
		U.shFlow = mkBtn(sS, "ShFlow", half3 + 4, 26, cw3 - half3 - 4, 22, T.btnIce, T.textInk, "Time Flow: OFF", 9)
		lbl3(2, 52, 28, "Hour")
		U.shTimeBox = mkBox(sS, "ShTime", 30, 52, half3 - 62, 22, "15:50", 9.5)
		U.shTimeBox.PlaceholderText = "0-24"
		U.shTimeSet = mkBtn(sS, "ShTimeSet", half3 - 30, 52, 30, 22, T.btnActive, T.textLight, "Set", 8.5)
		U.shPerf = mkBtn(sS, "ShPerf", half3 + 4, 52, cw3 - half3 - 4, 22, T.btnIce, T.textInk, "Performance: OFF", 8.5)

		U.shChips = {}
		local chipW = math.floor((cw3 - 16) / 5)
		for i, c in ipairs({ {"06:30", 6.5}, {"12:30", 12.5}, {"15:50", 15.8333}, {"17:30", 17.5}, {"02:00", 2.0} }) do
			U.shChips[i] = mkBtn(sS, "ShChip" .. i, (i - 1) * (chipW + 4), 78, chipW, 20, T.btnIce, T.textInk, c[1], 8.5)
			U.shChips[i]:SetAttribute("Hour", c[2])
		end

		U.shPresets = {}
		local preW = math.floor((cw3 - 12) / 4)
		for i, p in ipairs({ {"Peak RTX", "Peak"}, {"Golden", "Golden"}, {"Toxic", "Toxic"}, {"Null 4K", "Null"} }) do
			U.shPresets[i] = mkBtn(sS, "ShPre" .. i, (i - 1) * (preW + 4), 104, preW, 22, (i == 1) and T.btnActive or T.btnSky, (i == 1) and T.textLight or T.textInk, p[1], 8)
			U.shPresets[i]:SetAttribute("Key", p[2])
		end

		U.shWeather = {}
		for i, name in ipairs({ "Rain", "Snow", "Cherry", "Wind", "Storm", "Heliopolis", "Nullscapes", "Moon" }) do
			local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
			U.shWeather[name] = mkBtn(sS, "ShW" .. name, col * (third + 4), 130 + row * 26, third, 22, T.btnSky, T.textInk, Hub.shWeatherLabel[name], 8.5)
		end
		U.shClearW = mkBtn(sS, "ShClearW", (third + 4) * 2, 182, cw3 - (third + 4) * 2, 22, T.btnIce, T.textInk, "Clear Weather", 8)

		U.shColor = mkBtn(sS, "ShColor", 0, 208, half3, 22, T.btnSky, T.textInk, "Color: OFF", 9)
		U.shRgb = mkBtn(sS, "ShRgb", half3 + 4, 208, cw3 - half3 - 4, 22, T.btnIce, T.textInk, "RGB Cycle: OFF", 9)
		U.shSwatch = Instance.new("Frame")
		U.shSwatch.Name, U.shSwatch.Position, U.shSwatch.Size, U.shSwatch.BackgroundColor3, U.shSwatch.BorderSizePixel, U.shSwatch.ZIndex, U.shSwatch.Parent =
			"ShSwatch", UDim2.fromOffset(0, 234), UDim2.fromOffset(22, 22), Color3.fromRGB(115, 245, 255), 0, 7, sS
		round(U.shSwatch, 6)
		U.shHexBox = mkBox(sS, "ShHex", 26, 234, cw3 - 26, 22, "#73F5FF", 10)

		U.shPalette = {}
		local palW = math.floor((cw3 - 28) / 8)
		for i, col in ipairs({
			Color3.fromRGB(115, 245, 255), Color3.fromRGB(168, 118, 255), Color3.fromRGB(255, 122, 198), Color3.fromRGB(255, 206, 128),
			Color3.fromRGB(130, 245, 155), Color3.fromRGB(255, 130, 120), Color3.fromRGB(120, 165, 255), Color3.fromRGB(245, 248, 255),
		}) do
			local pb = mkBtn(sS, "ShPal" .. i, (i - 1) * (palW + 4), 260, palW, 20, col, col, "", 8)
			pb:SetAttribute("Idx", i)
			U.shPalette[i] = { btn = pb, color = col }
		end

		U.shCBeam = mkBtn(sS, "ShCBeam", 0, 286, third, 22, T.btnIce, T.textInk, "Beams", 8.5)
		U.shCMote = mkBtn(sS, "ShCMote", third + 4, 286, third, 22, T.btnIce, T.textInk, "Particles", 8.5)
		U.shCAtmo = mkBtn(sS, "ShCAtmo", (third + 4) * 2, 286, cw3 - (third + 4) * 2, 22, T.btnIce, T.textInk, "Atmosphere", 8.5)

		-- Fine-tuning parameters (gear)
		U.shGear = {}
		Hub.shGearDefs = {
			{ "Bright", "BrightnessScale", 1.0 }, { "Expo", "ExposureOffset", 0.0 }, { "Sat", "SaturationOffset", 0.0 }, { "Cont", "ContrastOffset", 0.0 },
			{ "NBlur", "NightBlurScale", 1.0 }, { "WBlur", "WeatherBlurScale", 1.0 }, { "PRate", "ParticleRateScale", 1.0 }, { "PSize", "ParticleSizeScale", 1.0 },
			{ "Beam", "BeamStrengthScale", 1.0 }, { "SRay", "SunRaysScale", 1.0 }, { "Flow", "Flow", 0.08 },
		}
		for i, g in ipairs(Hub.shGearDefs) do
			local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
			local x0, y0 = col * (half3 + 4), 312 + row * 26
			lbl3(x0 + 2, y0, 40, g[1])
			U.shGear[g[2]] = mkBox(sS, "ShG" .. g[1], x0 + 42, y0, half3 - 42, 22, string.format("%.2f", g[3]), 9.5)
		end
		U.shResetGear = mkBtn(sS, "ShResetGear", 0, 468, cw3, 22, T.btnIce, T.textInk, "Reset Settings", 9)
	end

	do
	-- Keyboard Tab (minimal: ONLY 1 iOS toggle switch to open/close floating Keyboard GUI)
	Hub.keyboardGuiOn = false
	Hub.keyboardMin = false
	pages.Key = mkPage("KeyPage")
	Hub.ui.kbToggleBtn = mkBtn(pages.Key, "KeyboardToggle", 0, 22, iw, 26, T.pillBg, T.textInk, "Virtual Keyboard: OFF", 9.5)

	-- Floating Virtual Keyboard GUI (separate draggable frame + its own mini toggle pill)
	local kbPill = Instance.new("TextButton")
	kbPill.Name = "KeyboardTogglePill"
	kbPill.Size = UDim2.fromOffset(62, 26)
	kbPill.Position = UDim2.new(0, 12, 0.45, 0)
	kbPill.BackgroundColor3 = T.panelBg
	kbPill.TextColor3 = T.textInk
	kbPill.Font = Enum.Font.GothamBold
	kbPill.TextSize = 9.5
	kbPill.Text = "⌨ Keys"
	kbPill.AutoButtonColor = false
	kbPill.BorderSizePixel = 0
	kbPill.ZIndex = 20
	kbPill.Visible = false
	kbPill.Parent = gui
	round(kbPill, 10)
	stroke(kbPill, T.borderFocus, 1.2, 0.1)

	local kbFrame = Instance.new("Frame")
	kbFrame.Name = "VirtualKeyboardGui"
	kbFrame.AnchorPoint = Vector2.new(0.5, 1)
	kbFrame.Position = UDim2.new(0.5, 0, 1, -18)
	kbFrame.Size = UDim2.fromOffset(508, 174)
	kbFrame.BackgroundColor3 = T.panelBg
	kbFrame.BackgroundTransparency = 0.04
	kbFrame.BorderSizePixel = 0
	kbFrame.ZIndex = 22
	kbFrame.Visible = false
	kbFrame.Parent = gui
	round(kbFrame, 12)
	stroke(kbFrame, T.borderFocus, 1.3, 0.25)

	local kbHdr = Instance.new("Frame")
	kbHdr.Name = "KbHeader"
	kbHdr.Position = UDim2.fromOffset(6, 5)
	kbHdr.Size = UDim2.new(1, -12, 0, 20)
	kbHdr.BackgroundColor3 = T.headerBg
	kbHdr.BorderSizePixel = 0
	kbHdr.ZIndex = 23
	kbHdr.Parent = kbFrame
	round(kbHdr, 7)

	local kbScaleObj = Instance.new("UIScale")
	kbScaleObj.Scale = 1
	kbScaleObj.Parent = kbFrame
	local kbScaleVal = 1
	local kbScaling = false

	local kbTitle = Instance.new("TextLabel")
	kbTitle.Position = UDim2.fromOffset(8, 0)
	kbTitle.Size = UDim2.fromOffset(90, 20)
	kbTitle.BackgroundTransparency = 1
	kbTitle.Font = Enum.Font.GothamBold
	kbTitle.TextSize = 9.5
	kbTitle.TextXAlignment = Enum.TextXAlignment.Left
	kbTitle.TextColor3 = T.textInk
	kbTitle.Text = "Keyboard"
	kbTitle.ZIndex = 24
	kbTitle.Parent = kbHdr

	-- Horizontal Scale Slider on top of Virtual Keyboard GUI (0.50x .. 1.60x)
	local kbScaleLbl = Instance.new("TextLabel")
	kbScaleLbl.AnchorPoint = Vector2.new(1, 0.5)
	kbScaleLbl.Position = UDim2.new(1, -48, 0.5, 0)
	kbScaleLbl.Size = UDim2.fromOffset(32, 16)
	kbScaleLbl.BackgroundTransparency = 1
	kbScaleLbl.Font = Enum.Font.GothamBold
	kbScaleLbl.TextSize = 8.5
	kbScaleLbl.TextXAlignment = Enum.TextXAlignment.Right
	kbScaleLbl.TextColor3 = T.textSub
	kbScaleLbl.Text = "1.00x"
	kbScaleLbl.ZIndex = 24
	kbScaleLbl.Parent = kbHdr

	local kbScaleTrack = Instance.new("Frame")
	kbScaleTrack.Name = "KbScaleTrack"
	kbScaleTrack.AnchorPoint = Vector2.new(1, 0.5)
	kbScaleTrack.Position = UDim2.new(1, -84, 0.5, 0)
	kbScaleTrack.Size = UDim2.fromOffset(140, 8)
	kbScaleTrack.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	kbScaleTrack.BackgroundTransparency = 0.25
	kbScaleTrack.BorderSizePixel = 0
	kbScaleTrack.Active = true
	kbScaleTrack.ZIndex = 24
	kbScaleTrack.Parent = kbHdr
	round(kbScaleTrack, 99)
	local kbScaleStroke = stroke(kbScaleTrack, T.borderSoft, 0.8, 0.25)

	local kbScaleFill = Instance.new("Frame")
	kbScaleFill.Name = "Fill"
	kbScaleFill.Size = UDim2.fromScale((1 - 0.5) / 1.1, 1)
	kbScaleFill.BackgroundColor3 = T.btnActive
	kbScaleFill.BorderSizePixel = 0
	kbScaleFill.ZIndex = 25
	kbScaleFill.Parent = kbScaleTrack
	round(kbScaleFill, 99)

	local kbScaleKnob = Instance.new("Frame")
	kbScaleKnob.Name = "Knob"
	kbScaleKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	kbScaleKnob.Position = UDim2.fromScale((1 - 0.5) / 1.1, 0.5)
	kbScaleKnob.Size = UDim2.fromOffset(12, 12)
	kbScaleKnob.BackgroundColor3 = T.btnActive
	kbScaleKnob.BorderSizePixel = 0
	kbScaleKnob.ZIndex = 26
	kbScaleKnob.Parent = kbScaleTrack
	round(kbScaleKnob, 99)
	stroke(kbScaleKnob, T.textLight, 1, 0.15)

	local function applyKbScaleFromX(screenX)
		local tLeft = kbScaleTrack.AbsolutePosition.X
		local tW = math.max(1, kbScaleTrack.AbsoluteSize.X)
		local pct = math.clamp((screenX - tLeft) / tW, 0, 1)
		kbScaleVal = math.floor((0.5 + pct * 1.1) * 100 + 0.5) / 100
		kbScaleObj.Scale = kbScaleVal
		kbScaleFill.Size = UDim2.fromScale(pct, 1)
		kbScaleKnob.Position = UDim2.fromScale(pct, 0.5)
		kbScaleLbl.Text = string.format("%.2fx", kbScaleVal)
	end

	local kbScaleInp = nil
	kbScaleTrack.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			kbScaling = true
			kbScaleInp = inp
			applyKbScaleFromX(inp.Position.X)
		end
	end)
	Hub.track(UIS.InputChanged:Connect(function(inp)
		if not kbScaling then return end
		if inp.UserInputType == Enum.UserInputType.MouseMovement or inp == kbScaleInp then
			applyKbScaleFromX(inp.Position.X)
		end
	end))
	Hub.track(UIS.InputEnded:Connect(function(inp)
		if kbScaling and (inp == kbScaleInp or inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
			kbScaling = false
			kbScaleInp = nil
		end
	end))

	local kbPinMode = false
	local kbPinCount = 0
	local kbSetKeyBtn = mkBtn(kbHdr, "KbSetKey", 102, 2, 48, 16, T.btnSkyDeep, T.textInk, "Set Key", 8)
	kbSetKeyBtn.ZIndex = 24
	local function setKbPinMode(on)
		kbPinMode = on and true or false
		kbSetKeyBtn.Text = kbPinMode and "Pick..." or "Set Key"
		kbSetKeyBtn:SetAttribute("UniHubModeOn", kbPinMode)
		kbSetKeyBtn.BackgroundColor3 = kbPinMode and T.btnActive or T.btnSkyDeep
		kbSetKeyBtn.TextColor3 = kbPinMode and T.textLight or T.textInk
	end
	kbSetKeyBtn.Activated:Connect(function()
		setKbPinMode(not kbPinMode)
	end)

	local kbMinBtn = mkBtn(kbHdr, "KbMin", 454, 2, 17, 16, T.closeBg, T.closeText, "−", 11)
	local kbCloseBtn = mkBtn(kbHdr, "KbClose", 474, 2, 17, 16, Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), "×", 10)
	kbMinBtn.ZIndex = 24
	kbCloseBtn.ZIndex = 24

	drag(kbFrame, nil, function() return kbScaling end)
	local kbBody = Instance.new("Frame")
	kbBody.Name = "KbKeys"
	kbBody.Position = UDim2.fromOffset(6, 29)
	kbBody.Size = UDim2.new(1, -12, 1, -35)
	kbBody.BackgroundTransparency = 1
	kbBody.ZIndex = 23
	kbBody.Parent = kbFrame

	local vimSvc = nil
	pcall(function() vimSvc = game:GetService("VirtualInputManager") end)
	local function sendKeyState(kc, isDown)
		if not kc or not vimSvc then return end
		pcall(function()
			vimSvc:SendKeyEvent(isDown, kc, false, game)
		end)
	end

	local function spawnPinnedKey(label, kc)
		if not kc then return end
		kbPinCount += 1
		local txt = tostring(label or kc.Name)
		local w = (#txt >= 4) and 68 or 50
		local wrap = Instance.new("Frame")
		wrap.Name = "UniHub_PinnedKey_" .. tostring(kbPinCount)
		wrap.Size = UDim2.fromOffset(w, 34)
		wrap.Position = UDim2.fromOffset(24 + ((kbPinCount - 1) % 5) * 20, 120 + ((kbPinCount - 1) % 4) * 38)
		wrap.BackgroundColor3 = Color3.fromRGB(18, 22, 38)
		wrap.BackgroundTransparency = 0.08
		wrap.BorderSizePixel = 0
		wrap.Active = true
		wrap.ZIndex = 46
		wrap.Parent = gui
		round(wrap, 8)
		local wst = stroke(wrap, Color3.fromRGB(108, 172, 255), 1.4, 0.1)

		local keyBtn = Instance.new("TextButton")
		keyBtn.Position = UDim2.fromOffset(0, 0)
		keyBtn.Size = UDim2.fromScale(1, 1)
		keyBtn.BackgroundTransparency = 1
		keyBtn.Font = Enum.Font.GothamBold
		keyBtn.TextSize = (#txt >= 4) and 9.5 or 11.5
		keyBtn.TextColor3 = Color3.fromRGB(240, 248, 255)
		keyBtn.Text = txt
		keyBtn.AutoButtonColor = false
		keyBtn.ZIndex = 47
		keyBtn.Parent = wrap

		local rmBtn = Instance.new("TextButton")
		rmBtn.AnchorPoint = Vector2.new(1, 0)
		rmBtn.Position = UDim2.new(1, 3, 0, -3)
		rmBtn.Size = UDim2.fromOffset(14, 14)
		rmBtn.BackgroundColor3 = Color3.fromRGB(239, 68, 68)
		rmBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		rmBtn.Font = Enum.Font.GothamBold
		rmBtn.TextSize = 8.5
		rmBtn.Text = "×"
		rmBtn.BorderSizePixel = 0
		rmBtn.ZIndex = 48
		rmBtn.Parent = wrap
		round(rmBtn, 99)

		local dragging, moved, held, activeInp = false, false, false, nil
		local dragStart, startPos = nil, nil
		local function setKeyVis(down)
			if down then
				wrap.BackgroundColor3 = Color3.fromRGB(37, 99, 235)
				wst.Color = Color3.fromRGB(147, 197, 253)
			else
				wrap.BackgroundColor3 = Color3.fromRGB(18, 22, 38)
				wst.Color = Color3.fromRGB(108, 172, 255)
			end
		end
		local function releasePinned()
			if held then
				held = false
				sendKeyState(kc, false)
				setKeyVis(false)
			end
			dragging = false
			activeInp = nil
		end
		keyBtn.InputBegan:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				moved = false
				activeInp = inp
				dragStart = inp.Position
				startPos = wrap.Position
				if not held then
					held = true
					sendKeyState(kc, true)
					setKeyVis(true)
				end
			end
		end)
		local cMove = UIS.InputChanged:Connect(function(inp)
			if dragging and wrap.Parent and (inp == activeInp or inp.UserInputType == Enum.UserInputType.MouseMovement) then
				local delta = inp.Position - dragStart
				if not moved and (math.abs(delta.X) > 8 or math.abs(delta.Y) > 8) then
					moved = true
					if held then
						held = false
						sendKeyState(kc, false)
						setKeyVis(false)
					end
				end
				if moved then
					wrap.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
				end
			end
		end)
		local cEnd = UIS.InputEnded:Connect(function(inp)
			if (dragging or held) and (inp == activeInp or inp.UserInputType == Enum.UserInputType.MouseButton1) then
				releasePinned()
			end
		end)
		Hub.track(cMove)
		Hub.track(cEnd)
		rmBtn.Activated:Connect(function()
			releasePinned()
			pcall(function() cMove:Disconnect() end)
			pcall(function() cEnd:Disconnect() end)
			pcall(function() wrap:Destroy() end)
		end)
	end

	local kbRows = {
		{{"Esc",Enum.KeyCode.Escape,1.1},{"F1",Enum.KeyCode.F1,1},{"F2",Enum.KeyCode.F2,1},{"F3",Enum.KeyCode.F3,1},{"F4",Enum.KeyCode.F4,1},{"F5",Enum.KeyCode.F5,1},{"F6",Enum.KeyCode.F6,1},{"F7",Enum.KeyCode.F7,1},{"F8",Enum.KeyCode.F8,1},{"F9",Enum.KeyCode.F9,1},{"F10",Enum.KeyCode.F10,1},{"F11",Enum.KeyCode.F11,1},{"F12",Enum.KeyCode.F12,1},{"Del",Enum.KeyCode.Delete,1.2}},
		{{"`",Enum.KeyCode.Backquote,1},{"1",Enum.KeyCode.One,1},{"2",Enum.KeyCode.Two,1},{"3",Enum.KeyCode.Three,1},{"4",Enum.KeyCode.Four,1},{"5",Enum.KeyCode.Five,1},{"6",Enum.KeyCode.Six,1},{"7",Enum.KeyCode.Seven,1},{"8",Enum.KeyCode.Eight,1},{"9",Enum.KeyCode.Nine,1},{"0",Enum.KeyCode.Zero,1},{"-",Enum.KeyCode.Minus,1},{"=",Enum.KeyCode.Equals,1},{"⌫",Enum.KeyCode.Backspace,1.6}},
		{{"Tab",Enum.KeyCode.Tab,1.3},{"Q",Enum.KeyCode.Q,1},{"W",Enum.KeyCode.W,1},{"E",Enum.KeyCode.E,1},{"R",Enum.KeyCode.R,1},{"T",Enum.KeyCode.T,1},{"Y",Enum.KeyCode.Y,1},{"U",Enum.KeyCode.U,1},{"I",Enum.KeyCode.I,1},{"O",Enum.KeyCode.O,1},{"P",Enum.KeyCode.P,1},{"[",Enum.KeyCode.LeftBracket,1},{"]",Enum.KeyCode.RightBracket,1},{"\\",Enum.KeyCode.BackSlash,1.3}},
		{{"Caps",Enum.KeyCode.CapsLock,1.5},{"A",Enum.KeyCode.A,1},{"S",Enum.KeyCode.S,1},{"D",Enum.KeyCode.D,1},{"F",Enum.KeyCode.F,1},{"G",Enum.KeyCode.G,1},{"H",Enum.KeyCode.H,1},{"J",Enum.KeyCode.J,1},{"K",Enum.KeyCode.K,1},{"L",Enum.KeyCode.L,1},{";",Enum.KeyCode.Semicolon,1},{"'",Enum.KeyCode.Quote,1},{"Enter",Enum.KeyCode.Return,2.1}},
		{{"Shift",Enum.KeyCode.LeftShift,1.9},{"Z",Enum.KeyCode.Z,1},{"X",Enum.KeyCode.X,1},{"C",Enum.KeyCode.C,1},{"V",Enum.KeyCode.V,1},{"B",Enum.KeyCode.B,1},{"N",Enum.KeyCode.N,1},{"M",Enum.KeyCode.M,1},{",",Enum.KeyCode.Comma,1},{".",Enum.KeyCode.Period,1},{"/",Enum.KeyCode.Slash,1},{"↑",Enum.KeyCode.Up,1.2},{"RShf",Enum.KeyCode.RightShift,1.5}},
		{{"Ctrl",Enum.KeyCode.LeftControl,1.4},{"Alt",Enum.KeyCode.LeftAlt,1.3},{"Space",Enum.KeyCode.Space,6.8},{"←",Enum.KeyCode.Left,1.3},{"↓",Enum.KeyCode.Down,1.3},{"→",Enum.KeyCode.Right,1.3},{"RCtr",Enum.KeyCode.RightControl,1.4}},
	}

	local kbKeyBtns = {}
	local kbTotalW = 496
	local kbRowH = 20
	local kbGap = 3
	for rIdx, row in ipairs(kbRows) do
		local sumU = 0
		for _, k in ipairs(row) do sumU += k[3] end
		local availW = kbTotalW - kbGap * (#row - 1)
		local xOff = 0
		local yOff = (rIdx - 1) * (kbRowH + kbGap)
		for _, k in ipairs(row) do
			local kw = math.floor(availW * (k[3] / sumU))
			local b = Instance.new("TextButton")
			b.Name = "Key_" .. k[1]
			b.Position = UDim2.fromOffset(xOff, yOff)
			b.Size = UDim2.fromOffset(kw, kbRowH)
			b.BackgroundColor3 = T.pillBg
			b.TextColor3 = T.textInk
			b.Font = Enum.Font.GothamBold
			b.TextSize = 8
			b.Text = k[1]
			b.BorderSizePixel = 0
			b.AutoButtonColor = false
			b.ZIndex = 24
			b.Parent = kbBody
			round(b, 4)
			stroke(b, T.borderSoft, 0.7, 0.25)
			table.insert(kbKeyBtns, b)
			local kc = k[2]
			local held = false
			local activeInp = nil
			local function setVisual(isDown)
				local d = Hub.darkTheme
				if isDown then
					b.BackgroundColor3 = T.btnActive
					b.TextColor3 = T.textLight
				else
					TweenService:Create(b, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						BackgroundColor3 = d and Color3.fromRGB(36, 49, 72) or T.pillBg,
						TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk,
					}):Play()
				end
			end
			local function releaseKey()
				if not held then return end
				held = false
				activeInp = nil
				sendKeyState(kc, false)
				setVisual(false)
			end
			b.InputBegan:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					if kbPinMode then
						setKbPinMode(false)
						spawnPinnedKey(k[1], kc)
						return
					end
					if not held then
						held = true
						activeInp = inp
						setVisual(true)
						sendKeyState(kc, true)
					end
				end
			end)
			b.InputEnded:Connect(function(inp)
				if inp == activeInp or inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					releaseKey()
				end
			end)
			Hub.track(UIS.InputEnded:Connect(function(inp)
				if held and (inp == activeInp or inp.UserInputType == Enum.UserInputType.MouseButton1) then
					releaseKey()
				end
			end))
			xOff += kw + kbGap
		end
	end

	local function syncKeyboardUi()
		kbFrame.Visible = Hub.keyboardGuiOn and not Hub.keyboardMin
		-- Keep toggle pill visible continuously until the main switch inside tab Key is turned OFF
		kbPill.Visible = Hub.keyboardGuiOn
		kbPill.Text = (Hub.keyboardMin and "⌨ Keys" or "⌨ Hide")
		if Hub.ui.kbToggleBtn and Hub.styleTgl then
			Hub.styleTgl(Hub.ui.kbToggleBtn, Hub.keyboardGuiOn, "Virtual Keyboard: ON", "Virtual Keyboard: OFF", T.pillBg)
		end
	end

	drag(kbPill, function()
		Hub.keyboardMin = not Hub.keyboardMin
		syncKeyboardUi()
	end)
	kbMinBtn.MouseButton1Click:Connect(function()
		Hub.keyboardMin = true
		syncKeyboardUi()
	end)
	kbCloseBtn.MouseButton1Click:Connect(function()
		Hub.keyboardGuiOn = false
		Hub.keyboardMin = false
		syncKeyboardUi()
	end)
	Hub.ui.kbToggleBtn.MouseButton1Click:Connect(function()
		Hub.keyboardGuiOn = not Hub.keyboardGuiOn
		Hub.keyboardMin = false
		syncKeyboardUi()
	end)

	table.insert(scrollThemeUpdaters, function()
		local d = Hub.darkTheme
		kbFrame.BackgroundColor3 = d and Color3.fromRGB(19, 26, 40) or T.panelBg
		kbHdr.BackgroundColor3 = d and Color3.fromRGB(28, 39, 58) or T.headerBg
		kbTitle.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
		kbScaleLbl.TextColor3 = d and Color3.fromRGB(148, 175, 214) or T.textSub
		kbScaleTrack.BackgroundColor3 = d and Color3.fromRGB(52, 70, 98) or Color3.fromRGB(255, 255, 255)
		if kbScaleStroke then kbScaleStroke.Color = d and Color3.fromRGB(96, 180, 255) or T.borderSoft end
		kbPill.BackgroundColor3 = d and Color3.fromRGB(28, 39, 58) or T.panelBg
		kbPill.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
		for _, kb in ipairs(kbKeyBtns) do
			kb.BackgroundColor3 = d and Color3.fromRGB(36, 49, 72) or T.pillBg
			kb.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
		end
		syncKeyboardUi()
	end)
	syncKeyboardUi()
	end

	-- Info Tab (FIRST & DEFAULT tab: Player avatar, Game icon/name, PlaceId, Server, JobId, Executor Version, Live stats)
	do
		local infoStartClock = os.clock()
		local iS = Instance.new("ScrollingFrame")
		iS.Name, iS.Position, iS.Size, iS.BackgroundTransparency, iS.BorderSizePixel, iS.ZIndex, iS.Visible, iS.Parent =
			"InfoPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, true, mf
		iS.ScrollingDirection, iS.ScrollBarThickness, iS.ScrollBarImageColor3, iS.ScrollBarImageTransparency, iS.CanvasSize, iS.ElasticBehavior =
			Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 178), Enum.ElasticBehavior.WhenScrollable
		pages.Info = iS
		attachScrollHint(iS)

		local cwI = iw - 2
		local infoLabels = {}
		local infoCards = {}

		local function mkCard(y, h)
			local f = Instance.new("Frame")
			f.Position, f.Size = UDim2.fromOffset(0, y), UDim2.fromOffset(cwI, h)
			f.BackgroundColor3 = T.pillBg
			f.BorderSizePixel = 0
			f.ZIndex = 7
			f.Parent = iS
			round(f, 7)
			local st = stroke(f, T.borderSoft, 0.8, 0.25)
			table.insert(infoCards, { f = f, st = st })
			return f
		end

		local function mkLbl(parent, x, y, w, h, txt, sz, bold, isSub)
			local l = Instance.new("TextLabel")
			l.Position, l.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
			l.BackgroundTransparency = 1
			l.Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
			l.TextSize = sz or 8.5
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.TextTruncate = Enum.TextTruncate.AtEnd
			l.TextColor3 = isSub and T.textSub or T.textInk
			l.Text = txt
			l.ZIndex = 8
			l.Parent = parent
			table.insert(infoLabels, { l = l, isSub = isSub })
			return l
		end

		-- Card 1: Player Avatar + Display Name + @Username + UserId
		local pCard = mkCard(0, 38)
		local pImg = Instance.new("ImageLabel")
		pImg.Position, pImg.Size = UDim2.fromOffset(4, 4), UDim2.fromOffset(30, 30)
		pImg.BackgroundColor3 = T.headerBg
		pImg.BorderSizePixel = 0
		pImg.Image = ""
		pImg.ZIndex = 8
		pImg.Parent = pCard
		round(pImg, 99)
		stroke(pImg, T.borderFocus, 1, 0.25)

		mkLbl(pCard, 40, 4, cwI - 46, 15, tostring(player.DisplayName), 9.5, true, false)
		mkLbl(pCard, 40, 19, cwI - 46, 14, "@" .. tostring(player.Name) .. "  •  ID: " .. tostring(player.UserId), 8, false, true)

		task.spawn(function()
			local ok, content = pcall(function()
				return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
			end)
			if ok and content and pImg.Parent then pImg.Image = content end
		end)

		-- Card 2: Game Icon + Game Name + PlaceId + Copy
		local gCard = mkCard(42, 38)
		local gImg = Instance.new("ImageLabel")
		gImg.Position, gImg.Size = UDim2.fromOffset(4, 4), UDim2.fromOffset(30, 30)
		gImg.BackgroundColor3 = T.headerBg
		gImg.BorderSizePixel = 0
		gImg.Image = (game.GameId and game.GameId > 0) and ("rbxthumb://type=GameIcon&id=" .. tostring(game.GameId) .. "&w=150&h=150") or ""
		gImg.ZIndex = 8
		gImg.Parent = gCard
		round(gImg, 7)
		stroke(gImg, T.borderSoft, 0.9, 0.2)

		local gNameLbl = mkLbl(gCard, 40, 4, cwI - 84, 15, "Loading game...", 9, true, false)
		mkLbl(gCard, 40, 19, cwI - 84, 14, "PlaceId: " .. tostring(game.PlaceId), 8, false, true)
		local cpPlaceBtn = mkBtn(gCard, "CopyPlaceId", cwI - 40, 10, 35, 18, T.btnSkyDeep, T.textInk, "Copy", 7.5)
		cpPlaceBtn.ZIndex = 9
		cpPlaceBtn.MouseButton1Click:Connect(function()
			Hub.copyText(tostring(game.PlaceId))
			cpPlaceBtn.Text = "OK"
			task.delay(0.9, function() if cpPlaceBtn.Parent then cpPlaceBtn.Text = "Copy" end end)
		end)

		task.spawn(function()
			local ok, info = pcall(function()
				return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
			end)
			if ok and info and info.Name and gNameLbl.Parent then
				gNameLbl.Text = tostring(info.Name)
			elseif gNameLbl.Parent then
				gNameLbl.Text = "Place " .. tostring(game.PlaceId)
			end
		end)

		-- Card 3: Server Players + JobId + Copy
		local sCard = mkCard(84, 34)
		local srvLbl = mkLbl(sCard, 7, 3, cwI - 52, 13, "Server: " .. #Players:GetPlayers() .. "/" .. tostring(Players.MaxPlayers) .. " players", 8.5, true, false)
		local jobStr = (game.JobId and game.JobId ~= "") and game.JobId or "Studio / Local"
		local shortJob = (#jobStr > 24) and (string.sub(jobStr, 1, 22) .. "..") or jobStr
		mkLbl(sCard, 7, 17, cwI - 52, 13, "JobId: " .. shortJob, 7.5, false, true)
		local cpJobBtn = mkBtn(sCard, "CopyJobId", cwI - 40, 8, 35, 18, T.btnIce, T.textInk, "Copy", 7.5)
		cpJobBtn.ZIndex = 9
		cpJobBtn.MouseButton1Click:Connect(function()
			Hub.copyText(jobStr)
			cpJobBtn.Text = "OK"
			task.delay(0.9, function() if cpJobBtn.Parent then cpJobBtn.Text = "Copy" end end)
		end)

		-- Card 4: Executor Version (Roblox version) & Account/Session Stats
		local eCard = mkCard(122, 50)
		local execName = "Roblox Client"
		pcall(function()
			if typeof(identifyexecutor) == "function" then
				local n, v = identifyexecutor()
				if n and tostring(n) ~= "" then
					execName = tostring(n) .. (v and (" " .. tostring(v)) or "")
				end
			end
		end)
		local rbxVer = "unknown"
		pcall(function() rbxVer = tostring(version()) end)
		mkLbl(eCard, 7, 3, cwI - 14, 14, "Executor Version: " .. execName .. " (" .. rbxVer .. ")", 8, true, false)
		mkLbl(eCard, 7, 18, cwI - 14, 13, "Account Age: " .. tostring(player.AccountAge) .. " days  •  GameId: " .. tostring(game.GameId), 7.5, false, true)
		local liveLbl = mkLbl(eCard, 7, 33, cwI - 14, 13, "FPS: --  •  Ping: --ms  •  Uptime: 00:00", 7.5, false, true)

		local acc = 0
		Hub.track(RunService.RenderStepped:Connect(function(dt)
			acc += dt
			if acc >= 1.0 then
				acc = 0
				if iS.Visible and mf.Visible then
					local up = math.floor(os.clock() - infoStartClock)
					srvLbl.Text = string.format("Server: %d/%d players", #Players:GetPlayers(), Players.MaxPlayers)
					liveLbl.Text = string.format("FPS: %d  •  Ping: %dms  •  Uptime: %02d:%02d", Hub.fpsVal, Hub.getPingMs(), math.floor(up / 60), up % 60)
				end
			end
		end))

		table.insert(scrollThemeUpdaters, function()
			local d = Hub.darkTheme
			for _, c in ipairs(infoCards) do
				c.f.BackgroundColor3 = d and Color3.fromRGB(30, 41, 59) or T.pillBg
				if c.st then c.st.Color = d and Color3.fromRGB(70, 96, 138) or T.borderSoft end
			end
			for _, x in ipairs(infoLabels) do
				if x.isSub then
					x.l.TextColor3 = d and Color3.fromRGB(148, 175, 214) or T.textSub
				else
					x.l.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
				end
			end
		end)
	end

	-- Fun Tab (Song ID Player: input ID + Play/Stop + Volume)
	do
		local fScroll = Instance.new("ScrollingFrame")
		fScroll.Name, fScroll.Position, fScroll.Size, fScroll.BackgroundTransparency, fScroll.BorderSizePixel, fScroll.ZIndex, fScroll.Visible, fScroll.Parent =
			"FunPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
		fScroll.ScrollingDirection, fScroll.ScrollBarThickness, fScroll.ScrollBarImageColor3, fScroll.ScrollBarImageTransparency, fScroll.CanvasSize, fScroll.ElasticBehavior =
			Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 342), Enum.ElasticBehavior.WhenScrollable
		pages.Fun = fScroll
		attachScrollHint(fScroll)

		local fw = iw - 6
		local F = {}
		local funSound = nil
		local funVol = 0.7

		-- Expanded curated public Roblox Music/Sound IDs (64 tracks)
		local funSongs = {
			{"Crab Rave - Noisestorm", "5410086218"},
			{"Shiawase - Dion Timmer", "5409360995"},
			{"Life in an Elevator", "1841647093"},
			{"Lo-fi Chill A", "9043887091"},
			{"Cool Vibes", "1840684529"},
			{"Chill Jazz", "1845341094"},
			{"Paradise Falls", "1837879082"},
			{"Bossa Me", "1837768517"},
			{"Night Run", "9044545570"},
			{"Town Talk", "1845756489"},
			{"Into The Forest", "1845497774"},
			{"Happy Song", "1843404009"},
			{"Gymnopedie No. 1", "9045766377"},
			{"Morning Mood", "1846088038"},
			{"Four Seasons - Spring", "9045766074"},
			{"La Cucaracha", "1837258874"},
			{"All Dropping 8 Bit Beats", "9048375035"},
			{"Horror Theme", "9039981149"},
			{"HR - EEYUH!", "16190782181"},
			{"Stadium Rave (SpongeBob)", "1846368080"},
			{"Tokyo Drift", "1837015626"},
			{"Raining Tacos", "142376088"},
			{"Deja Vu", "1837021402"},
			{"Wooden Bear", "1844397736"},
			{"Spooky Scary Skeletons", "138081566"},
			{"Mii Channel Music", "143666548"},
			{"Clair de Lune", "1846315693"},
			{"Poolside", "9046863253"},
			{"Sunrise Workout", "1837324500"},
			{"Lo Fi Dreams - Hip Hop", "9047050075"},
			{"Cartoon Scene", "1848159211"},
			{"Menu Theme", "114376757380093"},
			{"Diamonds", "1846575559"},
			{"Nocturne Op.9 No.2", "9045765634"},
			{"Running - Tom Hillock", "1843436418"},
			{"The Last Superhero", "1841718511"},
			{"Sneeky 30", "1846531998"},
			{"Celestial Calm", "84386740040301"},
			{"Until Sunrise", "1836798379"},
			{"No Smoking", "9047105533"},
			{"No More", "9046862738"},
			{"Happy-Go-Lively", "1838998447"},
			{"Western Spaghetti", "1841093287"},
			{"Water Music Suite No.1", "1837474677"},
			{"Hallelujah", "1846627271"},
			{"Soft Jazz", "926493242"},
			{"Fur Elise - Beethoven", "450051032"},
			{"Moonlight Sonata", "445023353"},
			{"Clair De Lune - Debussy", "1838457617"},
			{"Stronger - Kanye West", "136209425"},
			{"Moves Like Jagger", "291895335"},
			{"Boom Clap - Charli XCX", "189739789"},
			{"PokeRap - Pokemon", "152381839"},
			{"Take On Me - A-ha", "4606705490"},
			{"Believer - Imagine Dragons", "2389193148"},
			{"Heat Waves - Glass Animals", "6432181830"},
			{"In The End - Linkin Park", "5466923389"},
			{"Bohemian Rhapsody - Queen", "4587240503"},
			{"Smooth Criminal - MJ", "4883181281"},
			{"Beat It - MJ", "82789416532034"},
			{"GTA San Andreas Theme", "4571975095"},
			{"Squid Game Theme", "7535587224"},
			{"Better Call Saul Theme", "2801308469"},
			{"Racing Through Time", "140250810677459"},
		}

		-- Expanded curated Roblox Emote & Pose Animation IDs (72 emotes)
		local funEmotes = {
			{"Apple Dance", "18946844622"},
			{"A Yo Dance Move", "12804157977"},
			{"ACELERADA", "103360497719320"},
			{"Backflip", "117373674181293"},
			{"Bad Romance", "109367770639860"},
			{"Belly Dance", "85312683743028"},
			{"Bones Dance", "15689279687"},
			{"BreakDancing", "107853684946252"},
			{"Cha Cha", "6862001787"},
			{"Cha Cha Dance", "90166098423888"},
			{"Chinese Dance", "113311421817534"},
			{"Coffin Walkout", "126771729094882"},
			{"Country Line Dance", "5915712534"},
			{"Cute Dance", "15517864808"},
			{"DARE Gorillaz", "94569503223288"},
			{"Dark Arts Part 2", "114650242724805"},
			{"Dougie", "93650537970037"},
			{"Electro Swing", "138785676658772"},
			{"Ericdoa Dance", "15698402762"},
			{"Feel Special", "14899980745"},
			{"Floss Dance", "10714340543"},
			{"Gangnam Style", "129764254213842"},
			{"Get Sturdy", "122884053950359"},
			{"Good 4 U", "15517862739"},
			{"Goofy Dance", "120452122477461"},
			{"Grimes", "84658481455741"},
			{"High Kick", "14022936101"},
			{"High Wave", "10714362852"},
			{"HIT Dance 1", "131829783462785"},
			{"Holiday Dance", "10714365721"},
			{"How You Like That", "16874470507"},
			{"Kick It Dance", "12259826609"},
			{"Kids Walking On Water", "125064469983655"},
			{"Like Ooh Ahh", "14123781004"},
			{"Mean Girls Dance", "15963314052"},
			{"Michael Myers Bounce", "94751338993179"},
			{"Michael Myers Shake", "118229457793841"},
			{"Moshing", "96147994216119"},
			{"Panini Dance", "10714394082"},
			{"Phut Hon", "88038962894440"},
			{"Rodeo Dance", "10714395175"},
			{"Rollie", "138097548542741"},
			{"ROS On The Ground", "15679624464"},
			{"Salsa", "130264584381746"},
			{"Salsa For Two", "114401977929065"},
			{"Samba", "10714386947"},
			{"Saturday Dance", "10714382522"},
			{"Set Me Free Dance 2", "12714231087"},
			{"Shake It", "115318724645140"},
			{"Shake That", "138296642082362"},
			{"Snoop Walk", "110204898807330"},
			{"Straight To Ya Dome", "14548621256"},
			{"Sturdy Dance", "132967433846099"},
			{"Sturdy NYC", "140333103929828"},
			{"Super Bass", "15571446961"},
			{"The Feels", "12874447851"},
			{"TV Time Dance", "104748118296461"},
			{"Tyla Dance", "111754856931573"},
			{"Zero Two Dance", "82302936417232"},
			{"Pose: AFK", "106319474028876"},
			{"Pose: Aura Idle", "122746752555782"},
			{"Pose: Bubbly Sit", "93120341268524"},
			{"Pose: Car Pose", "132760747409859"},
			{"Pose: Cute Kawaii", "129100070542534"},
			{"Pose: Cute Knee Sit", "118804990227492"},
			{"Pose: Effortless Aura", "78491785500091"},
			{"Pose: Floating", "73980801925168"},
			{"Pose: Floating Clouds", "91518127101827"},
			{"Pose: Floating Goddess", "100681208320300"},
			{"Pose: Gojo Floating", "109030594660124"},
			{"Pose: Hug", "118478639008343"},
			{"Pose: Levitate", "131063357988754"},
			{"Pose: SpiderMan Hanging", "123955307291627"},
			{"Pose: Wall Lean", "114388371896974"},
		}

		-- Official Roblox R15 Animation Packs (Run / Walk / Jump / Idle / Fall / Swim / Climb)
		-- Source: Roblox Creator Hub (create.roblox.com/docs/animation/using)
		local funAnimPacks = {
			{name = "Ninja",      run = "656118852",  walk = "656121766",  jump = "656117878",  idle1 = "656117400",  idle2 = "656118341",  fall = "656115606",  swim = "656119721",  swimidle = "656121397",  climb = "656114359"},
			{name = "Levitation", run = "616010382",  walk = "616013216",  jump = "616008936",  idle1 = "616006778",  idle2 = "616008087",  fall = "616005863",  swim = "616011509",  swimidle = "616012453",  climb = "616003713"},
			{name = "Vampire",    run = "1083462077", walk = "1083473930", jump = "1083455352", idle1 = "1083445855", idle2 = "1083450166", fall = "1083443587", swim = "1083464683", swimidle = "1083467779", climb = "1083439238"},
			{name = "Zombie",     run = "616163682",  walk = "616168032",  jump = "616161997",  idle1 = "616158929",  idle2 = "616160636",  fall = "616157476",  swim = "616165109",  swimidle = "616166655",  climb = "616156119"},
			{name = "Cartoony",   run = "742638842",  walk = "742640026",  jump = "742637942",  idle1 = "742637544",  idle2 = "742638445",  fall = "742637151",  swim = "742639220",  swimidle = "742639812",  climb = "742636889"},
			{name = "Stylish",    run = "616140816",  walk = "616146177",  jump = "616139451",  idle1 = "616136790",  idle2 = "616138447",  fall = "616134815",  swim = "616143378",  swimidle = "616144772",  climb = "616133594"},
			{name = "Superhero",  run = "616117076",  walk = "616122287",  jump = "616115533",  idle1 = "616111295",  idle2 = "616113536",  fall = "616108001",  swim = "616119360",  swimidle = "616120861",  climb = "616104706"},
			{name = "Robot",      run = "616091570",  walk = "616095330",  jump = "616090535",  idle1 = "616088211",  idle2 = "616089559",  fall = "616087089",  swim = "616092998",  swimidle = "616094091",  climb = "616086039"},
			{name = "Werewolf",   run = "1083216690", walk = "1083178339", jump = "1083218792", idle1 = "1083195517", idle2 = "1083214717", fall = "1083189019", swim = "1083222527", swimidle = "1083225406", climb = "1083182000"},
			{name = "Astronaut",  run = "891636393",  walk = "891636393",  jump = "891627522",  idle1 = "891621366",  idle2 = "891633237",  fall = "891617961",  swim = "891639666",  swimidle = "891663592",  climb = "891609353"},
			{name = "Bubbly",     run = "910025107",  walk = "910034870",  jump = "910016857",  idle1 = "910004836",  idle2 = "910009958",  fall = "910001910",  swim = "910028158",  swimidle = "910030921",  climb = "909997997"},
			{name = "Elder",      run = "845386501",  walk = "845403856",  jump = "845398858",  idle1 = "845397899",  idle2 = "845400520",  fall = "845396048",  swim = "845401742",  swimidle = "845403127",  climb = "845392038"},
			{name = "Knight",     run = "657564596",  walk = "657552124",  jump = "658409194",  idle1 = "657595757",  idle2 = "657568135",  fall = "657600338",  swim = "657560551",  swimidle = "657557095",  climb = "658360781"},
			{name = "Mage",       run = "707861613",  walk = "707897309",  jump = "707853694",  idle1 = "707742142",  idle2 = "707855907",  fall = "707829716",  swim = "707876443",  swimidle = "707894699",  climb = "707826056"},
			{name = "Pirate",     run = "750783738",  walk = "750785693",  jump = "750782230",  idle1 = "750781874",  idle2 = "750782770",  fall = "750780242",  swim = "750784579",  swimidle = "750785176",  climb = "750779899"},
			{name = "Toy",        run = "782842708",  walk = "782843345",  jump = "782847020",  idle1 = "782841498",  idle2 = "782845736",  fall = "782846423",  swim = "782844582",  swimidle = "782845186",  climb = "782843869"},
			{name = "Rthro",      run = "2510198475", walk = "2510202577", jump = "2510197830", idle1 = "2510197257", idle2 = "2510196951", fall = "2510195892", swim = "2510199791", swimidle = "2510201162", climb = "2510192778"},
			{name = "Oldschool",  run = "5319844329", walk = "5319847204", jump = "5319841935", idle1 = "5319828216", idle2 = "5319831086", fall = "5319852613", swim = "5319850266", swimidle = "5319850266", climb = "5319839762"},
			{name = "adidas Sports", run = "18538133604", walk = "18538146480", jump = "18538153691", idle1 = "18538150608", idle2 = "18538150608", fall = "18538164337", swim = "18538158932", swimidle = "18538158932", climb = "18538170170"},
		}

		-- Song Player Section
		local idBox = Instance.new("TextBox")
		idBox.Name = "FunSongId"
		idBox.Position = UDim2.fromOffset(0, 0)
		idBox.Size = UDim2.fromOffset(fw - 82, 22)
		idBox.BackgroundColor3 = T.pillBg
		idBox.TextColor3 = T.textInk
		idBox.PlaceholderColor3 = T.textSub
		idBox.PlaceholderText = "Song ID (numbers)..."
		idBox.ClearTextOnFocus = false
		idBox.Font = Enum.Font.GothamBold
		idBox.TextSize = 8.5
		idBox.Text = ""
		idBox.TextXAlignment = Enum.TextXAlignment.Left
		idBox.BorderSizePixel = 0
		idBox.ZIndex = 7
		idBox.Parent = fScroll
		round(idBox, 6)
		stroke(idBox, T.borderSoft, 0.85, 0.2)
		local idPad = Instance.new("UIPadding", idBox)
		idPad.PaddingLeft = UDim.new(0, 6)

		local playBtn = mkBtn(fScroll, "FunPlay", fw - 79, 0, 38, 22, T.btnActive, T.textLight, "Play", 8.5)
		local stopBtn = mkBtn(fScroll, "FunStop", fw - 38, 0, 38, 22, Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), "Stop", 8.5)
		local songDropBtn = mkBtn(fScroll, "FunSongDrop", 0, 26, fw, 21, T.btnSky, T.textInk, "Songs (" .. #funSongs .. ") ▼", 8.5)

		local volMinus = mkBtn(fScroll, "FunVolMin", 0, 51, 30, 21, T.btnSky, T.textInk, "-", 11)
		local volLbl = Instance.new("TextLabel")
		volLbl.Position = UDim2.fromOffset(34, 51)
		volLbl.Size = UDim2.fromOffset(fw - 68, 21)
		volLbl.BackgroundColor3 = T.pillBg
		volLbl.TextColor3 = T.textInk
		volLbl.Font = Enum.Font.GothamBold
		volLbl.TextSize = 8.5
		volLbl.Text = "Volume: 70%"
		volLbl.BorderSizePixel = 0
		volLbl.ZIndex = 7
		volLbl.Parent = fScroll
		round(volLbl, 6)
		stroke(volLbl, T.borderSoft, 0.8, 0.25)
		local volPlus = mkBtn(fScroll, "FunVolPlus", fw - 30, 51, 30, 21, T.btnSkyDeep, T.textInk, "+", 11)

		local statusLbl = Instance.new("TextLabel")
		statusLbl.Position = UDim2.fromOffset(2, 75)
		statusLbl.Size = UDim2.fromOffset(fw - 4, 15)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = Enum.Font.GothamMedium
		statusLbl.TextSize = 8
		statusLbl.TextXAlignment = Enum.TextXAlignment.Left
		statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
		statusLbl.TextColor3 = T.textSub
		statusLbl.Text = "Pick a song from dropdown or enter a Sound ID."
		statusLbl.ZIndex = 7
		statusLbl.Parent = fScroll

		local function stopFunSound()
			if funSound then
				pcall(function() funSound:Stop() funSound:Destroy() end)
				funSound = nil
			end
			statusLbl.Text = "Stopped."
		end

		local function playFunSound(customLabel)
			local rawId = idBox.Text:match("%d+")
			if not rawId then
				statusLbl.Text = "Invalid Sound ID."
				return
			end
			stopFunSound()
			local ok = pcall(function()
				local s = Instance.new("Sound")
				s.Name = "UniHub_FunSound"
				s.SoundId = "rbxassetid://" .. rawId
				s.Volume = funVol
				s.Looped = true
				s.Parent = game:GetService("SoundService")
				s:Play()
				funSound = s
				statusLbl.Text = "Playing: " .. (customLabel or ("rbxassetid://" .. rawId))
			end)
			if not ok then statusLbl.Text = "Failed to play Sound ID." end
		end

		playBtn.MouseButton1Click:Connect(function() playFunSound() end)
		idBox.FocusLost:Connect(function(ep) if ep then playFunSound() end end)
		stopBtn.MouseButton1Click:Connect(stopFunSound)
		volMinus.MouseButton1Click:Connect(function()
			funVol = math.clamp(math.floor((funVol - 0.1) * 10 + 0.5) / 10, 0, 2)
			volLbl.Text = string.format("Volume: %d%%", math.floor(funVol * 100 + 0.5))
			if funSound then pcall(function() funSound.Volume = funVol end) end
		end)
		volPlus.MouseButton1Click:Connect(function()
			funVol = math.clamp(math.floor((funVol + 0.1) * 10 + 0.5) / 10, 0, 2)
			volLbl.Text = string.format("Volume: %d%%", math.floor(funVol * 100 + 0.5))
			if funSound then pcall(function() funSound.Volume = funVol end) end
		end)

		-- Local Emote Player (Studio-native Animator:LoadAnimation)
		local funAnimTrack = nil
		local funAnimObj = nil
		local funAnimSpeed = 1.0
		local funAnimLoop = true

		local emoteHdr = Instance.new("TextLabel")
		emoteHdr.Position = UDim2.fromOffset(2, 94)
		emoteHdr.Size = UDim2.fromOffset(fw - 4, 14)
		emoteHdr.BackgroundTransparency = 1
		emoteHdr.Font = Enum.Font.GothamBold
		emoteHdr.TextSize = 8.5
		emoteHdr.TextXAlignment = Enum.TextXAlignment.Left
		emoteHdr.TextColor3 = T.textInk
		emoteHdr.Text = "Emotes (Animation ID)"
		emoteHdr.ZIndex = 7
		emoteHdr.Parent = fScroll

		local animBox = Instance.new("TextBox")
		animBox.Name = "FunAnimId"
		animBox.Position = UDim2.fromOffset(0, 110)
		animBox.Size = UDim2.fromOffset(fw - 82, 22)
		animBox.BackgroundColor3 = T.pillBg
		animBox.TextColor3 = T.textInk
		animBox.PlaceholderColor3 = T.textSub
		animBox.PlaceholderText = "Animation ID (numbers)..."
		animBox.ClearTextOnFocus = false
		animBox.Font = Enum.Font.GothamBold
		animBox.TextSize = 8.5
		animBox.Text = ""
		animBox.TextXAlignment = Enum.TextXAlignment.Left
		animBox.BorderSizePixel = 0
		animBox.ZIndex = 7
		animBox.Parent = fScroll
		round(animBox, 6)
		stroke(animBox, T.borderSoft, 0.85, 0.2)
		local animPad = Instance.new("UIPadding", animBox)
		animPad.PaddingLeft = UDim.new(0, 6)

		local animPlayBtn = mkBtn(fScroll, "FunAnimPlay", fw - 79, 110, 38, 22, T.btnActive, T.textLight, "Play", 8.5)
		local animStopBtn = mkBtn(fScroll, "FunAnimStop", fw - 38, 110, 38, 22, Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), "Stop", 8.5)
		local animDropBtn = mkBtn(fScroll, "FunAnimDrop", 0, 136, fw - 68, 21, T.btnSky, T.textInk, "Emotes (" .. #funEmotes .. ") ▼", 8.5)
		F.emoteSyncBtn = mkBtn(fScroll, "FunEmoteSync", fw - 64, 136, 64, 21, T.btnIce, T.textInk, "Sync All", 8)

		local spdMinus = mkBtn(fScroll, "FunSpdMin", 0, 162, 28, 21, T.btnSky, T.textInk, "-", 11)
		local spdLbl = Instance.new("TextLabel")
		spdLbl.Position = UDim2.fromOffset(31, 162)
		spdLbl.Size = UDim2.fromOffset(fw - 126, 21)
		spdLbl.BackgroundColor3 = T.pillBg
		spdLbl.TextColor3 = T.textInk
		spdLbl.Font = Enum.Font.GothamBold
		spdLbl.TextSize = 8.5
		spdLbl.Text = "Speed: 1.0x"
		spdLbl.BorderSizePixel = 0
		spdLbl.ZIndex = 7
		spdLbl.Parent = fScroll
		round(spdLbl, 6)
		stroke(spdLbl, T.borderSoft, 0.8, 0.25)
		local spdPlus = mkBtn(fScroll, "FunSpdPlus", fw - 92, 162, 28, 21, T.btnSkyDeep, T.textInk, "+", 11)
		local loopBtn = mkBtn(fScroll, "FunAnimLoop", fw - 61, 162, 61, 21, T.btnActive, T.textLight, "Loop: ON", 8)
		local function refreshLoopBtn()
			if Hub.styleTgl then
				Hub.styleTgl(loopBtn, funAnimLoop, "Loop", "Loop")
			else
				loopBtn.Text = funAnimLoop and "Loop: ON" or "Loop: OFF"
				loopBtn.BackgroundColor3 = funAnimLoop and Color3.fromRGB(52, 199, 89) or T.btnSky
				loopBtn.TextColor3 = funAnimLoop and T.textLight or T.textInk
			end
		end
		refreshLoopBtn()

		local animStatusLbl = Instance.new("TextLabel")
		animStatusLbl.Position = UDim2.fromOffset(2, 187)
		animStatusLbl.Size = UDim2.fromOffset(fw - 4, 15)
		animStatusLbl.BackgroundTransparency = 1
		animStatusLbl.Font = Enum.Font.GothamMedium
		animStatusLbl.TextSize = 8
		animStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
		animStatusLbl.TextTruncate = Enum.TextTruncate.AtEnd
		animStatusLbl.TextColor3 = T.textSub
		animStatusLbl.Text = "Pick an emote or enter an Animation ID."
		animStatusLbl.ZIndex = 7
		animStatusLbl.Parent = fScroll

		local function stopFunAnim()
			if funAnimTrack then
				pcall(function() funAnimTrack:Stop(0.15) funAnimTrack:Destroy() end)
				funAnimTrack = nil
			end
			if funAnimObj then
				pcall(function() funAnimObj:Destroy() end)
				funAnimObj = nil
			end
			animStatusLbl.Text = "Emote stopped."
		end

		F.emoteCache = {}
		function F.resolveEmoteAnimId(rawId)
			if F.emoteCache[rawId] then return F.emoteCache[rawId] end
			local resolved = rawId
			-- If ID is a Catalog Emote asset, try extracting inner Animation.AnimationId cleanly
			local okObj, objs = pcall(function() return game:GetObjects("rbxassetid://" .. rawId) end)
			if okObj and type(objs) == "table" and objs[1] then
				local a = objs[1]:IsA("Animation") and objs[1] or objs[1]:FindFirstChildWhichIsA("Animation", true)
				if a and a.AnimationId and a.AnimationId ~= "" then
					local num = a.AnimationId:match("%d+")
					if num then resolved = num end
				end
				pcall(function() objs[1]:Destroy() end)
			else
				local okIns, mdl = pcall(function() return game:GetService("InsertService"):LoadAsset(tonumber(rawId)) end)
				if okIns and mdl then
					local a = mdl:FindFirstChildWhichIsA("Animation", true)
					if a and a.AnimationId and a.AnimationId ~= "" then
						local num = a.AnimationId:match("%d+")
						if num then resolved = num end
					end
					pcall(function() mdl:Destroy() end)
				end
			end
			F.emoteCache[rawId] = resolved
			return resolved
		end

		local function playFunAnim(customLabel)
			local rawId = animBox.Text:match("%d+")
			if not rawId then
				animStatusLbl.Text = "Invalid Animation ID."
				return
			end
			local _, _, hum = getChar()
			if not hum then
				animStatusLbl.Text = "Character not ready."
				return
			end
			stopFunAnim()
			task.spawn(function()
				local finalId = F.resolveEmoteAnimId(rawId)
				local ok = pcall(function()
					local animator = hum:FindFirstChildOfClass("Animator")
					if not animator then
						animator = Instance.new("Animator")
						animator.Parent = hum
					end
					local anim = Instance.new("Animation")
					anim.Name = "UniHub_FunEmote"
					anim.AnimationId = "rbxassetid://" .. finalId
					local track = animator:LoadAnimation(anim)
					track.Priority = Enum.AnimationPriority.Action
					track.Looped = funAnimLoop
					track:Play(0.15)
					track:AdjustSpeed(funAnimSpeed)
					funAnimObj = anim
					funAnimTrack = track
					animStatusLbl.Text = "Playing: " .. (customLabel or ("rbxassetid://" .. finalId))
				end)
				if not ok then
					animStatusLbl.Text = "Failed to load emote."
				end
			end)
		end

		animPlayBtn.MouseButton1Click:Connect(function() playFunAnim() end)
		animBox.FocusLost:Connect(function(ep) if ep then playFunAnim() end end)
		animStopBtn.MouseButton1Click:Connect(stopFunAnim)
		spdMinus.MouseButton1Click:Connect(function()
			funAnimSpeed = math.clamp(math.floor((funAnimSpeed - 0.2) * 10 + 0.5) / 10, 0.2, 3.0)
			spdLbl.Text = string.format("Speed: %.1fx", funAnimSpeed)
			if funAnimTrack then pcall(function() funAnimTrack:AdjustSpeed(funAnimSpeed) end) end
		end)
		spdPlus.MouseButton1Click:Connect(function()
			funAnimSpeed = math.clamp(math.floor((funAnimSpeed + 0.2) * 10 + 0.5) / 10, 0.2, 3.0)
			spdLbl.Text = string.format("Speed: %.1fx", funAnimSpeed)
			if funAnimTrack then pcall(function() funAnimTrack:AdjustSpeed(funAnimSpeed) end) end
		end)
		loopBtn.MouseButton1Click:Connect(function()
			funAnimLoop = not funAnimLoop
			refreshLoopBtn()
			if funAnimTrack then pcall(function() funAnimTrack.Looped = funAnimLoop end) end
		end)

		-- R15 Animation Pack Section
		F.packHdr = Instance.new("TextLabel")
		F.packHdr.Position = UDim2.fromOffset(2, 207)
		F.packHdr.Size = UDim2.fromOffset(fw - 4, 14)
		F.packHdr.BackgroundTransparency = 1
		F.packHdr.Font = Enum.Font.GothamBold
		F.packHdr.TextSize = 8.5
		F.packHdr.TextXAlignment = Enum.TextXAlignment.Left
		F.packHdr.TextColor3 = T.textInk
		F.packHdr.Text = "Animation Pack (R15)"
		F.packHdr.ZIndex = 7
		F.packHdr.Parent = fScroll

		F.packIdBox = Instance.new("TextBox")
		F.packIdBox.Name = "FunPackId"
		F.packIdBox.Position = UDim2.fromOffset(0, 223)
		F.packIdBox.Size = UDim2.fromOffset(fw - 54, 22)
		F.packIdBox.BackgroundColor3 = T.pillBg
		F.packIdBox.TextColor3 = T.textInk
		F.packIdBox.PlaceholderColor3 = T.textSub
		F.packIdBox.PlaceholderText = "Paste Animation Pack ID / URL..."
		F.packIdBox.ClearTextOnFocus = false
		F.packIdBox.Font = Enum.Font.GothamBold
		F.packIdBox.TextSize = 8.5
		F.packIdBox.Text = ""
		F.packIdBox.TextXAlignment = Enum.TextXAlignment.Left
		F.packIdBox.BorderSizePixel = 0
		F.packIdBox.ZIndex = 7
		F.packIdBox.Parent = fScroll
		round(F.packIdBox, 6)
		stroke(F.packIdBox, T.borderSoft, 0.85, 0.2)
		F.packIdPad = Instance.new("UIPadding", F.packIdBox)
		F.packIdPad.PaddingLeft = UDim.new(0, 6)

		F.packApplyBtn = mkBtn(fScroll, "FunPackApply", fw - 50, 223, 50, 22, T.btnActive, T.textLight, "Apply", 8.5)
		F.packDropBtn = mkBtn(fScroll, "FunPackDrop", 0, 249, fw - 54, 21, T.btnSky, T.textInk, "Animation Packs (" .. #funAnimPacks .. ") ▼", 8.5)
		F.packResetBtn = mkBtn(fScroll, "FunPackReset", fw - 50, 249, 50, 21, Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), "Reset", 8.5)
		F.packSyncBtn = mkBtn(fScroll, "FunPackSync", 0, 274, fw, 21, T.btnIce, T.textInk, "Fetch Roblox Catalog Packs", 8.5)

		F.packStatusLbl = Instance.new("TextLabel")
		F.packStatusLbl.Position = UDim2.fromOffset(2, 299)
		F.packStatusLbl.Size = UDim2.fromOffset(fw - 4, 15)
		F.packStatusLbl.BackgroundTransparency = 1
		F.packStatusLbl.Font = Enum.Font.GothamMedium
		F.packStatusLbl.TextSize = 8
		F.packStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
		F.packStatusLbl.TextTruncate = Enum.TextTruncate.AtEnd
		F.packStatusLbl.TextColor3 = T.textSub
		F.packStatusLbl.Text = "Select or paste an R15 Animation Pack ID."
		F.packStatusLbl.ZIndex = 7
		F.packStatusLbl.Parent = fScroll

		F.animNoteLbl = Instance.new("TextLabel")
		F.animNoteLbl.Position = UDim2.fromOffset(2, 316)
		F.animNoteLbl.Size = UDim2.fromOffset(fw - 4, 14)
		F.animNoteLbl.BackgroundTransparency = 1
		F.animNoteLbl.Font = Enum.Font.GothamMedium
		F.animNoteLbl.TextSize = 7.5
		F.animNoteLbl.TextXAlignment = Enum.TextXAlignment.Left
		F.animNoteLbl.TextColor3 = T.textSub
		F.animNoteLbl.Text = "Uses official Roblox R15 IDs & Bundle Details API."
		F.animNoteLbl.ZIndex = 7
		F.animNoteLbl.Parent = fScroll

		F.savedOrigAnims = nil
		F.activePack = nil

		function F.snapshotAnimate(animScript)
			if F.savedOrigAnims then return end
			local snap = {}
			local function cap(folder, child, key)
				local fObj = animScript:FindFirstChild(folder)
				local cObj = fObj and fObj:FindFirstChild(child)
				if cObj and cObj:IsA("Animation") then snap[key] = cObj.AnimationId end
			end
			cap("run", "RunAnim", "run")
			cap("walk", "WalkAnim", "walk")
			cap("jump", "JumpAnim", "jump")
			cap("idle", "Animation1", "idle1")
			cap("idle", "Animation2", "idle2")
			cap("fall", "FallAnim", "fall")
			cap("swim", "Swim", "swim")
			cap("swimidle", "SwimIdle", "swimidle")
			cap("climb", "ClimbAnim", "climb")
			F.savedOrigAnims = snap
		end

		function F.applyPackToChar(char, pack)
			if not char or not pack then return false end
			local hum = char:FindFirstChildOfClass("Humanoid")
			if not hum then return false end
			if hum.RigType ~= Enum.HumanoidRigType.R15 then
				F.packStatusLbl.Text = "R15 rig required for packs."
				return false
			end
			local animScript = char:FindFirstChild("Animate")
			if not animScript then
				F.packStatusLbl.Text = "Animate script not found."
				return false
			end
			F.snapshotAnimate(animScript)
			local ok = pcall(function()
				local animator = hum:FindFirstChildOfClass("Animator")
				if animator then
					for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
						tr:Stop(0)
					end
				end
				local function setSlot(folder, child, id)
					if not id then return end
					local fObj = animScript:FindFirstChild(folder)
					local cObj = fObj and fObj:FindFirstChild(child)
					if cObj and cObj:IsA("Animation") then
						cObj.AnimationId = tostring(id):find("rbxassetid://") and id or ("rbxassetid://" .. id)
					end
				end
				setSlot("run", "RunAnim", pack.run)
				setSlot("walk", "WalkAnim", pack.walk)
				setSlot("jump", "JumpAnim", pack.jump)
				setSlot("idle", "Animation1", pack.idle1)
				setSlot("idle", "Animation2", pack.idle2)
				setSlot("fall", "FallAnim", pack.fall)
				setSlot("swim", "Swim", pack.swim)
				setSlot("swimidle", "SwimIdle", pack.swimidle)
				setSlot("climb", "ClimbAnim", pack.climb)
				animScript.Disabled = true
				task.defer(function()
					if animScript and animScript.Parent then animScript.Disabled = false end
				end)
			end)
			return ok
		end

		function F.buildPackFromBundleId(rawInput)
			local numStr = tostring(rawInput or ""):match("%d+")
			local idNum = tonumber(numStr)
			if not idNum then return nil, "Invalid ID." end
			local okB, info = pcall(function()
				return game:GetService("AssetService"):GetBundleDetailsAsync(idNum)
			end)
			if okB and info and info.Items then
				local p = { name = info.Name or ("Pack " .. numStr), bundleId = idNum }
				for _, item in ipairs(info.Items) do
					local n = string.lower(tostring(item.Name or ""))
					local aid = tostring(item.Id or "")
					if aid ~= "" then
						if n:find("swim") and n:find("idle") then p.swimidle = aid
						elseif n:find("swim") then p.swim = aid
						elseif n:find("climb") then p.climb = aid
						elseif n:find("fall") then p.fall = aid
						elseif n:find("jump") then p.jump = aid
						elseif n:find("walk") then p.walk = aid
						elseif n:find("run") then p.run = aid
						elseif n:find("idle") then
							if not p.idle1 then p.idle1 = aid else p.idle2 = aid end
						end
					end
				end
				if p.run or p.walk or p.idle1 then
					if not p.idle2 then p.idle2 = p.idle1 end
					if not p.swimidle then p.swimidle = p.swim end
					return p, nil
				end
				return nil, "Bundle has no R15 animation slots."
			end
			return nil, "Bundle lookup failed (use Bundle ID)."
		end

		function F.applyCustomPack()
			local raw = F.packIdBox.Text
			local numStr = tostring(raw or ""):match("%d+")
			if not numStr then
				F.packStatusLbl.Text = "Enter a valid Bundle ID or URL."
				return
			end
			F.packStatusLbl.Text = "Loading Animation Pack " .. numStr .. "..."
			task.spawn(function()
				local pack, err = F.buildPackFromBundleId(raw)
				if not pack then
					F.packStatusLbl.Text = tostring(err or "Failed to load pack.")
					return
				end
				F.activePack = pack
				F.packDropBtn.Text = pack.name .. " ▼"
				local char = getChar()
				if F.applyPackToChar(char, pack) then
					F.packStatusLbl.Text = "Applied: " .. pack.name .. " (Catalog)"
				end
			end)
		end

		F.packApplyBtn.MouseButton1Click:Connect(F.applyCustomPack)
		F.packIdBox.FocusLost:Connect(function(enterPressed)
			if enterPressed then F.applyCustomPack() end
		end)

		F.packResetBtn.MouseButton1Click:Connect(function()
			F.activePack = nil
			F.packDropBtn.Text = "Animation Packs (" .. #funAnimPacks .. ") ▼"
			local char = getChar()
			if char and F.savedOrigAnims then
				F.applyPackToChar(char, F.savedOrigAnims)
				F.packStatusLbl.Text = "Reset to default R15 animations."
			else
				F.packStatusLbl.Text = "Already using default animations."
			end
		end)

		game:GetService("Players").LocalPlayer.CharacterAdded:Connect(function(char)
			F.savedOrigAnims = nil
			if F.activePack then
				task.wait(0.8)
				F.applyPackToChar(char, F.activePack)
			end
		end)

		-- Floating scrollable dropdown popups for Songs, Emotes & Run Styles
		local funMenus = {}
		local function buildFunDropdown(name, titleText, items, onPick)
			local box = Instance.new("Frame")
			box.Name = name
			box.Position = UDim2.fromOffset(cx, by + bh + 4)
			box.Size = UDim2.fromOffset(iw, 138)
			box.BackgroundColor3 = T.pillBg
			box.BorderSizePixel = 0
			box.Visible = false
			box.ClipsDescendants = true
			box.ZIndex = 24
			box.Parent = mf
			round(box, 7)
			local bStr = stroke(box, T.borderFocus, 1, 0.15)

			local hdr = Instance.new("TextLabel")
			hdr.Position = UDim2.fromOffset(8, 3)
			hdr.Size = UDim2.fromOffset(iw - 34, 16)
			hdr.BackgroundTransparency = 1
			hdr.Font = Enum.Font.GothamBold
			hdr.TextSize = 8
			hdr.TextXAlignment = Enum.TextXAlignment.Left
			hdr.TextColor3 = T.textSub
			hdr.Text = titleText
			hdr.ZIndex = 25
			hdr.Parent = box

			local xBtn = mkBtn(box, name .. "Close", iw - 22, 2, 18, 16, T.btnSky, T.textInk, "×", 10)
			xBtn.ZIndex = 25
			xBtn.MouseButton1Click:Connect(function() box.Visible = false end)

			local list = Instance.new("ScrollingFrame")
			list.Position = UDim2.fromOffset(4, 20)
			list.Size = UDim2.fromOffset(iw - 8, 114)
			list.BackgroundTransparency = 1
			list.BorderSizePixel = 0
			list.ScrollingDirection = Enum.ScrollingDirection.Y
			list.ScrollBarThickness = 4
			list.ScrollBarImageColor3 = T.borderFocus
			list.CanvasSize = UDim2.fromOffset(0, #items * 21)
			list.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
			list.ZIndex = 25
			list.Parent = box

			local rowBtns = {}
			for idx, item in ipairs(items) do
				local dispText = item[1]
				local rb = Instance.new("TextButton")
				rb.Position = UDim2.fromOffset(0, (idx - 1) * 21)
				rb.Size = UDim2.fromOffset(iw - 14, 19)
				rb.BackgroundColor3 = (idx % 2 == 0) and T.btnSky or T.pillBg
				rb.TextColor3 = T.textInk
				rb.Font = Enum.Font.GothamMedium
				rb.TextSize = 8
				rb.TextXAlignment = Enum.TextXAlignment.Left
				rb.TextTruncate = Enum.TextTruncate.AtEnd
				rb.Text = "  " .. dispText
				rb.BorderSizePixel = 0
				rb.AutoButtonColor = true
				rb.ZIndex = 25
				rb.Parent = list
				round(rb, 4)
				rb.MouseButton1Click:Connect(function()
					box.Visible = false
					onPick(item)
				end)
				table.insert(rowBtns, rb)
			end

			table.insert(funMenus, {box = box, hdr = hdr, bStr = bStr, rowBtns = rowBtns})
			return box
		end

		local songItems = {}
		for _, s in ipairs(funSongs) do
			table.insert(songItems, {s[1] .. "  (" .. s[2] .. ")", s[1], s[2]})
		end
		local emoteItems = {}
		for _, e in ipairs(funEmotes) do
			table.insert(emoteItems, {e[1] .. "  (" .. e[2] .. ")", e[1], e[2]})
		end
		F.packItems = {}
		function F.rebuildPackItems()
			table.clear(F.packItems)
			for _, p in ipairs(funAnimPacks) do
				local idTxt = p.run or (p.bundleId and ("Bundle " .. tostring(p.bundleId))) or ""
				table.insert(F.packItems, {p.name .. (idTxt ~= "" and ("  (" .. idTxt .. ")") or ""), p})
			end
		end
		F.rebuildPackItems()

		local funSongMenu = buildFunDropdown("FunSongMenu", "Select Song (" .. #funSongs .. ")", songItems, function(it)
			idBox.Text = it[3]
			songDropBtn.Text = it[2] .. " ▼"
			playFunSound(it[2])
		end)

		local function pickEmoteEntry(it)
			animBox.Text = it[3]
			animDropBtn.Text = it[2] .. " ▼"
			playFunAnim(it[2])
		end
		local funAnimMenu = buildFunDropdown("FunAnimMenu", "Select Emote (" .. #funEmotes .. ")", emoteItems, pickEmoteEntry)

		F.emoteSynced = false
		F.emoteSyncBtn.MouseButton1Click:Connect(function()
			if F.emoteSynced then
				animStatusLbl.Text = "Already synced (" .. #funEmotes .. " emotes)."
				return
			end
			animStatusLbl.Text = "Fetching Roblox Catalog emotes..."
			task.spawn(function()
				local okS, pagesObj = pcall(function()
					local aes = game:GetService("AvatarEditorService")
					local params = CatalogSearchParams.new()
					params.SalesTypeFilter = Enum.SalesTypeFilter.All
					params.AssetTypes = { Enum.AvatarAssetType.EmoteAnimation }
					params.Limit = 30
					return aes:SearchCatalog(params)
				end)
				if not okS or not pagesObj then
					animStatusLbl.Text = "Catalog API restricted in this game."
					return
				end
				local existing = {}
				for _, e in ipairs(funEmotes) do existing[tostring(e[2])] = true end
				local added = 0
				for page = 1, 5 do
					local okP, batch = pcall(function() return pagesObj:GetCurrentPage() end)
					if okP and type(batch) == "table" then
						for _, item in ipairs(batch) do
							local idStr = tostring(item.Id or "")
							local nm = tostring(item.Name or "")
							if idStr ~= "" and nm ~= "" and not existing[idStr] and (item.ItemType == nil or item.ItemType == "Asset") then
								existing[idStr] = true
								table.insert(funEmotes, {nm, idStr})
								added += 1
							end
						end
					end
					if pagesObj.IsFinished then break end
					animStatusLbl.Text = "Fetched " .. tostring(added) .. " emotes (p" .. tostring(page) .. "/5)..."
					local okNext = pcall(function() pagesObj:AdvanceToNextPageAsync() end)
					if not okNext then break end
				end
				if added > 0 then
					F.emoteSynced = true
					table.clear(emoteItems)
					for _, e in ipairs(funEmotes) do
						table.insert(emoteItems, {e[1] .. "  (" .. e[2] .. ")", e[1], e[2]})
					end
					funAnimMenu:Destroy()
					funAnimMenu = buildFunDropdown("FunAnimMenu", "Select Emote (" .. #funEmotes .. ")", emoteItems, pickEmoteEntry)
					animDropBtn.Text = "Emotes (" .. #funEmotes .. ") ▼"
					animStatusLbl.Text = "Added " .. tostring(added) .. " emotes from Roblox Catalog!"
				else
					F.emoteSynced = true
					animStatusLbl.Text = "No new catalog emotes returned."
				end
			end)
		end)

		function F.pickPackEntry(it)
			local pack = it[2]
			if pack.bundleId and not (pack.run or pack.walk or pack.idle1) then
				F.packStatusLbl.Text = "Loading " .. pack.name .. "..."
				task.spawn(function()
					local loaded, err = F.buildPackFromBundleId(pack.bundleId)
					if not loaded then
						F.packStatusLbl.Text = tostring(err or "Bundle load failed.")
						return
					end
					pack.run, pack.walk, pack.jump, pack.idle1, pack.idle2 = loaded.run, loaded.walk, loaded.jump, loaded.idle1, loaded.idle2
					pack.fall, pack.swim, pack.swimidle, pack.climb = loaded.fall, loaded.swim, loaded.swimidle, loaded.climb
					F.activePack = pack
					F.packDropBtn.Text = pack.name .. " ▼"
					if F.applyPackToChar(getChar(), pack) then
						F.packStatusLbl.Text = "Applied: " .. pack.name .. " (Catalog)"
					end
				end)
				return
			end
			F.activePack = pack
			F.packDropBtn.Text = pack.name .. " ▼"
			if F.applyPackToChar(getChar(), pack) then
				F.packStatusLbl.Text = "Applied: " .. pack.name .. " (R15)"
			end
		end

		F.funPackMenu = buildFunDropdown("FunPackMenu", "Select R15 Animation Pack (" .. #funAnimPacks .. ")", F.packItems, F.pickPackEntry)

		F.catalogSynced = false
		F.packSyncing = false
		F.packSyncBtn.MouseButton1Click:Connect(function()
			if F.packSyncing then return end
			F.packSyncing = true
			F.packStatusLbl.Text = "Searching Roblox Catalog packs..."
			task.spawn(function()
				local aes = game:GetService("AvatarEditorService")
				local function queryPacks(keyword, useSalesFilter)
					return pcall(function()
						local params = CatalogSearchParams.new()
						params.BundleTypes = { Enum.BundleType.AvatarAnimations }
						params.Limit = 30
						if useSalesFilter then
							params.SalesTypeFilter = Enum.SalesTypeFilter.All
							pcall(function() params.IncludeOffSale = true end)
							pcall(function() params.SortType = Enum.CatalogSortType.Bestselling end)
						end
						if keyword and keyword ~= "" then
							params.SearchKeyword = keyword
						end
						return aes:SearchCatalog(params)
					end)
				end

				local existingId, existingName = {}, {}
				for _, p in ipairs(funAnimPacks) do
					if p.bundleId then existingId[tostring(p.bundleId)] = true end
					if p.name then existingName[string.lower(p.name)] = true end
				end

				local added = 0
				local anyOk = false
				local lastErr = nil

				local function drainPages(pagesObj, maxPages, tag)
					for page = 1, maxPages do
						local okP, batch = pcall(function() return pagesObj:GetCurrentPage() end)
						if okP and type(batch) == "table" then
							for _, item in ipairs(batch) do
								local bid = tonumber(item.Id)
								local rawNm = tostring(item.Name or "")
								local nm = rawNm:gsub("%s*Animation Pack%s*", ""):gsub("%s*Animation Package%s*", "")
								nm = nm:gsub("^%s+", ""):gsub("%s+$", "")
								if nm == "" then nm = rawNm end
								local idKey = bid and tostring(bid) or ""
								local nmKey = string.lower(nm)
								if bid and nm ~= "" and not existingId[idKey] then
									if existingName[nmKey] then
										nm = nm .. " (" .. idKey .. ")"
									end
									existingId[idKey] = true
									existingName[string.lower(nm)] = true
									table.insert(funAnimPacks, { name = nm, bundleId = bid })
									added += 1
								end
							end
						end
						if pagesObj.IsFinished then break end
						F.packStatusLbl.Text = "Syncing " .. tag .. " (" .. tostring(added) .. " added, p" .. tostring(page) .. "/" .. tostring(maxPages) .. ")..."
						local okNext = pcall(function() pagesObj:AdvanceToNextPageAsync() end)
						if not okNext then break end
					end
				end

				-- Pass 1: Same SalesTypeFilter.All + pagination pattern as working Emote Sync
				local ok1, p1 = queryPacks("", true)
				if ok1 and p1 then
					anyOk = true
					drainPages(p1, 5, "Catalog")
				else
					lastErr = p1
				end

				-- Pass 2: Fallback without SalesTypeFilter/SortType if Pass 1 failed or returned nothing
				if added == 0 then
					local ok2, p2 = queryPacks("Animation", false)
					if ok2 and p2 then
						anyOk = true
						drainPages(p2, 3, "Retry")
					else
						lastErr = p2 or lastErr
					end
				end

				F.packSyncing = false
				if not anyOk then
					F.packStatusLbl.Text = "Catalog blocked: " .. tostring(lastErr or "use Bundle ID")
					return
				end

				if added > 0 then
					F.catalogSynced = true
					F.rebuildPackItems()
					if F.funPackMenu then F.funPackMenu:Destroy() end
					F.funPackMenu = buildFunDropdown("FunPackMenu", "Select R15 Animation Pack (" .. #funAnimPacks .. ")", F.packItems, F.pickPackEntry)
					F.packDropBtn.Text = "Animation Packs (" .. #funAnimPacks .. ") ▼"
					F.packStatusLbl.Text = "Added " .. tostring(added) .. " packs (" .. tostring(#funAnimPacks) .. " total)!"
				else
					F.packStatusLbl.Text = "No new packs found (total " .. tostring(#funAnimPacks) .. ")."
				end
			end)
		end)

		local function hideAllFunMenus()
			funSongMenu.Visible = false
			funAnimMenu.Visible = false
			F.funPackMenu.Visible = false
		end

		songDropBtn.MouseButton1Click:Connect(function()
			local v = not funSongMenu.Visible
			hideAllFunMenus()
			funSongMenu.Visible = v
		end)
		animDropBtn.MouseButton1Click:Connect(function()
			local v = not funAnimMenu.Visible
			hideAllFunMenus()
			funAnimMenu.Visible = v
		end)
		F.packDropBtn.MouseButton1Click:Connect(function()
			local v = not F.funPackMenu.Visible
			hideAllFunMenus()
			F.funPackMenu.Visible = v
		end)

		fScroll:GetPropertyChangedSignal("Visible"):Connect(function()
			if not fScroll.Visible then hideAllFunMenus() end
		end)

		table.insert(scrollThemeUpdaters, function()
			local d = Hub.darkTheme
			idBox.BackgroundColor3 = d and Color3.fromRGB(30, 41, 59) or T.pillBg
			idBox.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
			volLbl.BackgroundColor3 = d and Color3.fromRGB(30, 41, 59) or T.pillBg
			volLbl.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
			statusLbl.TextColor3 = d and Color3.fromRGB(148, 175, 214) or T.textSub
			emoteHdr.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
			animBox.BackgroundColor3 = d and Color3.fromRGB(30, 41, 59) or T.pillBg
			animBox.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
			spdLbl.BackgroundColor3 = d and Color3.fromRGB(30, 41, 59) or T.pillBg
			spdLbl.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
			animStatusLbl.TextColor3 = d and Color3.fromRGB(148, 175, 214) or T.textSub
			F.packHdr.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
			F.packIdBox.BackgroundColor3 = d and Color3.fromRGB(30, 41, 59) or T.pillBg
			F.packIdBox.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
			F.packStatusLbl.TextColor3 = d and Color3.fromRGB(148, 175, 214) or T.textSub
			F.animNoteLbl.TextColor3 = d and Color3.fromRGB(120, 148, 188) or T.textSub
			local dropBg = d and Color3.fromRGB(35, 49, 71) or T.btnSky
			local dropFg = d and Color3.fromRGB(235, 243, 255) or T.textInk
			songDropBtn.BackgroundColor3 = dropBg; songDropBtn.TextColor3 = dropFg
			animDropBtn.BackgroundColor3 = dropBg; animDropBtn.TextColor3 = dropFg
			F.packDropBtn.BackgroundColor3 = dropBg; F.packDropBtn.TextColor3 = dropFg
			for _, m in ipairs(funMenus) do
				m.box.BackgroundColor3 = d and Color3.fromRGB(20, 29, 44) or T.pillBg
				m.hdr.TextColor3 = d and Color3.fromRGB(148, 175, 214) or T.textSub
				if m.bStr then m.bStr.Color = d and Color3.fromRGB(70, 140, 235) or T.borderFocus end
				for idx, rb in ipairs(m.rowBtns) do
					rb.BackgroundColor3 = d
						and ((idx % 2 == 0) and Color3.fromRGB(30, 42, 62) or Color3.fromRGB(23, 33, 50))
						or ((idx % 2 == 0) and T.btnSky or T.pillBg)
					rb.TextColor3 = d and Color3.fromRGB(230, 240, 255) or T.textInk
				end
			end
			refreshLoopBtn()
		end)

		-- Save ID section (Button opens inline form: Title + ID below + Save/Cancel + saved list)
		if Hub.loadFunSavedIds then Hub.loadFunSavedIds() else Hub.funSavedIds = Hub.funSavedIds or {} end
		local svBaseItems = {}
		for _, ch in ipairs(fScroll:GetChildren()) do
			if ch:IsA("GuiObject") then table.insert(svBaseItems, { o = ch, origY = ch.Position.Y.Offset, origYS = ch.Position.Y.Scale }) end
		end
		local svOpenBtn = mkBtn(fScroll, "FunSaveIdToggle", 0, 0, fw, 22, T.btnSkyDeep, T.textInk, "Save ID", 9)
		local svForm = Instance.new("Frame")
		svForm.Name = "FunSaveIdForm"
		svForm.Position = UDim2.fromOffset(0, 26)
		svForm.Size = UDim2.fromOffset(fw, 74)
		svForm.BackgroundColor3 = T.pillBg
		svForm.BorderSizePixel = 0
		svForm.ZIndex = 7
		svForm.Visible = false
		svForm.Parent = fScroll
		round(svForm, 7) stroke(svForm, T.borderFocus, 0.9, 0.15)
		local svTitleBox = mkBox(svForm, "FunSaveTitle", 4, 4, fw - 8, 20, "", 8.5)
		svTitleBox.PlaceholderText = "Title..."
		svTitleBox.TextXAlignment = Enum.TextXAlignment.Left
		local svIdBox = mkBox(svForm, "FunSaveIdVal", 4, 27, fw - 8, 20, "", 8.5)
		svIdBox.PlaceholderText = "Enter ID (Sound / Animation / Bundle)..."
		svIdBox.TextXAlignment = Enum.TextXAlignment.Left
		local svHalf = math.floor((fw - 12) / 2)
		local svConfirmBtn = mkBtn(svForm, "FunSaveConfirm", 4, 50, svHalf, 20, T.btnActive, T.textLight, "Save", 8.5)
		local svCancelBtn = mkBtn(svForm, "FunSaveCancel", 8 + svHalf, 50, fw - 12 - svHalf, 20, T.btnIce, T.textInk, "Cancel", 8.5)
		local svListFrame = Instance.new("Frame")
		svListFrame.Name = "FunSavedList"
		svListFrame.Position = UDim2.fromOffset(0, 368)
		svListFrame.Size = UDim2.fromOffset(fw, 0)
		svListFrame.BackgroundTransparency = 1
		svListFrame.BorderSizePixel = 0
		svListFrame.ZIndex = 7
		svListFrame.Parent = fScroll
		local function rebuildSavedIds()
			for _, ch in ipairs(svListFrame:GetChildren()) do ch:Destroy() end
			local listY = svForm.Visible and 104 or 26
			svListFrame.Position = UDim2.fromOffset(0, listY)
			local y = 0
			for idx, entry in ipairs(Hub.funSavedIds) do
				local row = Instance.new("Frame")
				row.Position = UDim2.fromOffset(0, y)
				row.Size = UDim2.fromOffset(fw, 22)
				row.BackgroundColor3 = T.pillBg
				row.BorderSizePixel = 0
				row.ZIndex = 7
				row.Parent = svListFrame
				round(row, 6) stroke(row, T.borderSoft, 0.75, 0.2)
				local txt = Instance.new("TextLabel")
				txt.Position = UDim2.fromOffset(6, 0)
				txt.Size = UDim2.fromOffset(fw - 72, 22)
				txt.BackgroundTransparency = 1
				txt.Font = Enum.Font.GothamBold
				txt.TextSize = 8
				txt.TextXAlignment = Enum.TextXAlignment.Left
				txt.TextTruncate = Enum.TextTruncate.AtEnd
				txt.TextColor3 = T.textInk
				txt.Text = string.format("%s • %s", tostring(entry.title), tostring(entry.id))
				txt.ZIndex = 8
				txt.Parent = row
				local cBtn = mkBtn(row, "SvCp" .. idx, fw - 62, 2, 36, 18, T.btnSky, T.textInk, "Copy", 7.5)
				cBtn.ZIndex = 8
				local dBtn = mkBtn(row, "SvDel" .. idx, fw - 23, 2, 20, 18, Color3.fromRGB(254, 226, 226), Color3.fromRGB(153, 27, 27), "X", 8)
				dBtn.ZIndex = 8
				cBtn.Activated:Connect(function()
					Hub.copyText(tostring(entry.id))
					cBtn.Text = "OK"
					task.delay(1.2, function() if cBtn and cBtn.Parent then cBtn.Text = "Copy" end end)
				end)
				dBtn.Activated:Connect(function()
					table.remove(Hub.funSavedIds, idx)
					if Hub.saveFunSavedIds then Hub.saveFunSavedIds() end
					rebuildSavedIds()
				end)
				y = y + 25
			end
			svListFrame.Size = UDim2.fromOffset(fw, y)
			local pushY = listY + y + 6
			for _, it in ipairs(svBaseItems) do
				if it.o and it.o.Parent then
					it.o.Position = UDim2.new(it.o.Position.X.Scale, it.o.Position.X.Offset, it.origYS, it.origY + pushY)
				end
			end
			fScroll.CanvasSize = UDim2.fromOffset(0, pushY + 344)
			if scrollHints[fScroll] then scrollHints[fScroll]() end
		end
		svOpenBtn.Activated:Connect(function()
			svForm.Visible = not svForm.Visible
			svOpenBtn.Text = svForm.Visible and "Save ID ▲" or "Save ID"
			rebuildSavedIds()
		end)
		svCancelBtn.Activated:Connect(function()
			svForm.Visible = false
			svOpenBtn.Text = "Save ID"
			rebuildSavedIds()
		end)
		svConfirmBtn.Activated:Connect(function()
			local title = tostring(svTitleBox.Text or ""):match("^%s*(.-)%s*$")
			local idVal = tostring(svIdBox.Text or ""):match("^%s*(.-)%s*$")
			if idVal == "" then return end
			if title == "" then title = "ID #" .. tostring(#Hub.funSavedIds + 1) end
			table.insert(Hub.funSavedIds, 1, { title = title, id = idVal })
			local okFile = Hub.saveFunSavedIds and Hub.saveFunSavedIds() or false
			svTitleBox.Text = ""
			svIdBox.Text = ""
			svForm.Visible = false
			svOpenBtn.Text = okFile and "Saved to Config!" or "Saved (Session)"
			task.delay(1.8, function()
				if svOpenBtn and svOpenBtn.Parent and not svForm.Visible then svOpenBtn.Text = "Save ID" end
			end)
			rebuildSavedIds()
		end)
		rebuildSavedIds()
	end

	do
		pages.Note = mkPage("NotePage")
		local nw = iw

		local noteBox = Instance.new("TextBox")
		noteBox.Name = "NoteInput"
		noteBox.Position = UDim2.fromOffset(0, 0)
		noteBox.Size = UDim2.fromOffset(nw - 50, 22)
		noteBox.BackgroundColor3 = T.pillBg
		noteBox.TextColor3 = T.textInk
		noteBox.PlaceholderColor3 = T.textSub
		noteBox.PlaceholderText = "Write a note..."
		noteBox.ClearTextOnFocus = false
		noteBox.Font = Enum.Font.GothamBold
		noteBox.TextSize = 8.5
		noteBox.Text = ""
		noteBox.TextXAlignment = Enum.TextXAlignment.Left
		noteBox.BorderSizePixel = 0
		noteBox.ZIndex = 7
		noteBox.Parent = pages.Note
		round(noteBox, 6)
		local noteBoxStroke = stroke(noteBox, T.borderSoft, 0.85, 0.2)
		local notePad = Instance.new("UIPadding", noteBox)
		notePad.PaddingLeft = UDim.new(0, 6)
		notePad.PaddingRight = UDim.new(0, 4)

		local createBtn = mkBtn(pages.Note, "NoteCreate", nw - 46, 0, 46, 22, T.btnActive, T.textLight, "Create", 8.5)

		local noteList = Instance.new("ScrollingFrame")
		noteList.Name = "NoteList"
		noteList.Position = UDim2.fromOffset(0, 25)
		noteList.Size = UDim2.fromOffset(nw, bh - 25)
		noteList.BackgroundTransparency = 1
		noteList.BorderSizePixel = 0
		noteList.ScrollingDirection = Enum.ScrollingDirection.Y
		noteList.ScrollBarThickness = 3
		noteList.ScrollBarImageColor3 = T.borderFocus
		noteList.ScrollBarImageTransparency = 0.2
		noteList.CanvasSize = UDim2.fromOffset(0, 0)
		noteList.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
		noteList.ZIndex = 7
		noteList.Parent = pages.Note

		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Position = UDim2.fromOffset(4, 12)
		emptyLbl.Size = UDim2.fromOffset(nw - 8, 22)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.GothamMedium
		emptyLbl.TextSize = 8
		emptyLbl.TextColor3 = T.textSub
		emptyLbl.Text = "No notes yet. Type above and press Create."
		emptyLbl.ZIndex = 7
		emptyLbl.Parent = noteList

		local renderNotes
		renderNotes = function()
			for _, ch in ipairs(noteList:GetChildren()) do
				if ch:IsA("Frame") and ch.Name:sub(1, 8) == "NoteRow_" then
					ch:Destroy()
				end
			end
			local notes = Hub.notes or {}
			local d = Hub.darkTheme
			emptyLbl.Visible = (#notes == 0)
			emptyLbl.TextColor3 = d and Color3.fromRGB(148, 175, 214) or T.textSub
			local y = 0
			for idx, item in ipairs(notes) do
				local txt = (typeof(item) == "table") and tostring(item.text or "") or tostring(item)
				local row = Instance.new("Frame")
				row.Name = "NoteRow_" .. idx
				row.Position = UDim2.fromOffset(0, y)
				row.Size = UDim2.fromOffset(nw - 5, 22)
				row.BackgroundColor3 = d and Color3.fromRGB(28, 39, 57) or T.pillBg
				row.BorderSizePixel = 0
				row.ZIndex = 7
				row.Parent = noteList
				round(row, 5)
				stroke(row, d and Color3.fromRGB(60, 82, 115) or T.borderSoft, 0.8, 0.25)

				local lbl = Instance.new("TextLabel")
				lbl.Position = UDim2.fromOffset(6, 0)
				lbl.Size = UDim2.fromOffset(nw - 68, 22)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.GothamMedium
				lbl.TextSize = 8
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.TextColor3 = d and Color3.fromRGB(232, 241, 255) or T.textInk
				lbl.Text = txt
				lbl.ZIndex = 8
				lbl.Parent = row

				local cBtn = mkBtn(row, "NoteCopy_" .. idx, nw - 60, 2, 34, 18, d and Color3.fromRGB(37, 56, 86) or T.btnSky, d and Color3.fromRGB(230, 242, 255) or T.textInk, "Copy", 7.5)
				cBtn.ZIndex = 8
				cBtn.MouseButton1Click:Connect(function()
					Hub.copyText(txt)
					cBtn.Text = "OK!"
					task.delay(0.8, function()
						if cBtn and cBtn.Parent then cBtn.Text = "Copy" end
					end)
				end)

				local delBtn = mkBtn(row, "NoteDel_" .. idx, nw - 24, 2, 18, 18, Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), "×", 10)
				delBtn.ZIndex = 8
				delBtn.MouseButton1Click:Connect(function()
					table.remove(Hub.notes, idx)
					Hub.saveNotes()
					renderNotes()
				end)

				y = y + 25
			end
			noteList.CanvasSize = UDim2.fromOffset(0, math.max(0, y))
		end

		local function addNote()
			local raw = (noteBox.Text or ""):match("^%s*(.-)%s*$")
			if raw == "" then return end
			table.insert(Hub.notes, 1, {text = raw, ts = os.time()})
			noteBox.Text = ""
			Hub.saveNotes()
			renderNotes()
		end

		createBtn.MouseButton1Click:Connect(addNote)
		noteBox.FocusLost:Connect(function(ep) if ep then addNote() end end)

		Hub.loadNotes()
		renderNotes()

		table.insert(scrollThemeUpdaters, function()
			local d = Hub.darkTheme
			noteBox.BackgroundColor3 = d and Color3.fromRGB(30, 41, 59) or T.pillBg
			noteBox.TextColor3 = d and Color3.fromRGB(235, 243, 255) or T.textInk
			if noteBoxStroke then noteBoxStroke.Color = d and Color3.fromRGB(70, 96, 134) or T.borderSoft end
			renderNotes()
		end)
	end

	-- Scrollable Util Tab
	local uScroll = Instance.new("ScrollingFrame")
	uScroll.Name, uScroll.Position, uScroll.Size, uScroll.BackgroundTransparency, uScroll.BorderSizePixel, uScroll.ZIndex, uScroll.Visible, uScroll.Parent =
		"UtilPage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
	uScroll.ScrollingDirection, uScroll.ScrollBarThickness, uScroll.ScrollBarImageColor3, uScroll.ScrollBarImageTransparency, uScroll.CanvasSize, uScroll.ElasticBehavior =
		Enum.ScrollingDirection.Y, 0, T.borderFocus, 0.06, UDim2.fromOffset(0, 368), Enum.ElasticBehavior.WhenScrollable
	pages.Util = uScroll
	attachScrollHint(uScroll)

	local uw = iw - 6
	local uw2 = math.floor((uw - 4) / 2)
	local uw3 = math.floor((uw - 6) / 3)
	local uw4 = math.floor((uw - 9) / 4)

	-- Row 1: World Gravity (Lighting & Time moved to Visual; FPS Boost & Reset GFX moved to Boost)
	Hub.ui.gravMinBtn = mkBtn(uScroll, "GravMin", 0, 0, 28, 21, T.btnSky, T.textInk, "-", 12)
	Hub.ui.gravBox = mkBox(uScroll, "GravBox", 31, 0, uw - 118, 21, Hub.gravityVal, 9.5)
	Hub.ui.gravMaxBtn = mkBtn(uScroll, "GravMax", uw - 84, 0, 28, 21, T.btnSkyDeep, T.textInk, "+", 12)
	Hub.ui.gravResetBtn = mkBtn(uScroll, "GravReset", uw - 53, 0, 53, 21, T.btnIce, T.textInk, "Gravity Reset", 8.5)

	-- Row 2: Audio Mute
	Hub.ui.muteBtn = mkBtn(uScroll, "MuteAudio", 0, 24, uw, 21, T.btnSky, T.textInk, "Mute: OFF", 8.5)

	-- Row 3: Teleport & Copy Position
	Hub.ui.tpPlrBtn = mkBtn(uScroll, "TpPlayer", 0, 48, uw2, 21, T.btnSkyDeep, T.textInk, "Teleport Player", 8.5)
	Hub.ui.copyPosBtn = mkBtn(uScroll, "CopyPos", uw2 + 4, 48, uw - uw2 - 4, 21, T.btnIce, T.textInk, "Copy Position", 8.5)

	-- Row 4: Server & Character
	Hub.ui.rejoinBtn = mkBtn(uScroll, "Rejoin", 0, 72, uw4, 21, T.btnSky, T.textInk, "Rejoin", 8.5)
	Hub.ui.hopBtn = mkBtn(uScroll, "ServerHop", uw4 + 3, 72, uw4, 21, T.btnSky, T.textInk, "Server Hop", 8.5)
	Hub.ui.copyIdBtn = mkBtn(uScroll, "CopyID", (uw4 + 3) * 2, 72, uw4, 21, T.btnIce, T.textInk, "Copy ID", 8)
	Hub.ui.resetBtn = mkBtn(uScroll, "ResetChar", (uw4 + 3) * 3, 72, uw - (uw4 + 3) * 3, 21, Color3.fromRGB(254, 226, 226), Color3.fromRGB(153, 27, 27), "Reset", 8.5)

	-- Row 5: Theme Switch (Ice Glass <-> Midnight)
	Hub.ui.themeBtn = mkBtn(uScroll, "ThemeToggle", 0, 96, uw, 21, T.btnSky, T.textInk, "Theme: Ice Glass", 8.5)

	-- Row 6: Auto Hop at High Memory (MB threshold, default 1800)
	Hub.autoHopMem = Hub.autoHopMem or { enabled = false, limitMb = 1800, hopping = false, acc = 0 }
	Hub.ui.autoHopMemBtn = mkBtn(uScroll, "AutoHopMem", 0, 120, uw - 64, 21, T.btnSkyDeep, T.textInk, "Auto Hop at High Memory: OFF", 7.5)
	Hub.ui.autoHopMemBox = mkBox(uScroll, "AutoHopMemBox", uw - 60, 120, 60, 21, tostring(Hub.autoHopMem.limitMb), 8.5)
	Hub.ui.autoHopMemBox.PlaceholderText = "MB"

	-- Row 7: Draggable Live Performance Monitor HUD (FPS / Ping / Memory)
	Hub.perfHud = Hub.perfHud or { enabled = false, gui = nil, lbl = nil, dot = nil, acc = 0, frames = 0 }
	Hub.ui.perfHudBtn = mkBtn(uScroll, "PerfHudToggle", 0, 144, uw, 21, T.btnSky, T.textInk, "Performance Monitor HUD: OFF", 8.5)

	-- Row 8: Auto Rejoin on Disconnect
	Hub.autoRejoinOn = Hub.autoRejoinOn or false
	Hub.ui.autoRejoinBtn = mkBtn(uScroll, "AutoRejoinToggle", 0, 168, uw, 21, T.btnSkyDeep, T.textInk, "Auto Rejoin on Disconnect: OFF", 8.5)

	-- Row 9: Clean Memory (GC) & Copy Server Link
	Hub.ui.cleanMemBtn = mkBtn(uScroll, "CleanMemory", 0, 192, uw2, 21, T.btnIce, T.textInk, "Clean Memory (GC)", 8.5)
	Hub.ui.copyLinkBtn = mkBtn(uScroll, "CopyServerLink", uw2 + 4, 192, uw - uw2 - 4, 21, T.btnSky, T.textInk, "Copy Server Link", 8.5)

	-- Row 10: Hop Smallest Server (Lowest Player Count)
	Hub.ui.hopSmallBtn = mkBtn(uScroll, "HopSmallest", 0, 216, uw, 21, T.btnSkyDeep, T.textInk, "Hop Smallest Server", 8.5)

	-- Row 11: FPS Cap (0 = Uncapped)
	Hub.ui.fpsCapBox = mkBox(uScroll, "FpsCapBox", 0, 240, 64, 21, "240", 8.5)
	Hub.ui.fpsCapBox.PlaceholderText = "FPS"
	Hub.ui.fpsCapBtn = mkBtn(uScroll, "FpsCapApply", 68, 240, uw - 68, 21, T.btnSky, T.textInk, "Apply FPS Cap (0 = Uncap)", 8.5)

	-- Row 12: Copy Full Server Info (PlaceId / JobId / Players / Ping / Mem)
	Hub.ui.srvInfoBtn = mkBtn(uScroll, "CopySrvInfo", 0, 264, uw, 21, T.btnIce, T.textInk, "Copy Full Server Info", 8.5)

	-- Row 13: Quick Hub Scale Presets (1x / 1.5x / 2x / 2.5x)
	Hub.ui.sc1Btn = mkBtn(uScroll, "Scale1x", 0, 288, uw4, 21, T.btnSky, T.textInk, "1x", 8.5)
	Hub.ui.sc15Btn = mkBtn(uScroll, "Scale15x", uw4 + 3, 288, uw4, 21, T.btnSky, T.textInk, "1.5x", 8.5)
	Hub.ui.sc2Btn = mkBtn(uScroll, "Scale2x", (uw4 + 3) * 2, 288, uw4, 21, T.btnSkyDeep, T.textInk, "2x", 8.5)
	Hub.ui.sc25Btn = mkBtn(uScroll, "Scale25x", (uw4 + 3) * 3, 288, uw - (uw4 + 3) * 3, 21, T.btnSky, T.textInk, "2.5x", 8.5)
	-- Row 14: Master Audio Volume (0-100%)
	Hub.ui.volBox = mkBox(uScroll, "MasterVolBox", 0, 312, 64, 21, "100", 8.5)
	Hub.ui.volBox.PlaceholderText = "0-100"
	Hub.ui.volApplyBtn = mkBtn(uScroll, "MasterVolApply", 68, 312, uw - 68, 21, T.btnSky, T.textInk, "Apply Game Volume (%)", 8.5)
	-- Row 15: Auto Save Cache (enabled by default)
	Hub.ui.autoSaveCacheBtn = mkBtn(uScroll, "AutoSaveCache", 0, 336, uw, 21, T.btnActive, T.textLight, "Auto Save Cache: ON", 8.5)
	Hub.ui.autoSaveCacheBtn.MouseButton1Click:Connect(function()
		Hub.autoSaveCache = not (Hub.autoSaveCache ~= false)
		if Hub.saveUiSelections then Hub.saveUiSelections(true) end
		if Hub.refreshUi then
			Hub.refreshUi()
		else
			Hub.ui.autoSaveCacheBtn.Text = Hub.autoSaveCache and "Auto Save Cache: ON" or "Auto Save Cache: OFF"
		end
	end)

	-- ── MORE TAB: 100 Distinct Benign QoL / Visual / Audio / Camera / HUD / Terrain / Self Features ──
	;(function()
		local mS = Instance.new("ScrollingFrame")
		mS.Name, mS.Position, mS.Size, mS.BackgroundTransparency, mS.BorderSizePixel, mS.ZIndex, mS.Visible, mS.Parent =
			"MorePage", UDim2.fromOffset(cx, by), UDim2.fromOffset(iw, bh), 1, 0, 6, false, mf
		mS.ScrollingDirection, mS.ScrollBarThickness, mS.ScrollBarImageColor3, mS.ScrollBarImageTransparency, mS.CanvasSize, mS.ElasticBehavior =
			Enum.ScrollingDirection.Y, 3, T.borderFocus, 0.2, UDim2.fromOffset(0, 2600), Enum.ElasticBehavior.WhenScrollable
		pages.More = mS
		attachScrollHint(mS)

		Hub.more = Hub.more or {
			origLighting = nil,
			origSounds = {},
			origReverb = nil,
			origChar = {},
			origWater = nil,
			origMats = {},
			origDecals = {},
			origDecor = nil,
			toggles = {},
			huds = {},
			hudState = {
				coords = false, speed = false, alt = false, compass = false, timer = false, pcount = false,
				fps = false, ping = false, clock = false, hp = false, cam = false, grav = false,
			},
			startTime = os.clock(),
			fpsFrames = 0,
			fpsAcc = 0,
			fpsVal = 60,
			deathNotify = false,
			topDown = false,
			chatHidden = false,
			selfGlow = nil,
		}
		local M = Hub.more
		local LightingSvc = game:GetService("Lighting")
		local SoundSvc = game:GetService("SoundService")
		local RunSvc = game:GetService("RunService")
		local StarterGuiSvc = game:GetService("StarterGui")

		local function saveOrigLighting()
			if not M.origLighting then
				M.origLighting = {
					ClockTime = LightingSvc.ClockTime,
					Ambient = LightingSvc.Ambient,
					OutdoorAmbient = LightingSvc.OutdoorAmbient,
					ExposureCompensation = LightingSvc.ExposureCompensation,
					GlobalShadows = LightingSvc.GlobalShadows,
					FogStart = LightingSvc.FogStart,
					FogEnd = LightingSvc.FogEnd,
					FogColor = LightingSvc.FogColor,
				}
			end
		end
		local function saveOrigWater()
			if not M.origWater then
				local t = workspace.Terrain
				M.origWater = {
					WaterColor = t.WaterColor,
					WaterTransparency = t.WaterTransparency,
					WaterReflectance = t.WaterReflectance,
					WaterWaveSize = t.WaterWaveSize,
					WaterWaveSpeed = t.WaterWaveSpeed,
				}
			end
		end
		local function copyTxt(str, btn, okLbl)
			local copied = false
			pcall(function()
				if typeof(setclipboard) == "function" then setclipboard(tostring(str)); copied = true end
			end)
			if btn then
				local old = btn.Text
				btn.Text = copied and (okLbl or "Copied!") or tostring(str):sub(1, 24)
				task.delay(1.1, function() if btn and btn.Parent then btn.Text = old end end)
			end
		end
		local function setColorFX(name, sat, con, tint, enabled)
			local cc = LightingSvc:FindFirstChild(name)
			if enabled then
				if not cc then
					cc = Instance.new("ColorCorrectionEffect")
					cc.Name = name
					cc.Parent = LightingSvc
				end
				cc.Saturation = sat or 0
				cc.Contrast = con or 0
				cc.TintColor = tint or Color3.fromRGB(255, 255, 255)
				cc.Enabled = true
			elseif cc then
				cc:Destroy()
			end
		end
		local function toggleClassEnabled(cls, enabled)
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA(cls) then pcall(function() d.Enabled = enabled end) end
			end
		end
		local function saveAndScaleSounds(fn)
			for _, d in ipairs(game:GetDescendants()) do
				if d:IsA("Sound") then
					if M.origSounds[d] == nil then M.origSounds[d] = d.Volume end
					pcall(fn, d, M.origSounds[d])
				end
			end
		end
		local function setSelfGlow(color)
			local ch = player.Character; if not ch then return end
			local old = ch:FindFirstChild("TerribleOnyxSelfHL")
			if color == nil then
				if old then old:Destroy() end
				M.selfGlow = nil
				return
			end
			if not old then
				old = Instance.new("Highlight")
				old.Name = "TerribleOnyxSelfHL"
				old.FillTransparency = 0.72
				old.Parent = ch
			end
			old.OutlineColor = color
			old.FillColor = color
			M.selfGlow = color
		end
		local function applySelfCharState(ch)
			if not ch then return end
			if M.selfGlow then setSelfGlow(M.selfGlow) end
			if M.toggles.selfGhost or M.toggles.selfSemiClear or M.toggles.selfFF or M.toggles.selfGlass or M.toggles.selfMatNeon or M.toggles.selfPlastic or M.toggles.selfMetal then
				for _, d in ipairs(ch:GetDescendants()) do
					if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
						if M.origChar[d] == nil then M.origChar[d] = { t = d.Transparency, m = d.Material } end
						if M.toggles.selfGhost then d.Transparency = 0.55
						elseif M.toggles.selfSemiClear then d.Transparency = 0.30 end
						if M.toggles.selfFF then d.Material = Enum.Material.ForceField
						elseif M.toggles.selfGlass then d.Material = Enum.Material.Glass
						elseif M.toggles.selfMatNeon then d.Material = Enum.Material.Neon
						elseif M.toggles.selfPlastic then d.Material = Enum.Material.SmoothPlastic
						elseif M.toggles.selfMetal then d.Material = Enum.Material.Metal end
					end
				end
			end
			if M.toggles.hideAcc then
				for _, acc in ipairs(ch:GetChildren()) do
					if acc:IsA("Accessory") then
						for _, bp in ipairs(acc:GetDescendants()) do
							if bp:IsA("BasePart") then bp.LocalTransparencyModifier = 1 end
						end
					end
				end
			end
		end
		if not M.selfRespawnConn then
			M.selfRespawnConn = player.CharacterAdded:Connect(function(ch)
				task.wait(0.4)
				pcall(applySelfCharState, ch)
			end)
			Hub.track(M.selfRespawnConn)
		end
		local function hookDeathForChar(ch)
			if not ch then return end
			local hum = ch:FindFirstChildOfClass("Humanoid") or ch:WaitForChild("Humanoid", 5)
			if hum and not hum:GetAttribute("UniDeathHooked") then
				hum:SetAttribute("UniDeathHooked", true)
				hum.Died:Connect(function()
					local hrp = ch:FindFirstChild("HumanoidRootPart")
					if hrp and M.deathNotify then copyTxt(string.format("%.1f, %.1f, %.1f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z)) end
				end)
			end
		end
		M.hudPos = M.hudPos or {}
		M.hudMeta = M.hudMeta or {}
		M.hudOrder = M.hudOrder or {}
		local function ensureHudGui()
			if M.hudGui and M.hudGui.Parent then return M.hudGui end
			local pg = getGuiParent()
			if not pg then return nil end
			local g = Instance.new("ScreenGui")
			g.Name = "TerribleOnyxMoreHUD"
			g.ResetOnSpawn = false
			g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			g.Parent = pg
			M.hudGui = g
			return g
		end
		local function getNextHudPos(key)
			if M.hudPos[key] then return M.hudPos[key] end
			local slot = 0
			for _, k in ipairs(M.hudOrder) do
				if k == key then break end
				local m = M.hudMeta[k]
				if m and m.pill and m.pill.Visible then slot += 1 end
			end
			return UDim2.fromOffset(14, 48 + slot * 30)
		end
		Hub.resetMoreHudPositions = function()
			M.hudPos = {}
			local slot = 0
			for _, k in ipairs(M.hudOrder) do
				local m = M.hudMeta[k]
				if m and m.pill and m.pill.Parent and m.pill.Visible then
					local target = UDim2.fromOffset(14, 48 + slot * 30)
					m.pill.Position = target
					M.hudPos[k] = target
					slot += 1
				end
			end
		end
		local function makeHudPill(key, initText)
			local g = ensureHudGui()
			if not g then return nil end
			if not table.find(M.hudOrder, key) then table.insert(M.hudOrder, key) end
			local idx = table.find(M.hudOrder, key) or 1
			local pill = Instance.new("Frame")
			pill.Name = "UniHub_Status_" .. tostring(key)
			pill.Position = getNextHudPos(key)
			pill.Size = UDim2.fromOffset(212, 25)
			pill.BackgroundColor3 = Color3.fromRGB(16, 24, 40)
			pill.BackgroundTransparency = 0.12
			pill.BorderSizePixel = 0
			pill.Active = true
			pill.ZIndex = 39
			pill.Parent = g
			round(pill, 12)
			local st = stroke(pill, Color3.fromHSV((idx * 0.08) % 1, 0.85, 1), 1.35, 0.12)
			local stGrad = Instance.new("UIGradient")
			stGrad.Name = "UniRbStrokeGrad"
			stGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHSV((idx * 0.08) % 1, 0.90, 1)),
				ColorSequenceKeypoint.new(0.5, Color3.fromHSV((idx * 0.08 + 0.35) % 1, 0.90, 1)),
				ColorSequenceKeypoint.new(1, Color3.fromHSV((idx * 0.08 + 0.70) % 1, 0.90, 1)),
			})
			stGrad.Parent = st
			-- Subtle top glass highlight line
			local gloss = Instance.new("Frame")
			gloss.Position = UDim2.fromOffset(10, 1)
			gloss.Size = UDim2.new(1, -20, 0, 1)
			gloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			gloss.BackgroundTransparency = 0.78
			gloss.BorderSizePixel = 0
			gloss.ZIndex = 40
			gloss.Parent = pill
			-- Glowing status dot
			local dot = Instance.new("Frame")
			dot.Position = UDim2.fromOffset(9, 8)
			dot.Size = UDim2.fromOffset(8, 8)
			dot.BackgroundColor3 = Color3.fromHSV((idx * 0.08 + 0.25) % 1, 0.85, 1)
			dot.BorderSizePixel = 0
			dot.ZIndex = 40
			dot.Parent = pill
			round(dot, 4)
			-- Readout label
			local lbl = Instance.new("TextLabel")
			lbl.Position = UDim2.fromOffset(23, 0)
			lbl.Size = UDim2.new(1, -42, 1, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.TextSize = 9.8
			lbl.TextColor3 = Color3.fromRGB(235, 245, 255)
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextTruncate = Enum.TextTruncate.AtEnd
			lbl.Text = initText or key
			lbl.ZIndex = 40
			lbl.Parent = pill
			-- Subtle drag grip indicator
			local grip = Instance.new("TextLabel")
			grip.Position = UDim2.new(1, -18, 0, 0)
			grip.Size = UDim2.fromOffset(14, 25)
			grip.BackgroundTransparency = 1
			grip.Font = Enum.Font.GothamBold
			grip.TextSize = 10
			grip.TextColor3 = Color3.fromRGB(160, 185, 220)
			grip.TextTransparency = 0.45
			grip.Text = "⋮⋮"
			grip.ZIndex = 40
			grip.Parent = pill
			-- Smooth PC + Mobile drag (UserInputService)
			local dragging, dragStart, startPos
			pill.InputBegan:Connect(function(inp)
				if Hub.dragLocked then return end
				if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					dragging = true
					dragStart = inp.Position
					startPos = pill.Position
					grip.TextTransparency = 0.05
					pill.BackgroundTransparency = 0.06
				end
			end)
			pill.InputEnded:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					if dragging then
						dragging = false
						M.hudPos[key] = pill.Position
						grip.TextTransparency = 0.45
						pill.BackgroundTransparency = 0.12
					end
				end
			end)
			local uis = game:GetService("UserInputService")
			Hub.track(uis.InputChanged:Connect(function(inp)
				if dragging and pill.Parent and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
					local delta = inp.Position - dragStart
					local np = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
					pill.Position = np
					M.hudPos[key] = np
				end
			end))
			pill.MouseEnter:Connect(function() if not dragging then grip.TextTransparency = 0.15 end end)
			pill.MouseLeave:Connect(function() if not dragging then grip.TextTransparency = 0.45 end end)
			M.huds[key] = lbl
			M.hudMeta[key] = { pill = pill, lbl = lbl, dot = dot, stroke = st, grad = stGrad, grip = grip, idx = idx }
			return lbl
		end
		local function setHudVisible(key, on, initText)
			M.hudState[key] = on
			ensureHudGui()
			if on then
				local m = M.hudMeta[key]
				if not m or not m.pill or not m.pill.Parent then
					makeHudPill(key, initText)
					m = M.hudMeta[key]
				end
				if m and m.pill then
					m.pill.Visible = true
					if not M.hudPos[key] then m.pill.Position = getNextHudPos(key) end
				end
			elseif M.hudMeta[key] and M.hudMeta[key].pill then
				M.hudMeta[key].pill.Visible = false
			end
		end
		local function getCompass(lookVec)
			local ang = math.deg(math.atan2(-lookVec.X, -lookVec.Z))
			if ang < 0 then ang += 360 end
			local dirs = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
			local idx = (math.floor((ang + 22.5) / 45) % 8) + 1
			return string.format("%s (%d°)", dirs[idx], math.floor(ang + 0.5))
		end

		if not M.hudConn then
			M.hudConn = RunSvc.Heartbeat:Connect(function(dt)
				if Hub.unloaded then return end
				M.fpsFrames += 1; M.fpsAcc += dt
				if M.fpsAcc >= 0.4 then
					M.fpsVal = math.floor((M.fpsFrames / M.fpsAcc) + 0.5)
					M.fpsFrames = 0; M.fpsAcc = 0
				end
				local ch = player.Character
				local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
				local hum = ch and ch:FindFirstChildOfClass("Humanoid")
				if M.topDown and hrp and workspace.CurrentCamera then
					local cam = workspace.CurrentCamera
					cam.CameraType = Enum.CameraType.Scriptable
					cam.CFrame = CFrame.new(hrp.Position + Vector3.new(0, 55, 4), hrp.Position)
				end
				if M.hudState.coords and M.huds.coords and hrp then
					M.huds.coords.Text = string.format("Pos: %.0f, %.0f, %.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
				end
				if M.hudState.speed and M.huds.speed and hrp then
					local v = hrp.AssemblyLinearVelocity
					M.huds.speed.Text = string.format("Speed: %.1f st/s", math.sqrt(v.X * v.X + v.Z * v.Z))
				end
				if M.hudState.alt and M.huds.alt and hrp then
					M.huds.alt.Text = string.format("Altitude: %.1f", hrp.Position.Y)
				end
				if M.hudState.compass and M.huds.compass and workspace.CurrentCamera then
					M.huds.compass.Text = "Dir: " .. getCompass(workspace.CurrentCamera.CFrame.LookVector)
				end
				if M.hudState.timer and M.huds.timer then
					local el = math.floor(os.clock() - M.startTime)
					M.huds.timer.Text = string.format("Session: %02d:%02d", math.floor(el / 60), el % 60)
				end
				if M.hudState.pcount and M.huds.pcount then
					M.huds.pcount.Text = string.format("Players: %d / %d", #Players:GetPlayers(), Players.MaxPlayers)
				end
				if M.hudState.fps and M.huds.fps then
					M.huds.fps.Text = string.format("FPS: %d", M.fpsVal)
				end
				if M.hudState.ping and M.huds.ping then
					local pgMs = 0
					pcall(function() pgMs = math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()) end)
					M.huds.ping.Text = string.format("Ping: %d ms", pgMs)
				end
				if M.hudState.clock and M.huds.clock then
					local ct = LightingSvc.ClockTime
					local hh = math.floor(ct)
					local mm = math.floor((ct - hh) * 60)
					M.huds.clock.Text = string.format("Clock: %02d:%02d", hh, mm)
				end
				if M.hudState.hp and M.huds.hp and hum then
					M.huds.hp.Text = string.format("Health: %.0f / %.0f", hum.Health, hum.MaxHealth)
				end
				if M.hudState.cam and M.huds.cam and workspace.CurrentCamera then
					local cp = workspace.CurrentCamera.CFrame.Position
					M.huds.cam.Text = string.format("Cam: %.0f, %.0f, %.0f", cp.X, cp.Y, cp.Z)
				end
				if M.hudState.grav and M.huds.grav then
					M.huds.grav.Text = string.format("Gravity: %.1f", workspace.Gravity)
				end
				-- Extra 50 HUD stats tracking (lightweight)
				M.lastDt = dt or 0.016
				if hrp then
					if not M.startPos then M.startPos = hrp.Position end
					if M.lastPos then
						local dp = (hrp.Position - M.lastPos).Magnitude
						if dp < 40 then M.totalDist = (M.totalDist or 0) + dp end
					end
					M.lastPos = hrp.Position
					if not M.peakY or hrp.Position.Y > M.peakY then M.peakY = hrp.Position.Y end
				end
				if M.fpsVal and M.fpsVal > 0 then
					if not M.fpsMin or M.fpsVal < M.fpsMin then M.fpsMin = M.fpsVal end
					if not M.fpsMax or M.fpsVal > M.fpsMax then M.fpsMax = M.fpsVal end
				end
				if M.hudExtraUpdaters then
					for k, fn in pairs(M.hudExtraUpdaters) do
						if M.hudState[k] and M.huds[k] then
							local okU, txtU = pcall(fn, ch, hrp, hum, dt)
							if okU and txtU then M.huds[k].Text = txtU end
						end
					end
				end
			end)
			Hub.track(M.hudConn)
		end

		-- ── MORE STUDIO CONTROL CARD: Counter, Search, Quick Actions & Category Chips ──
		local mW = iw - 12
		local y = 0
		local toggleSyncers = {}
		local uiItems = {}
		local curCat = "All"
		local searchTxt = ""
		local curCatColor = Color3.fromRGB(56, 189, 248)
		local catColors = {
			Light = Color3.fromRGB(251, 191, 36),
			Perf  = Color3.fromRGB(52, 211, 153),
			Cam   = Color3.fromRGB(96, 165, 250),
			HUD   = Color3.fromRGB(167, 139, 250),
			Audio = Color3.fromRGB(244, 114, 182),
			Self  = Color3.fromRGB(45, 212, 191),
			Color = Color3.fromRGB(251, 146, 60),
			Fog   = Color3.fromRGB(148, 163, 184),
			Water = Color3.fromRGB(56, 189, 248),
			Extra = Color3.fromRGB(250, 204, 21),
			HudPlus = Color3.fromRGB(192, 132, 252),
			Tools50 = Color3.fromRGB(52, 211, 153),
		}

		local studioCard = Instance.new("Frame")
		studioCard.Name = "MoreStudioCard"
		studioCard.Position = UDim2.fromOffset(0, 2)
		studioCard.Size = UDim2.fromOffset(mW, 56)
		studioCard.BackgroundColor3 = Color3.fromRGB(16, 24, 40)
		studioCard.BackgroundTransparency = 0.14
		studioCard.BorderSizePixel = 0
		studioCard.ZIndex = 7
		studioCard.Parent = mS
		round(studioCard, 9)
		local scStroke = stroke(studioCard, Color3.fromRGB(108, 172, 255), 1.3, 0.16)
		local scGrad = Instance.new("UIGradient")
		scGrad.Name = "UniRbStrokeGrad"
		scGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(56, 189, 248)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(168, 85, 247)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(244, 114, 182)),
		})
		scGrad.Parent = scStroke

		local scTitle = Instance.new("TextLabel")
		scTitle.Position = UDim2.fromOffset(9, 5)
		scTitle.Size = UDim2.fromOffset(96, 18)
		scTitle.BackgroundTransparency = 1
		scTitle.Font = Enum.Font.GothamBlack
		scTitle.TextSize = 10
		scTitle.TextXAlignment = Enum.TextXAlignment.Left
		scTitle.TextColor3 = Color3.fromRGB(240, 248, 255)
		scTitle.Text = "MORE STUDIO"
		scTitle.ZIndex = 8
		scTitle.Parent = studioCard

		local scBadge = Instance.new("TextLabel")
		scBadge.Position = UDim2.fromOffset(102, 6)
		scBadge.Size = UDim2.fromOffset(66, 16)
		scBadge.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
		scBadge.BackgroundTransparency = 0.1
		scBadge.Font = Enum.Font.GothamBold
		scBadge.TextSize = 8
		scBadge.TextColor3 = Color3.fromRGB(56, 189, 248)
		scBadge.Text = "0 Active"
		scBadge.ZIndex = 8
		scBadge.Parent = studioCard
		round(scBadge, 8)
		local scBadgeStroke = stroke(scBadge, Color3.fromRGB(56, 189, 248), 1, 0.35)

		local resetHudBtn = mkBtn(studioCard, "MoreResetHud", mW - 134, 5, 72, 18, T.btnSky, T.textInk, "Reset HUD", 7.8)
		resetHudBtn.ZIndex = 8
		resetHudBtn.MouseButton1Click:Connect(function()
			if Hub.resetMoreHudPositions then Hub.resetMoreHudPositions() end
		end)

		local allOffBtn = mkBtn(studioCard, "MoreAllOff", mW - 58, 5, 51, 18, T.btnActive, T.textLight, "All Off", 7.8)
		allOffBtn.ZIndex = 8

		local searchBox = Instance.new("TextBox")
		searchBox.Name = "MoreSearch"
		searchBox.Position = UDim2.fromOffset(8, 28)
		searchBox.Size = UDim2.fromOffset(mW - 16, 21)
		searchBox.BackgroundColor3 = Color3.fromRGB(24, 34, 54)
		searchBox.BorderSizePixel = 0
		searchBox.ClearTextOnFocus = false
		searchBox.Font = Enum.Font.GothamMedium
		searchBox.TextSize = 8.6
		searchBox.TextXAlignment = Enum.TextXAlignment.Left
		searchBox.TextColor3 = Color3.fromRGB(240, 248, 255)
		searchBox.PlaceholderColor3 = Color3.fromRGB(148, 163, 184)
		searchBox.PlaceholderText = "Search 200 features..."
		searchBox.Text = ""
		searchBox.ZIndex = 8
		searchBox.Parent = studioCard
		round(searchBox, 6)
		local sbStroke = stroke(searchBox, Color3.fromRGB(71, 85, 105), 1, 0.35)
		local sbPad = Instance.new("UIPadding", searchBox); sbPad.PaddingLeft = UDim.new(0, 8); sbPad.PaddingRight = UDim.new(0, 8)

		M.studioCard = { card = studioCard, stroke = scStroke, grad = scGrad, title = scTitle, badge = scBadge, badgeStroke = scBadgeStroke, searchStroke = sbStroke }

		-- Horizontal scrollable category filter chips
		local chipBar = Instance.new("ScrollingFrame")
		chipBar.Name = "MoreChipBar"
		chipBar.Position = UDim2.fromOffset(0, 62)
		chipBar.Size = UDim2.fromOffset(mW, 22)
		chipBar.BackgroundTransparency = 1
		chipBar.BorderSizePixel = 0
		chipBar.ScrollingDirection = Enum.ScrollingDirection.X
		chipBar.ScrollBarThickness = 0
		chipBar.AutomaticCanvasSize = Enum.AutomaticSize.X
		chipBar.CanvasSize = UDim2.fromOffset(0, 0)
		chipBar.ZIndex = 7
		chipBar.Parent = mS
		local chipLay = Instance.new("UIListLayout", chipBar)
		chipLay.FillDirection = Enum.FillDirection.Horizontal
		chipLay.Padding = UDim.new(0, 4)
		chipLay.SortOrder = Enum.SortOrder.LayoutOrder

		local chipDefs = {
			{ id = "All", lbl = "All 200" },
			{ id = "Tools50", lbl = "Tools 50" },
			{ id = "HudPlus", lbl = "HUD+ 50" },
			{ id = "HUD", lbl = "HUD" },
			{ id = "Light", lbl = "Light" },
			{ id = "Perf", lbl = "Perf" },
			{ id = "Cam", lbl = "Cam" },
			{ id = "Audio", lbl = "Audio" },
			{ id = "Self", lbl = "Self" },
			{ id = "Color", lbl = "Color" },
			{ id = "Fog", lbl = "Fog" },
			{ id = "Water", lbl = "Water" },
			{ id = "Extra", lbl = "Extra" },
		}
		local chipBtns = {}
		local function updateActiveCount()
			local cnt = 0
			for _, v in pairs(M.toggles) do if v == true then cnt += 1 end end
			scBadge.Text = cnt == 0 and "0 Active" or (tostring(cnt) .. " ON")
		end
		local function styleChips()
			for _, def in ipairs(chipDefs) do
				local cb = chipBtns[def.id]
				if cb then
					local act = (curCat == def.id)
					local col = catColors[def.id] or Color3.fromRGB(56, 189, 248)
					cb.BackgroundColor3 = act and col or Color3.fromRGB(24, 34, 54)
					cb.TextColor3 = act and Color3.fromRGB(15, 23, 42) or Color3.fromRGB(226, 232, 240)
					local cst = cb:FindFirstChildOfClass("UIStroke")
					if cst then cst.Color = act and col or Color3.fromRGB(71, 85, 105) end
				end
			end
		end
		local function reflowMoreLayout()
			local ly = 90
			local q = searchTxt:lower()
			local lastHdr = nil
			local hdrHasMatch = false
			local visRows = {}
			for _, it in ipairs(uiItems) do
				if it.kind == "hdr" then
					if lastHdr and not hdrHasMatch then lastHdr.obj.Visible = false end
					lastHdr = it
					hdrHasMatch = false
					it.obj.Visible = false
				else
					local catOk = (curCat == "All") or (it.cat == curCat)
					local qOk = (q == "") or (it.search:find(q, 1, true) ~= nil)
					local show = catOk and qOk
					it.obj.Visible = show
					if show then
						if lastHdr and not hdrHasMatch then
							hdrHasMatch = true
							lastHdr.obj.Visible = true
							table.insert(visRows, lastHdr)
						end
						table.insert(visRows, it)
					end
				end
			end
			if lastHdr and not hdrHasMatch then lastHdr.obj.Visible = false end
			for _, it in ipairs(visRows) do
				it.obj.Position = UDim2.fromOffset(0, ly)
				ly += it.step
			end
			mS.CanvasSize = UDim2.fromOffset(0, math.max(ly + 16, 120))
		end
		for idx, def in ipairs(chipDefs) do
			local cb = Instance.new("TextButton")
			cb.Name = "MoreChip_" .. def.id
			cb.LayoutOrder = idx
			cb.Size = UDim2.fromOffset(math.max(40, #def.lbl * 6 + 14), 20)
			cb.BorderSizePixel = 0
			cb.AutoButtonColor = false
			cb.Font = Enum.Font.GothamBold
			cb.TextSize = 8
			cb.Text = def.lbl
			cb.ZIndex = 8
			cb.Parent = chipBar
			round(cb, 10)
			stroke(cb, Color3.fromRGB(71, 85, 105), 1, 0.35)
			chipBtns[def.id] = cb
			cb.MouseButton1Click:Connect(function()
				curCat = def.id
				styleChips()
				reflowMoreLayout()
			end)
		end
		styleChips()
		searchBox:GetPropertyChangedSignal("Text"):Connect(function()
			searchTxt = searchBox.Text or ""
			reflowMoreLayout()
		end)

		-- Horizontal full-width bar helpers: press buttons & iOS-switch toggles
		y = 90
		local curHdrCat = "Extra"
		local function addHdr(title)
			local tUp = title:upper()
			if tUp:find("LIGHTING") then curHdrCat = "Light"
			elseif tUp:find("PERFORMANCE") then curHdrCat = "Perf"
			elseif tUp:find("CAMERA") then curHdrCat = "Cam"
			elseif tUp:find("MINI HUD") then curHdrCat = "HUD"
			elseif tUp:find("AUDIO") then curHdrCat = "Audio"
			elseif tUp:find("SELF APPEARANCE") then curHdrCat = "Self"
			elseif tUp:find("COLOR GRADING") then curHdrCat = "Color"
			elseif tUp:find("SHADOWS") then curHdrCat = "Fog"
			elseif tUp:find("TERRAIN") then curHdrCat = "Water"
			elseif tUp:find("HUD+", 1, true) or tUp:find("101", 1, true) or tUp:find("111", 1, true) or tUp:find("121", 1, true) or tUp:find("131", 1, true) or tUp:find("141", 1, true) then curHdrCat = "HudPlus"
			elseif tUp:find("151", 1, true) or tUp:find("161", 1, true) or tUp:find("171", 1, true) or tUp:find("181", 1, true) or tUp:find("191", 1, true) then curHdrCat = "Tools50"
			else curHdrCat = "Extra" end
			curCatColor = catColors[curHdrCat] or Color3.fromRGB(56, 189, 248)
			local lbl = Hub.mkSectionHdr(mS, title, y)
			if lbl and lbl.IsA and lbl:IsA("TextLabel") then lbl.TextColor3 = curCatColor end
			table.insert(uiItems, { kind = "hdr", obj = lbl, step = 18, cat = curHdrCat, search = "" })
			y += 18
		end
		local function addAccentDot(btn, col)
			btn:SetAttribute("UniHasDot", true)
			local d = Instance.new("Frame")
			d.Name = "CatDot"
			d.AnchorPoint = Vector2.new(0, 0.5)
			-- UIPadding shifts child coords inside TextButtons, so offset left into the reserved margin
			d.Position = UDim2.new(0, -11, 0.5, 0)
			d.Size = UDim2.fromOffset(5, 5)
			d.BackgroundColor3 = col
			d.BorderSizePixel = 0
			d.Active = false
			d.ZIndex = btn.ZIndex + 1
			d.Parent = btn
			round(d, 3)
		end
		local function addBtn(label, bg, fn)
			local b = mkBtn(mS, "More_" .. label:gsub("%W+", ""), 0, y, mW, 24, bg or T.btnSky, T.textInk, label, 8.3)
			b.TextXAlignment = Enum.TextXAlignment.Left
			b.TextTruncate = Enum.TextTruncate.AtEnd
			local pd = Instance.new("UIPadding", b); pd.PaddingLeft = UDim.new(0, 18); pd.PaddingRight = UDim.new(0, 8)
			addAccentDot(b, curCatColor)
			b.MouseButton1Click:Connect(function() pcall(fn, b) end)
			table.insert(uiItems, { kind = "row", obj = b, step = 27, cat = curHdrCat, search = label:lower() })
			y += 27
			return b
		end
		local function addToggle(key, label, offBg, onFn)
			M.toggles[key] = M.toggles[key] or false
			local b = mkBtn(mS, "MoreTgl_" .. key, 0, y, mW, 24, offBg or T.btnSky, T.textInk, label .. ": OFF", 8.3)
			addAccentDot(b, curCatColor)
			local function sync()
				if Hub.styleTgl then
					Hub.styleTgl(b, M.toggles[key] == true, label .. ": ON", label .. ": OFF", offBg or T.btnSky)
				else
					b.Text = label .. (M.toggles[key] and ": ON" or ": OFF")
				end
			end
			table.insert(toggleSyncers, sync)
			b.MouseButton1Click:Connect(function()
				M.toggles[key] = not M.toggles[key]
				pcall(onFn, M.toggles[key], b)
				sync()
				updateActiveCount()
			end)
			table.insert(uiItems, { kind = "row", obj = b, step = 27, cat = curHdrCat, search = (label .. " " .. key):lower() })
			y += 27
			return b
		end

		-- ── 1-10 • LIGHTING & SKY PRESETS ──
		addHdr("1–10 • LIGHTING & SKY PRESETS")
		addBtn("1. Dawn Sky (6:00)", T.btnIce, function() saveOrigLighting(); LightingSvc.ClockTime = 6 end)
		addBtn("2. Morning Sky (9:00)", T.btnSky, function() saveOrigLighting(); LightingSvc.ClockTime = 9 end)
		addBtn("3. Noon Sky (12:00)", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.ClockTime = 12 end)
		addBtn("4. Golden Hour (17:30)", T.btnIce, function() saveOrigLighting(); LightingSvc.ClockTime = 17.5 end)
		addBtn("5. Sunset Glow (18:30)", T.btnSky, function() saveOrigLighting(); LightingSvc.ClockTime = 18.5 end)
		addBtn("6. Midnight Sky (0:00)", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.ClockTime = 0 end)
		addBtn("7. Warm Ambient", T.btnIce, function() saveOrigLighting(); LightingSvc.Ambient = Color3.fromRGB(255, 200, 150); LightingSvc.OutdoorAmbient = Color3.fromRGB(255, 210, 170) end)
		addBtn("8. Cool Arctic Ambient", T.btnSky, function() saveOrigLighting(); LightingSvc.Ambient = Color3.fromRGB(160, 205, 255); LightingSvc.OutdoorAmbient = Color3.fromRGB(180, 220, 255) end)
		addToggle("noir", "9. Noir Monochrome", T.btnSkyDeep, function(on) setColorFX("TerribleOnyxNoirCC", -1, 0.15, Color3.fromRGB(255,255,255), on) end)
		addBtn("10. Reset Lighting", T.btnActive, function()
			setColorFX("TerribleOnyxNoirCC", 0, 0, nil, false)
			M.toggles.noir = false
			if M.origLighting then for k, v in pairs(M.origLighting) do LightingSvc[k] = v end end
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end)

		-- ── 11-20 • PERFORMANCE & RENDERING ──
		addHdr("11–20 • PERFORMANCE & RENDERING")
		addToggle("noParticles", "11. Hide Particles", T.btnSky, function(on) toggleClassEnabled("ParticleEmitter", not on) end)
		addToggle("noTrails", "12. Hide Trails", T.btnIce, function(on) toggleClassEnabled("Trail", not on) end)
		addToggle("noBeams", "13. Hide Beams", T.btnSky, function(on) toggleClassEnabled("Beam", not on) end)
		addToggle("noSurfGui", "14. Hide SurfaceGuis", T.btnIce, function(on) toggleClassEnabled("SurfaceGui", not on) end)
		addToggle("noDecals", "15. Hide Decals & Textures", T.btnSkyDeep, function(on)
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("Decal") or d:IsA("Texture") then
					if M.origDecals[d] == nil then M.origDecals[d] = d.Transparency end
					d.Transparency = on and 1 or M.origDecals[d]
				end
			end
		end)
		addToggle("noDynLights", "16. Hide Dynamic Lights", T.btnIce, function(on)
			toggleClassEnabled("PointLight", not on); toggleClassEnabled("SpotLight", not on); toggleClassEnabled("SurfaceLight", not on)
		end)
		addToggle("noPostFx", "17. Disable PostEffects", T.btnSky, function(on)
			for _, e in ipairs(LightingSvc:GetChildren()) do if e:IsA("PostEffect") then e.Enabled = not on end end
		end)
		addBtn("18. Flat Plastic Parts (FPS)", T.btnSkyDeep, function()
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("BasePart") and not d:IsA("Terrain") then
					if M.origMats[d] == nil then M.origMats[d] = d.Material end
					d.Material = Enum.Material.SmoothPlastic
				end
			end
		end)
		addToggle("calmWater", "19. Calm Water Waves", T.btnIce, function(on)
			saveOrigWater()
			workspace.Terrain.WaterWaveSize = on and 0 or M.origWater.WaterWaveSize
			workspace.Terrain.WaterWaveSpeed = on and 0 or M.origWater.WaterWaveSpeed
		end)
		addBtn("20. Restore All Graphics", T.btnActive, function()
			toggleClassEnabled("ParticleEmitter", true); toggleClassEnabled("Trail", true); toggleClassEnabled("Beam", true)
			toggleClassEnabled("SurfaceGui", true); toggleClassEnabled("PointLight", true); toggleClassEnabled("SpotLight", true); toggleClassEnabled("SurfaceLight", true)
			for d, tr in pairs(M.origDecals) do if d and d.Parent then pcall(function() d.Transparency = tr end) end end
			M.origDecals = {}
			for d, mat in pairs(M.origMats) do if d and d.Parent then pcall(function() d.Material = mat end) end end
			M.origMats = {}
			for _, e in ipairs(LightingSvc:GetChildren()) do if e:IsA("PostEffect") then e.Enabled = true end end
			for _, k in ipairs({"noParticles","noTrails","noBeams","noSurfGui","noDecals","noDynLights","noPostFx","calmWater"}) do M.toggles[k] = false end
			if M.origWater then workspace.Terrain.WaterWaveSize = M.origWater.WaterWaveSize; workspace.Terrain.WaterWaveSpeed = M.origWater.WaterWaveSpeed end
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end)

		-- ── 21-28 • CAMERA & LENS PRESETS ──
		addHdr("21–28 • CAMERA & LENS PRESETS")
		addBtn("21. Cinema FOV (50)", T.btnIce, function() Hub.fovVal = 50; camera.FieldOfView = 50 end)
		addBtn("22. Standard FOV (70)", T.btnSky, function() Hub.fovVal = 70; camera.FieldOfView = 70 end)
		addBtn("23. Wide FOV (90)", T.btnSkyDeep, function() Hub.fovVal = 90; camera.FieldOfView = 90 end)
		addBtn("24. Ultra FOV (110)", T.btnIce, function() Hub.fovVal = 110; camera.FieldOfView = 110 end)
		addToggle("topDown", "25. Top-Down Camera", T.btnSky, function(on)
			M.topDown = on
			local ch = player.Character; local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			if on and hrp then
				camera.CameraType = Enum.CameraType.Scriptable
				camera.CFrame = CFrame.new(hrp.Position + Vector3.new(0, 55, 4), hrp.Position)
			else
				camera.CameraType = Enum.CameraType.Custom
			end
		end)
		addBtn("26. Zoom Step +5", T.btnIce, function(b) Hub.camZoomDist = math.clamp((Hub.camZoomDist or 14) + 5, 2, 200); player.CameraMaxZoomDistance = math.max(player.CameraMaxZoomDistance, Hub.camZoomDist); local old = b.Text; b.Text = string.format("Zoom Max: %.0f", Hub.camZoomDist); task.delay(0.9, function() if b and b.Parent then b.Text = old end end) end)
		addBtn("27. Zoom Step -5", T.btnSky, function(b) Hub.camZoomDist = math.clamp((Hub.camZoomDist or 14) - 5, 2, 200); player.CameraMaxZoomDistance = math.max(player.CameraMinZoomDistance + 0.5, Hub.camZoomDist); local old = b.Text; b.Text = string.format("Zoom Max: %.0f", Hub.camZoomDist); task.delay(0.9, function() if b and b.Parent then b.Text = old end end) end)
		addBtn("28. Reset Camera Angle", T.btnActive, function() M.toggles.topDown = false; M.topDown = false; camera.CameraType = Enum.CameraType.Custom; camera.FieldOfView = 70; Hub.fovVal = 70; for _, fn in ipairs(toggleSyncers) do fn() end; updateActiveCount() end)

		-- ── 29-36 • MINI HUD OVERLAYS & SERVER INFO ──
		addHdr("29–36 • MINI HUD & INFO TOOLS")
		addToggle("hudCoords", "29. Mini Coords HUD", T.btnSky, function(on) setHudVisible("coords", on, "Pos: ...") end)
		addToggle("hudSpeed", "30. Speedometer HUD", T.btnIce, function(on) setHudVisible("speed", on, "Speed: ...") end)
		addToggle("hudAlt", "31. Altitude HUD", T.btnSky, function(on) setHudVisible("alt", on, "Altitude: ...") end)
		addToggle("hudCompass", "32. Compass HUD", T.btnIce, function(on) setHudVisible("compass", on, "Dir: ...") end)
		addToggle("hudTimer", "33. Session Timer HUD", T.btnSkyDeep, function(on) setHudVisible("timer", on, "Session: 00:00") end)
		addToggle("hudPcount", "34. Player Count HUD", T.btnIce, function(on) setHudVisible("pcount", on, "Players: ...") end)
		addBtn("35. Copy Server JobId", T.btnSky, function(b) copyTxt(game.JobId ~= "" and game.JobId or "Studio", b, "JobId Copied") end)
		addBtn("36. Copy PlaceId", T.btnSkyDeep, function(b) copyTxt(tostring(game.PlaceId), b, "PlaceId Copied") end)

		-- ── 37-42 • LOCAL AUDIO CONTROLS ──
		addHdr("37–42 • LOCAL AUDIO CONTROLS")
		addToggle("muteMusic", "37. Mute Music (>20s)", T.btnIce, function(on) saveAndScaleSounds(function(s, o) s.Volume = (on and s.TimeLength > 20) and 0 or o end) end)
		addToggle("muteSfx", "38. Mute Short SFX (<6s)", T.btnSky, function(on) saveAndScaleSounds(function(s, o) s.Volume = (on and s.TimeLength > 0 and s.TimeLength < 6) and 0 or o end) end)
		addBtn("39. Boost Audio (2x)", T.btnSkyDeep, function() saveAndScaleSounds(function(s, o) s.Volume = math.clamp(o * 2, 0, 2) end) end)
		addBtn("40. Soft Audio (0.3x)", T.btnIce, function() saveAndScaleSounds(function(s, o) s.Volume = o * 0.3 end) end)
		addToggle("noReverb", "41. Disable Reverb", T.btnSky, function(on)
			if not M.origReverb then M.origReverb = SoundSvc.AmbientReverb end
			SoundSvc.AmbientReverb = on and Enum.ReverbType.NoReverb or M.origReverb
		end)
		addBtn("42. Restore All Audio", T.btnActive, function()
			for s, v in pairs(M.origSounds) do if s and s.Parent then pcall(function() s.Volume = v end) end end
			if M.origReverb then SoundSvc.AmbientReverb = M.origReverb end
			if M.origPitch then for s, v in pairs(M.origPitch) do if s and s.Parent then pcall(function() s.PlaybackSpeed = v end) end end end
			M.toggles.muteMusic = false; M.toggles.muteSfx = false; M.toggles.noReverb = false
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end)

		-- ── 43-50 • SELF APPEARANCE & QUICK TOOLS ──
		addHdr("43–50 • SELF APPEARANCE & QUICK TOOLS")
		addToggle("selfNeon", "43. Self Neon Outline", T.btnSky, function(on) setSelfGlow(on and Color3.fromRGB(56, 189, 248) or nil) end)
		addToggle("selfGhost", "44. Self Ghost (Local)", T.btnIce, function(on)
			local ch = player.Character; if not ch then return end
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					if M.origChar[d] == nil then M.origChar[d] = { t = d.Transparency, m = d.Material } end
					d.Transparency = on and 0.55 or M.origChar[d].t
				end
			end
		end)
		addToggle("selfFF", "45. Self ForceField Look", T.btnSkyDeep, function(on)
			local ch = player.Character; if not ch then return end
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					if M.origChar[d] == nil then M.origChar[d] = { t = d.Transparency, m = d.Material } end
					d.Material = on and Enum.Material.ForceField or M.origChar[d].m
				end
			end
		end)
		addBtn("46. Self Reset Appearance", T.btnActive, function()
			setSelfGlow(nil)
			for d, o in pairs(M.origChar) do if d and d.Parent then pcall(function() d.Transparency = o.t; d.Material = o.m end) end end
			M.origChar = {}; M.toggles.selfNeon = false; M.toggles.selfGhost = false; M.toggles.selfFF = false; M.toggles.selfGlass = false; M.toggles.selfMatNeon = false
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end)
		addToggle("deathLog", "47. Death Coords Log", T.btnIce, function(on)
			M.deathNotify = on
			if on then
				if player.Character then task.spawn(hookDeathForChar, player.Character) end
				if not M.deathConn then
					M.deathConn = player.CharacterAdded:Connect(function(ch) task.spawn(hookDeathForChar, ch) end)
					Hub.track(M.deathConn)
				end
			end
		end)
		addBtn("48. Quick Unsit", T.btnSky, function() local ch = player.Character; local hum = ch and ch:FindFirstChildOfClass("Humanoid"); if hum then hum.Sit = false end end)
		addBtn("49. Zero Self Velocity", T.btnSkyDeep, function() local ch = player.Character; local hrp = ch and ch:FindFirstChild("HumanoidRootPart"); if hrp then hrp.AssemblyLinearVelocity = Vector3.zero; hrp.AssemblyAngularVelocity = Vector3.zero end end)
		addBtn("50. Copy Self Stats", T.btnActive, function(b)
			local ch = player.Character; local hrp = ch and ch:FindFirstChild("HumanoidRootPart"); local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			copyTxt(string.format("HP %.0f/%.0f | WS %.1f | Pos %s", hum and hum.Health or 0, hum and hum.MaxHealth or 0, hum and hum.WalkSpeed or 0, hrp and string.format("%.0f,%.0f,%.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z) or "N/A"), b, "Stats Copied")
		end)

		-- ── 51-60 • COLOR GRADING & ATMOSPHERE MOODS ──
		addHdr("51–60 • COLOR GRADING & ATMOSPHERE")
		addToggle("tintRose", "51. Rose Atmosphere Tint", T.btnIce, function(on) setColorFX("TerribleOnyxRoseCC", 0.25, 0.05, Color3.fromRGB(255, 210, 225), on) end)
		addToggle("tintCyber", "52. Cyber Purple Tint", T.btnSky, function(on) setColorFX("TerribleOnyxCyberCC", 0.35, 0.12, Color3.fromRGB(220, 195, 255), on) end)
		addToggle("tintEmerald", "53. Emerald Tint", T.btnIce, function(on) setColorFX("TerribleOnyxEmCC", 0.2, 0.06, Color3.fromRGB(205, 255, 220), on) end)
		addToggle("tintSepia", "54. Sepia Vintage Filter", T.btnSkyDeep, function(on) setColorFX("TerribleOnyxSepiaCC", -0.55, 0.1, Color3.fromRGB(255, 230, 185), on) end)
		addToggle("highContrast", "55. High Contrast Mode", T.btnSky, function(on) setColorFX("TerribleOnyxHC", 0, 0.45, Color3.fromRGB(255, 255, 255), on) end)
		addToggle("ultraCrisp", "56. Ultra Crisp Mode", T.btnIce, function(on) setColorFX("TerribleOnyxCrisp", 0.18, 0.22, Color3.fromRGB(245, 250, 255), on) end)
		addToggle("vividSat", "57. Vivid Saturation", T.btnSkyDeep, function(on) setColorFX("TerribleOnyxVivid", 0.75, 0, Color3.fromRGB(255, 255, 255), on) end)
		addToggle("desatMood", "58. Soft Desaturated", T.btnIce, function(on) setColorFX("TerribleOnyxDesat", -0.45, 0, Color3.fromRGB(255, 255, 255), on) end)
		addToggle("nightVision", "59. Night Vision Tint", T.btnSky, function(on) setColorFX("TerribleOnyxNV", 0.15, 0.3, Color3.fromRGB(160, 255, 175), on) end)
		addBtn("60. Clear All Color Filters", T.btnActive, function()
			for _, nm in ipairs({"TerribleOnyxNoirCC","TerribleOnyxRoseCC","TerribleOnyxCyberCC","TerribleOnyxEmCC","TerribleOnyxSepiaCC","TerribleOnyxHC","TerribleOnyxCrisp","TerribleOnyxVivid","TerribleOnyxDesat","TerribleOnyxNV"}) do
				setColorFX(nm, 0, 0, nil, false)
			end
			for _, k in ipairs({"noir","tintRose","tintCyber","tintEmerald","tintSepia","highContrast","ultraCrisp","vividSat","desatMood","nightVision"}) do M.toggles[k] = false end
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end)

		-- ── 61-70 • SHADOWS, EXPOSURE & FOG PRESETS ──
		addHdr("61–70 • SHADOWS, EXPOSURE & FOG")
		addToggle("shadowsOff", "61. Disable Global Shadows", T.btnSky, function(on) saveOrigLighting(); LightingSvc.GlobalShadows = not on end)
		addBtn("62. Bright Exposure (+0.6)", T.btnIce, function() saveOrigLighting(); LightingSvc.ExposureCompensation = 0.6 end)
		addBtn("63. Dark Exposure (-0.4)", T.btnSky, function() saveOrigLighting(); LightingSvc.ExposureCompensation = -0.4 end)
		addBtn("64. Neutral Exposure (0)", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.ExposureCompensation = 0 end)
		addBtn("65. Thick Fog (50–200)", T.btnIce, function() saveOrigLighting(); LightingSvc.FogStart = 50; LightingSvc.FogEnd = 200 end)
		addBtn("66. Medium Fog (100–450)", T.btnSky, function() saveOrigLighting(); LightingSvc.FogStart = 100; LightingSvc.FogEnd = 450 end)
		addBtn("67. Far Fog (300–1200)", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.FogStart = 300; LightingSvc.FogEnd = 1200 end)
		addBtn("68. White Mist Fog Color", T.btnIce, function() saveOrigLighting(); LightingSvc.FogColor = Color3.fromRGB(238, 244, 255) end)
		addBtn("69. Blue Dusk Fog Color", T.btnSky, function() saveOrigLighting(); LightingSvc.FogColor = Color3.fromRGB(90, 120, 175) end)
		addBtn("70. Dark Night Fog Color", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.FogColor = Color3.fromRGB(16, 20, 32) end)

		-- ── 71-80 • TERRAIN & WATER VISUALS ──
		addHdr("71–80 • TERRAIN & WATER VISUALS")
		addBtn("71. Water Crystal Clear", T.btnIce, function() saveOrigWater(); workspace.Terrain.WaterTransparency = 0.92; workspace.Terrain.WaterColor = Color3.fromRGB(160, 225, 255) end)
		addBtn("72. Water Deep Ocean Blue", T.btnSky, function() saveOrigWater(); workspace.Terrain.WaterTransparency = 0.35; workspace.Terrain.WaterColor = Color3.fromRGB(18, 72, 138) end)
		addBtn("73. Water Tropical Cyan", T.btnSkyDeep, function() saveOrigWater(); workspace.Terrain.WaterTransparency = 0.6; workspace.Terrain.WaterColor = Color3.fromRGB(40, 200, 215) end)
		addBtn("74. Water Murky Green", T.btnIce, function() saveOrigWater(); workspace.Terrain.WaterTransparency = 0.25; workspace.Terrain.WaterColor = Color3.fromRGB(58, 108, 72) end)
		addBtn("75. Water Frozen Glass", T.btnSky, function() saveOrigWater(); workspace.Terrain.WaterTransparency = 0.75; workspace.Terrain.WaterReflectance = 1; workspace.Terrain.WaterColor = Color3.fromRGB(215, 242, 255) end)
		addBtn("76. Water Reflectance Max", T.btnSkyDeep, function() saveOrigWater(); workspace.Terrain.WaterReflectance = 1 end)
		addBtn("77. Water Reflectance Off", T.btnIce, function() saveOrigWater(); workspace.Terrain.WaterReflectance = 0 end)
		addToggle("noDecor", "78. Hide Terrain Decor", T.btnSky, function(on) pcall(function() if M.origDecor == nil then M.origDecor = workspace.Terrain.Decoration end; workspace.Terrain.Decoration = on and false or M.origDecor end) end)
		addToggle("noSunRays", "79. Disable SunRays FX", T.btnIce, function(on) for _, e in ipairs(LightingSvc:GetChildren()) do if e:IsA("SunRaysEffect") then e.Enabled = not on end end end)
		addBtn("80. Reset Water Visuals", T.btnActive, function()
			if M.origWater then
				for k, v in pairs(M.origWater) do workspace.Terrain[k] = v end
			end
			M.toggles.calmWater = false
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end)

		-- ── 81-90 • EXTRA HUD READOUTS & GRAVITY PRESETS ──
		addHdr("81–90 • EXTRA HUD & GRAVITY")
		addToggle("hudFps", "81. FPS Counter HUD", T.btnSky, function(on) setHudVisible("fps", on, "FPS: ...") end)
		addToggle("hudPing", "82. Ping Readout HUD", T.btnIce, function(on) setHudVisible("ping", on, "Ping: ...") end)
		addToggle("hudClock", "83. ClockTime HUD", T.btnSky, function(on) setHudVisible("clock", on, "Clock: ...") end)
		addToggle("hudHp", "84. Health Readout HUD", T.btnIce, function(on) setHudVisible("hp", on, "Health: ...") end)
		addToggle("hudCam", "85. Camera Pos HUD", T.btnSkyDeep, function(on) setHudVisible("cam", on, "Cam: ...") end)
		addToggle("hudGrav", "86. Gravity Readout HUD", T.btnIce, function(on) setHudVisible("grav", on, "Gravity: ...") end)
		addBtn("87. Low Gravity (98)", T.btnSky, function() workspace.Gravity = 98 end)
		addBtn("88. Normal Gravity (196)", T.btnSkyDeep, function() workspace.Gravity = 196.2 end)
		addBtn("89. High Gravity (300)", T.btnIce, function() workspace.Gravity = 300 end)
		addBtn("90. Hide All More HUDs", T.btnActive, function()
			for k in pairs(M.hudState) do setHudVisible(k, false) end
			for k in pairs(M.toggles) do if k:sub(1,3) == "hud" then M.toggles[k] = false end end
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end)

		-- ── 91-100 • SELF GLOW, MATERIALS & SESSION TOOLS ──
		addHdr("91–100 • SELF TOOLS & SESSION")
		addBtn("91. Self Gold Glow", T.btnIce, function() setSelfGlow(Color3.fromRGB(250, 204, 21)); M.toggles.selfNeon = true; for _, fn in ipairs(toggleSyncers) do fn() end end)
		addBtn("92. Self Crimson Glow", T.btnSky, function() setSelfGlow(Color3.fromRGB(244, 63, 94)); M.toggles.selfNeon = true; for _, fn in ipairs(toggleSyncers) do fn() end end)
		addBtn("93. Self Emerald Glow", T.btnSkyDeep, function() setSelfGlow(Color3.fromRGB(52, 211, 153)); M.toggles.selfNeon = true; for _, fn in ipairs(toggleSyncers) do fn() end end)
		addToggle("selfGlass", "94. Self Glass Material", T.btnIce, function(on)
			local ch = player.Character; if not ch then return end
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					if M.origChar[d] == nil then M.origChar[d] = { t = d.Transparency, m = d.Material } end
					d.Material = on and Enum.Material.Glass or M.origChar[d].m
				end
			end
		end)
		addToggle("selfMatNeon", "95. Self Neon Material", T.btnSky, function(on)
			local ch = player.Character; if not ch then return end
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					if M.origChar[d] == nil then M.origChar[d] = { t = d.Transparency, m = d.Material } end
					d.Material = on and Enum.Material.Neon or M.origChar[d].m
				end
			end
		end)
		addBtn("96. Copy Camera CFrame", T.btnSkyDeep, function(b) copyTxt(tostring(camera.CFrame), b, "CFrame Copied") end)
		addBtn("97. Copy WalkSpeed & Jump", T.btnIce, function(b)
			local ch = player.Character; local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			copyTxt(string.format("WS=%.1f JP=%.1f JH=%.1f", hum and hum.WalkSpeed or 0, hum and hum.JumpPower or 0, hum and hum.JumpHeight or 0), b, "Copied!")
		end)
		addBtn("98. Copy Seat Status", T.btnSky, function(b)
			local ch = player.Character; local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			copyTxt(hum and hum.SeatPart and ("Seated: " .. hum.SeatPart.Name) or "Standing", b, hum and hum.SeatPart and "Seated" or "Standing")
		end)
		addToggle("hideChat", "99. Hide Roblox Chat", T.btnIce, function(on)
			M.chatHidden = on
			pcall(function() StarterGuiSvc:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, not on) end)
			pcall(function()
				local tcs = game:GetService("TextChatService")
				if tcs:FindFirstChild("ChatWindowConfiguration") then tcs.ChatWindowConfiguration.Enabled = not on end
				if tcs:FindFirstChild("ChatInputBarConfiguration") then tcs.ChatInputBarConfiguration.Enabled = not on end
			end)
		end)
		addBtn("100. Reset ALL More Effects", T.btnActive, function()
			setSelfGlow(nil)
			for d, o in pairs(M.origChar) do if d and d.Parent then pcall(function() d.Transparency = o.t; d.Material = o.m end) end end
			M.origChar = {}
			for _, nm in ipairs({"TerribleOnyxNoirCC","TerribleOnyxRoseCC","TerribleOnyxCyberCC","TerribleOnyxEmCC","TerribleOnyxSepiaCC","TerribleOnyxHC","TerribleOnyxCrisp","TerribleOnyxVivid","TerribleOnyxDesat","TerribleOnyxNV"}) do
				setColorFX(nm, 0, 0, nil, false)
			end
			M.topDown = false; M.deathNotify = false; M.chatHidden = false
			for d, tr in pairs(M.origDecals) do if d and d.Parent then pcall(function() d.Transparency = tr end) end end
			M.origDecals = {}
			for d, mat in pairs(M.origMats) do if d and d.Parent then pcall(function() d.Material = mat end) end end
			M.origMats = {}
			if M.origDecor ~= nil then pcall(function() workspace.Terrain.Decoration = M.origDecor end) end
			if M.origLighting then for k, v in pairs(M.origLighting) do LightingSvc[k] = v end end
			if M.origWater then for k, v in pairs(M.origWater) do workspace.Terrain[k] = v end end
			for s, v in pairs(M.origSounds) do if s and s.Parent then pcall(function() s.Volume = v end) end end
			if M.origReverb then SoundSvc.AmbientReverb = M.origReverb end
			if M.origPitch then for s, v in pairs(M.origPitch) do if s and s.Parent then pcall(function() s.PlaybackSpeed = v end) end end end
			toggleClassEnabled("ParticleEmitter", true); toggleClassEnabled("Trail", true); toggleClassEnabled("Beam", true)
			toggleClassEnabled("SurfaceGui", true); toggleClassEnabled("PointLight", true); toggleClassEnabled("SpotLight", true); toggleClassEnabled("SurfaceLight", true)
			for _, e in ipairs(LightingSvc:GetChildren()) do if e:IsA("PostEffect") then e.Enabled = true end end
			for k in pairs(M.hudState) do setHudVisible(k, false) end
			pcall(function() StarterGuiSvc:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, true) end)
			pcall(function()
				local tcs = game:GetService("TextChatService")
				if tcs:FindFirstChild("ChatWindowConfiguration") then tcs.ChatWindowConfiguration.Enabled = true end
				if tcs:FindFirstChild("ChatInputBarConfiguration") then tcs.ChatInputBarConfiguration.Enabled = true end
			end)
			camera.CameraType = Enum.CameraType.Custom; camera.FieldOfView = 70; Hub.fovVal = 70; workspace.Gravity = 196.2
			for k in pairs(M.toggles) do M.toggles[k] = false end
			for _, fn in ipairs(toggleSyncers) do fn() end
		end)

		-- ── 101–150 • 50 NEW DRAGGABLE RAINBOW STATUS HUD BARS (HUD+) ──
		M.hudExtraUpdaters = M.hudExtraUpdaters or {}
		local StatsSvc = game:GetService("Stats")
		local UisSvc = game:GetService("UserInputService")
		local partCountCache, partCountAt = 0, -10
		local friendCountCache, friendCountAt = 0, -10
		local function addHudBar(key, label, initText, offBg, updater)
			M.hudExtraUpdaters[key] = updater
			addToggle("hud_" .. key, label, offBg, function(on) setHudVisible(key, on, initText) end)
		end

		-- 101–110 • MOTION & PHYSICS HUDS
		addHdr("101–110 • MOTION & PHYSICS (HUD+)")
		addHudBar("velxyz", "101. Velocity XYZ HUD", "Vel: 0, 0, 0", T.btnSky, function(_, hrp)
			if not hrp then return "Vel: N/A" end
			local v = hrp.AssemblyLinearVelocity
			return string.format("Vel: %.0f, %.0f, %.0f", v.X, v.Y, v.Z)
		end)
		addHudBar("vertspeed", "102. Vertical Speed HUD", "Vert: 0.0 st/s", T.btnIce, function(_, hrp)
			return hrp and string.format("Vert: %.1f st/s", hrp.AssemblyLinearVelocity.Y) or "Vert: N/A"
		end)
		addHudBar("walkspeed", "103. WalkSpeed HUD", "WS: 16.0", T.btnSkyDeep, function(_, _, hum)
			return hum and string.format("WS: %.1f", hum.WalkSpeed) or "WS: N/A"
		end)
		addHudBar("jumppower", "104. JumpPower / Height HUD", "Jump: --", T.btnIce, function(_, _, hum)
			if not hum then return "Jump: N/A" end
			return hum.UseJumpPower and string.format("JumpP: %.1f", hum.JumpPower) or string.format("JumpH: %.1f", hum.JumpHeight)
		end)
		addHudBar("totaldist", "105. Session Distance HUD", "Dist: 0 st", T.btnSky, function()
			return string.format("Dist: %.0f st", M.totalDist or 0)
		end)
		addHudBar("peaky", "106. Peak Height HUD", "Peak Y: --", T.btnIce, function()
			return M.peakY and string.format("Peak Y: %.1f", M.peakY) or "Peak Y: --"
		end)
		addHudBar("floorstate", "107. Floor Material HUD", "Floor: --", T.btnSkyDeep, function(_, _, hum)
			if not hum then return "Floor: N/A" end
			local fm = hum.FloorMaterial
			return (fm == Enum.Material.Air) and "Floor: Airborne" or ("Floor: " .. fm.Name)
		end)
		addHudBar("movestate", "108. Humanoid State HUD", "State: --", T.btnIce, function(_, _, hum)
			return hum and ("State: " .. hum:GetState().Name) or "State: N/A"
		end)
		addHudBar("fromspawn", "109. Dist From Start HUD", "Origin: 0 st", T.btnSky, function(_, hrp)
			if not hrp or not M.startPos then return "Origin: --" end
			return string.format("Origin: %.0f st", (hrp.Position - M.startPos).Magnitude)
		end)
		addHudBar("headingdeg", "110. Exact Heading HUD", "Yaw: 0°", T.btnSkyDeep, function()
			local cam = workspace.CurrentCamera
			if not cam then return "Yaw: --" end
			local lv = cam.CFrame.LookVector
			local ang = math.deg(math.atan2(-lv.X, -lv.Z)); if ang < 0 then ang += 360 end
			return string.format("Yaw: %.1f°", ang)
		end)

		-- 111–120 • CHARACTER & AVATAR HUDS
		addHdr("111–120 • CHARACTER & AVATAR (HUD+)")
		addHudBar("hppercent", "111. Health Percent HUD", "HP%: 100%", T.btnIce, function(_, _, hum)
			if not hum or hum.MaxHealth <= 0 then return "HP%: --" end
			return string.format("HP: %.0f%%", (hum.Health / hum.MaxHealth) * 100)
		end)
		addHudBar("maxhp", "112. Max Health HUD", "MaxHP: --", T.btnSky, function(_, _, hum)
			return hum and string.format("MaxHP: %.0f", hum.MaxHealth) or "MaxHP: N/A"
		end)
		addHudBar("rigtype", "113. Rig Type HUD", "Rig: --", T.btnSkyDeep, function(_, _, hum)
			return hum and ("Rig: " .. hum.RigType.Name) or "Rig: N/A"
		end)
		addHudBar("dispname", "114. DisplayName HUD", "Name: --", T.btnIce, function()
			return "Name: " .. tostring(player.DisplayName)
		end)
		addHudBar("username", "115. Username HUD", "@user", T.btnSky, function()
			return "@" .. tostring(player.Name)
		end)
		addHudBar("userid", "116. UserId HUD", "ID: --", T.btnSkyDeep, function()
			return "ID: " .. tostring(player.UserId)
		end)
		addHudBar("toolname", "117. Equipped Tool HUD", "Tool: None", T.btnIce, function(ch)
			local t = ch and ch:FindFirstChildOfClass("Tool")
			return "Tool: " .. (t and t.Name or "None")
		end)
		addHudBar("bagcount", "118. Backpack Count HUD", "Bag: 0 tools", T.btnSky, function()
			local bp = player:FindFirstChildOfClass("Backpack")
			local n = 0
			if bp then for _, it in ipairs(bp:GetChildren()) do if it:IsA("Tool") then n += 1 end end end
			return string.format("Bag: %d tool%s", n, n == 1 and "" or "s")
		end)
		addHudBar("teamname", "119. Team Name HUD", "Team: --", T.btnSkyDeep, function()
			return "Team: " .. (player.Team and player.Team.Name or "Neutral")
		end)
		addHudBar("sitstatus", "120. Seat Status HUD", "Standing", T.btnIce, function(_, _, hum)
			if not hum then return "Seat: N/A" end
			return hum.SeatPart and ("Seat: " .. hum.SeatPart.Name) or "Seat: Standing"
		end)

		-- 121–130 • CAMERA & VIEWPORT HUDS
		addHdr("121–130 • CAMERA & VIEWPORT (HUD+)")
		addHudBar("camfov", "121. Camera FOV HUD", "FOV: 70°", T.btnSky, function()
			local c = workspace.CurrentCamera
			return c and string.format("FOV: %.1f°", c.FieldOfView) or "FOV: --"
		end)
		addHudBar("campitch", "122. Camera Pitch HUD", "Pitch: 0°", T.btnIce, function()
			local c = workspace.CurrentCamera
			if not c then return "Pitch: --" end
			local ly = math.clamp(c.CFrame.LookVector.Y, -1, 1)
			return string.format("Pitch: %.1f°", math.deg(math.asin(ly)))
		end)
		addHudBar("camzoom", "123. Camera Zoom Dist HUD", "Zoom: --", T.btnSkyDeep, function(_, hrp)
			local c = workspace.CurrentCamera
			if not c or not hrp then return "Zoom: --" end
			return string.format("Zoom: %.1f st", (c.CFrame.Position - hrp.Position).Magnitude)
		end)
		addHudBar("vpsize", "124. Viewport Size HUD", "VP: --x--", T.btnIce, function()
			local c = workspace.CurrentCamera
			if not c then return "VP: --" end
			local v = c.ViewportSize
			return string.format("VP: %dx%d", math.floor(v.X), math.floor(v.Y))
		end)
		addHudBar("aspect", "125. Aspect Ratio HUD", "Aspect: --", T.btnSky, function()
			local c = workspace.CurrentCamera
			if not c or c.ViewportSize.Y <= 0 then return "Aspect: --" end
			return string.format("Aspect: %.2f:1", c.ViewportSize.X / c.ViewportSize.Y)
		end)
		addHudBar("camlook", "126. Cam LookVec HUD", "Look: --", T.btnSkyDeep, function()
			local c = workspace.CurrentCamera
			if not c then return "Look: --" end
			local lv = c.CFrame.LookVector
			return string.format("Look: %.2f, %.2f, %.2f", lv.X, lv.Y, lv.Z)
		end)
		addHudBar("camtype", "127. Camera Type HUD", "CamType: --", T.btnIce, function()
			local c = workspace.CurrentCamera
			return c and ("CamType: " .. c.CameraType.Name) or "CamType: --"
		end)
		addHudBar("maxzoom", "128. Max Zoom Limit HUD", "MaxZoom: --", T.btnSky, function()
			return string.format("MaxZoom: %.0f", player.CameraMaxZoomDistance)
		end)
		addHudBar("mousepos", "129. Mouse Position HUD", "Mouse: --", T.btnSkyDeep, function()
			local mp = UisSvc:GetMouseLocation()
			return string.format("Mouse: %d, %d", math.floor(mp.X), math.floor(mp.Y))
		end)
		addHudBar("looktarget", "130. Look-At Part HUD", "Target: None", T.btnIce, function()
			local c = workspace.CurrentCamera
			if not c then return "Target: --" end
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			if player.Character then rp.FilterDescendantsInstances = { player.Character } end
			local res = workspace:Raycast(c.CFrame.Position, c.CFrame.LookVector * 300, rp)
			return res and res.Instance and ("Hit: " .. res.Instance.Name) or "Hit: Sky"
		end)

		-- 131–140 • WORLD & LIGHTING HUDS
		addHdr("131–140 • WORLD & LIGHTING (HUD+)")
		addHudBar("brightness", "131. Brightness HUD", "Bright: --", T.btnSky, function()
			return string.format("Bright: %.2f", LightingSvc.Brightness)
		end)
		addHudBar("exposure", "132. Exposure HUD", "Exp: 0.00", T.btnIce, function()
			return string.format("Exp: %.2f", LightingSvc.ExposureCompensation)
		end)
		addHudBar("fogrange", "133. Fog Range HUD", "Fog: --", T.btnSkyDeep, function()
			return string.format("Fog: %.0f–%.0f", LightingSvc.FogStart, LightingSvc.FogEnd)
		end)
		addHudBar("shadowst", "134. Shadows State HUD", "Shadows: --", T.btnIce, function()
			return "Shadows: " .. (LightingSvc.GlobalShadows and "ON" or "OFF")
		end)
		addHudBar("waterwave", "135. Water Waves HUD", "Waves: --", T.btnSky, function()
			local t = workspace.Terrain
			return string.format("Wave: %.2f / %.0f", t.WaterWaveSize, t.WaterWaveSpeed)
		end)
		addHudBar("timeofday", "136. TimeOfDay HUD", "ToD: --:--:--", T.btnSkyDeep, function()
			return "ToD: " .. tostring(LightingSvc.TimeOfDay)
		end)
		local partScanBusy = false
		addHudBar("partcount", "137. Workspace Parts HUD", "Parts: --", T.btnIce, function()
			local now = os.clock()
			if not partScanBusy and now - partCountAt >= 3.0 then
				partScanBusy = true; partCountAt = now
				task.spawn(function()
					local c = 0
					for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("BasePart") then c += 1 end end
					partCountCache = c; partScanBusy = false
				end)
			end
			return string.format("Parts: %d", partCountCache)
		end)
		addHudBar("placeidhud", "138. PlaceId HUD", "Place: --", T.btnSky, function()
			return "Place: " .. tostring(game.PlaceId)
		end)
		addHudBar("localtime", "139. Local Clock HUD", "Local: --:--", T.btnSkyDeep, function()
			return "Local: " .. os.date("%H:%M:%S")
		end)
		addHudBar("localdate", "140. Local Date HUD", "Date: ----", T.btnIce, function()
			return "Date: " .. os.date("%Y-%m-%d")
		end)

		-- 141–150 • NETWORK, SESSION & SYSTEM HUDS
		addHdr("141–150 • NETWORK & SYSTEM (HUD+)")
		addHudBar("membud", "141. Memory Usage HUD", "Mem: -- MB", T.btnSky, function()
			local ok, mb = pcall(function() return StatsSvc:GetTotalMemoryUsageMb() end)
			return ok and string.format("Mem: %.0f MB", mb) or "Mem: N/A"
		end)
		addHudBar("framems", "142. Frame Time ms HUD", "Frame: -- ms", T.btnIce, function(_, _, _, dt)
			return string.format("Frame: %.1f ms", (dt or M.lastDt or 0.016) * 1000)
		end)
		addHudBar("fpsminmax", "143. FPS Min/Max HUD", "FPS: -- / --", T.btnSkyDeep, function()
			return string.format("FPS: %d / %d", M.fpsMin or 0, M.fpsMax or 0)
		end)
		addHudBar("recvkbs", "144. Net Recv KB/s HUD", "Recv: -- KB/s", T.btnIce, function()
			local ok, v = pcall(function() return StatsSvc.DataReceiveKbps end)
			if ok and type(v) == "number" then return string.format("Recv: %.1f KB/s", v) end
			return "Recv: 0.0 KB/s"
		end)
		addHudBar("sendkbs", "145. Net Send KB/s HUD", "Send: -- KB/s", T.btnSky, function()
			local ok, v = pcall(function() return StatsSvc.DataSendKbps end)
			if ok and type(v) == "number" then return string.format("Send: %.1f KB/s", v) end
			return "Send: 0.0 KB/s"
		end)
		addHudBar("physfps", "146. Physics FPS HUD", "Phys: --", T.btnSkyDeep, function()
			local ok, pf = pcall(function() return workspace:GetRealPhysicsFPS() end)
			return ok and string.format("Phys: %.1f", pf) or "Phys: N/A"
		end)
		addHudBar("accage", "147. Account Age HUD", "Age: -- d", T.btnIce, function()
			return string.format("Age: %d days", player.AccountAge)
		end)
		local friendScanBusy = false
		addHudBar("friendsin", "148. Friends Here HUD", "Friends: 0", T.btnSky, function()
			local now = os.clock()
			if not friendScanBusy and now - friendCountAt >= 8 then
				friendScanBusy = true; friendCountAt = now
				task.spawn(function()
					local n = 0
					for _, p in ipairs(Players:GetPlayers()) do
						if p ~= player then
							local okF, isF = pcall(function() return player:IsFriendsWith(p.UserId) end)
							if okF and isF then n += 1 end
						end
					end
					friendCountCache = n; friendScanBusy = false
				end)
			end
			return string.format("Friends: %d", friendCountCache)
		end)
		addHudBar("uptimehms", "149. Session Uptime HUD", "Up: 00:00:00", T.btnSkyDeep, function()
			local el = math.floor(os.clock() - M.startTime)
			return string.format("Up: %02d:%02d:%02d", math.floor(el / 3600), math.floor((el % 3600) / 60), el % 60)
		end)
		addHudBar("activehuds", "150. Active HUDs Count", "HUDs: 0 ON", T.btnIce, function()
			local n = 0
			for _, on in pairs(M.hudState) do if on then n += 1 end end
			return string.format("HUDs: %d ON", n)
		end)

		-- ── 151–160 • SKY, TIME & AMBIENT PRESETS ──
		addHdr("151–160 • SKY & AMBIENT PRESETS")
		addBtn("151. Overcast Afternoon (15:00)", T.btnIce, function() saveOrigLighting(); LightingSvc.ClockTime = 15; LightingSvc.OutdoorAmbient = Color3.fromRGB(165, 175, 190) end)
		addBtn("152. Twilight Dusk (19:30)", T.btnSky, function() saveOrigLighting(); LightingSvc.ClockTime = 19.5; LightingSvc.OutdoorAmbient = Color3.fromRGB(110, 95, 155) end)
		addBtn("153. Early Dawn (5:15)", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.ClockTime = 5.25; LightingSvc.OutdoorAmbient = Color3.fromRGB(155, 130, 175) end)
		addBtn("154. Deep Midnight (2:00)", T.btnIce, function() saveOrigLighting(); LightingSvc.ClockTime = 2; LightingSvc.OutdoorAmbient = Color3.fromRGB(35, 45, 80) end)
		addBtn("155. Cyberpunk Neon Ambient", T.btnSky, function() saveOrigLighting(); LightingSvc.Ambient = Color3.fromRGB(120, 45, 195); LightingSvc.OutdoorAmbient = Color3.fromRGB(45, 195, 225) end)
		addBtn("156. Golden Warm Ambient", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.Ambient = Color3.fromRGB(255, 215, 135); LightingSvc.OutdoorAmbient = Color3.fromRGB(255, 195, 110) end)
		addBtn("157. Emerald Forest Ambient", T.btnIce, function() saveOrigLighting(); LightingSvc.Ambient = Color3.fromRGB(95, 175, 120); LightingSvc.OutdoorAmbient = Color3.fromRGB(120, 200, 140) end)
		addBtn("158. Lavender Haze Ambient", T.btnSky, function() saveOrigLighting(); LightingSvc.Ambient = Color3.fromRGB(190, 165, 235); LightingSvc.OutdoorAmbient = Color3.fromRGB(210, 185, 245) end)
		addBtn("159. Bright Studio White", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.Ambient = Color3.fromRGB(220, 225, 235); LightingSvc.OutdoorAmbient = Color3.fromRGB(235, 240, 250) end)
		addBtn("160. Soft Sunset Fog Color", T.btnIce, function() saveOrigLighting(); LightingSvc.FogColor = Color3.fromRGB(255, 175, 135) end)

		-- ── 161–170 • CAMERA & ZOOM QUICK PRESETS ──
		addHdr("161–170 • CAMERA & ZOOM PRESETS")
		addBtn("161. Zoom Ultra Close (4)", T.btnSky, function() Hub.camZoomDist = 4; player.CameraMaxZoomDistance = math.max(player.CameraMinZoomDistance + 0.5, 4) end)
		addBtn("162. Zoom Standard (14)", T.btnIce, function() Hub.camZoomDist = 14; player.CameraMaxZoomDistance = 14 end)
		addBtn("163. Zoom Far (35)", T.btnSkyDeep, function() Hub.camZoomDist = 35; player.CameraMaxZoomDistance = 35 end)
		addBtn("164. Zoom Aerial (80)", T.btnSky, function() Hub.camZoomDist = 80; player.CameraMaxZoomDistance = 80 end)
		addBtn("165. Zoom Orbit (140)", T.btnIce, function() Hub.camZoomDist = 140; player.CameraMaxZoomDistance = 140 end)
		addBtn("166. FOV Cinematic (40)", T.btnSkyDeep, function() Hub.fovVal = 40; camera.FieldOfView = 40 end)
		addBtn("167. FOV Tactical (80)", T.btnSky, function() Hub.fovVal = 80; camera.FieldOfView = 80 end)
		addBtn("168. FOV Action (100)", T.btnIce, function() Hub.fovVal = 100; camera.FieldOfView = 100 end)
		addBtn("169. FOV Fisheye (120)", T.btnSkyDeep, function() Hub.fovVal = 120; camera.FieldOfView = 120 end)
		addBtn("170. Restore Default Zoom", T.btnActive, function() Hub.camZoomDist = 128; player.CameraMaxZoomDistance = 128; camera.FieldOfView = 70; Hub.fovVal = 70 end)

		-- ── 171–180 • AUDIO & SOUND PRESETS ──
		addHdr("171–180 • AUDIO & SOUND PRESETS")
		addToggle("muteAll", "171. Mute All Sounds", T.btnSky, function(on) saveAndScaleSounds(function(s, o) s.Volume = on and 0 or o end) end)
		addBtn("172. Whisper Audio (0.15x)", T.btnIce, function() saveAndScaleSounds(function(s, o) s.Volume = o * 0.15 end) end)
		addBtn("173. Balanced Audio (0.6x)", T.btnSkyDeep, function() saveAndScaleSounds(function(s, o) s.Volume = o * 0.6 end) end)
		addBtn("174. Max Safe Audio (1.5x)", T.btnIce, function() saveAndScaleSounds(function(s, o) s.Volume = math.clamp(o * 1.5, 0, 2) end) end)
		addBtn("175. Concert Hall Reverb", T.btnSky, function() if not M.origReverb then M.origReverb = SoundSvc.AmbientReverb end; SoundSvc.AmbientReverb = Enum.ReverbType.ConcertHall end)
		addBtn("176. Small Room Reverb", T.btnSkyDeep, function() if not M.origReverb then M.origReverb = SoundSvc.AmbientReverb end; SoundSvc.AmbientReverb = Enum.ReverbType.Room end)
		addBtn("177. Cave Echo Reverb", T.btnIce, function() if not M.origReverb then M.origReverb = SoundSvc.AmbientReverb end; SoundSvc.AmbientReverb = Enum.ReverbType.Cave end)
		addBtn("178. Underwater Reverb", T.btnSky, function() if not M.origReverb then M.origReverb = SoundSvc.AmbientReverb end; SoundSvc.AmbientReverb = Enum.ReverbType.UnderWater end)
		addBtn("179. Lower Pitch (0.85x)", T.btnSkyDeep, function() for _, d in ipairs(game:GetDescendants()) do if d:IsA("Sound") then if not M.origPitch then M.origPitch = {} end; if M.origPitch[d] == nil then M.origPitch[d] = d.PlaybackSpeed end; pcall(function() d.PlaybackSpeed = M.origPitch[d] * 0.85 end) end end end)
		addBtn("180. Restore Audio Pitch", T.btnActive, function() if M.origPitch then for s, v in pairs(M.origPitch) do if s and s.Parent then pcall(function() s.PlaybackSpeed = v end) end end end end)

		-- ── 181–190 • AVATAR & VISUAL SELF TOOLS ──
		addHdr("181–190 • AVATAR & SELF TOOLS")
		addBtn("181. Self Ice Blue Glow", T.btnIce, function() setSelfGlow(Color3.fromRGB(125, 211, 252)); M.toggles.selfNeon = true; for _, fn in ipairs(toggleSyncers) do fn() end; updateActiveCount() end)
		addBtn("182. Self Violet Glow", T.btnSky, function() setSelfGlow(Color3.fromRGB(192, 132, 252)); M.toggles.selfNeon = true; for _, fn in ipairs(toggleSyncers) do fn() end; updateActiveCount() end)
		addBtn("183. Self Sunset Orange Glow", T.btnSkyDeep, function() setSelfGlow(Color3.fromRGB(251, 146, 60)); M.toggles.selfNeon = true; for _, fn in ipairs(toggleSyncers) do fn() end; updateActiveCount() end)
		addBtn("184. Self White Halo Glow", T.btnIce, function() setSelfGlow(Color3.fromRGB(255, 255, 255)); M.toggles.selfNeon = true; for _, fn in ipairs(toggleSyncers) do fn() end; updateActiveCount() end)
		addToggle("selfPlastic", "185. Self SmoothPlastic", T.btnSky, function(on)
			local ch = player.Character; if not ch then return end
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					if M.origChar[d] == nil then M.origChar[d] = { t = d.Transparency, m = d.Material } end
					d.Material = on and Enum.Material.SmoothPlastic or M.origChar[d].m
				end
			end
		end)
		addToggle("selfMetal", "186. Self Metal Look", T.btnIce, function(on)
			local ch = player.Character; if not ch then return end
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					if M.origChar[d] == nil then M.origChar[d] = { t = d.Transparency, m = d.Material } end
					d.Material = on and Enum.Material.Metal or M.origChar[d].m
				end
			end
		end)
		addToggle("selfSemiClear", "187. Self Semi-Clear (0.3)", T.btnSkyDeep, function(on)
			local ch = player.Character; if not ch then return end
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					if M.origChar[d] == nil then M.origChar[d] = { t = d.Transparency, m = d.Material } end
					d.Transparency = on and 0.30 or M.origChar[d].t
				end
			end
		end)
		addToggle("hideAcc", "188. Hide Local Accessories", T.btnIce, function(on)
			local ch = player.Character; if not ch then return end
			for _, acc in ipairs(ch:GetChildren()) do
				if acc:IsA("Accessory") then
					for _, bp in ipairs(acc:GetDescendants()) do
						if bp:IsA("BasePart") then bp.LocalTransparencyModifier = on and 1 or 0 end
					end
				end
			end
		end)
		addBtn("189. Reset Local Accessories", T.btnActive, function()
			M.toggles.hideAcc = false
			local ch = player.Character
			if ch then
				for _, acc in ipairs(ch:GetChildren()) do
					if acc:IsA("Accessory") then
						for _, bp in ipairs(acc:GetDescendants()) do
							if bp:IsA("BasePart") then bp.LocalTransparencyModifier = 0 end
						end
					end
				end
			end
			for _, fn in ipairs(toggleSyncers) do fn() end; updateActiveCount()
		end)
		addBtn("190. Copy Avatar Rig Info", T.btnSky, function(b)
			local ch = player.Character; local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			local accN = 0; if ch then for _, x in ipairs(ch:GetChildren()) do if x:IsA("Accessory") then accN += 1 end end end
			copyTxt(string.format("Rig=%s | Acc=%d | Scale=%.2f", hum and hum.RigType.Name or "N/A", accN, (hum and hum:FindFirstChild("BodyHeightScale") and hum:FindFirstChild("BodyHeightScale").Value) or 1), b, "Rig Copied")
		end)

		-- ── 191–200 • WORKSPACE & UTILITY PRESETS ──
		addHdr("191–200 • WORKSPACE & UTILITIES")
		addBtn("191. Moon Gravity (50)", T.btnIce, function() workspace.Gravity = 50 end)
		addBtn("192. Zero-G Float (25)", T.btnSky, function() workspace.Gravity = 25 end)
		addBtn("193. Heavy Gravity (260)", T.btnSkyDeep, function() workspace.Gravity = 260 end)
		addBtn("194. Water Sunset Gold", T.btnIce, function() saveOrigWater(); workspace.Terrain.WaterTransparency = 0.55; workspace.Terrain.WaterColor = Color3.fromRGB(245, 175, 70) end)
		addBtn("195. Water Midnight Indigo", T.btnSky, function() saveOrigWater(); workspace.Terrain.WaterTransparency = 0.30; workspace.Terrain.WaterColor = Color3.fromRGB(28, 36, 98) end)
		addBtn("196. Water Lava Glow", T.btnSkyDeep, function() saveOrigWater(); workspace.Terrain.WaterTransparency = 0.15; workspace.Terrain.WaterColor = Color3.fromRGB(235, 85, 35) end)
		addBtn("197. Ultra Bright Exposure (+1.2)", T.btnIce, function() saveOrigLighting(); LightingSvc.ExposureCompensation = 1.2 end)
		addBtn("198. Dim Cinema Exposure (-0.8)", T.btnSky, function() saveOrigLighting(); LightingSvc.ExposureCompensation = -0.8 end)
		addBtn("199. Clear Fog (0–99999)", T.btnSkyDeep, function() saveOrigLighting(); LightingSvc.FogStart = 0; LightingSvc.FogEnd = 99999 end)
		addBtn("200. Copy Server Info Bundle", T.btnActive, function(b)
			local ch = player.Character; local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			copyTxt(string.format("Place=%d | Job=%s | Players=%d/%d | Pos=%s", game.PlaceId, game.JobId ~= "" and game.JobId or "Studio", #Players:GetPlayers(), Players.MaxPlayers, hrp and string.format("%.0f,%.0f,%.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z) or "N/A"), b, "Bundle Copied")
		end)

		local function resetAllMoreFx()
			setSelfGlow(nil)
			for d, o in pairs(M.origChar) do if d and d.Parent then pcall(function() d.Transparency = o.t; d.Material = o.m end) end end
			M.origChar = {}
			for _, nm in ipairs({"TerribleOnyxNoirCC","TerribleOnyxRoseCC","TerribleOnyxCyberCC","TerribleOnyxEmCC","TerribleOnyxSepiaCC","TerribleOnyxHC","TerribleOnyxCrisp","TerribleOnyxVivid","TerribleOnyxDesat","TerribleOnyxNV"}) do
				setColorFX(nm, 0, 0, nil, false)
			end
			M.topDown = false; M.deathNotify = false; M.chatHidden = false
			for d, tr in pairs(M.origDecals) do if d and d.Parent then pcall(function() d.Transparency = tr end) end end
			M.origDecals = {}
			for d, mat in pairs(M.origMats) do if d and d.Parent then pcall(function() d.Material = mat end) end end
			M.origMats = {}
			if M.origDecor ~= nil then pcall(function() workspace.Terrain.Decoration = M.origDecor end) end
			if M.origLighting then for k, v in pairs(M.origLighting) do LightingSvc[k] = v end end
			if M.origWater then for k, v in pairs(M.origWater) do workspace.Terrain[k] = v end end
			for s, v in pairs(M.origSounds) do if s and s.Parent then pcall(function() s.Volume = v end) end end
			if M.origReverb then SoundSvc.AmbientReverb = M.origReverb end
			if M.origPitch then for s, v in pairs(M.origPitch) do if s and s.Parent then pcall(function() s.PlaybackSpeed = v end) end end end
			toggleClassEnabled("ParticleEmitter", true); toggleClassEnabled("Trail", true); toggleClassEnabled("Beam", true)
			toggleClassEnabled("SurfaceGui", true); toggleClassEnabled("PointLight", true); toggleClassEnabled("SpotLight", true); toggleClassEnabled("SurfaceLight", true)
			for _, e in ipairs(LightingSvc:GetChildren()) do if e:IsA("PostEffect") then e.Enabled = true end end
			for k in pairs(M.hudState) do setHudVisible(k, false) end
			pcall(function() StarterGuiSvc:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, true) end)
			pcall(function()
				local tcs = game:GetService("TextChatService")
				if tcs:FindFirstChild("ChatWindowConfiguration") then tcs.ChatWindowConfiguration.Enabled = true end
				if tcs:FindFirstChild("ChatInputBarConfiguration") then tcs.ChatInputBarConfiguration.Enabled = true end
			end)
			camera.CameraType = Enum.CameraType.Custom; camera.FieldOfView = 70; Hub.fovVal = 70; workspace.Gravity = 196.2
			for k in pairs(M.toggles) do M.toggles[k] = false end
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end
		allOffBtn.MouseButton1Click:Connect(function() pcall(resetAllMoreFx) end)
		Hub.syncMoreToggles = function()
			for _, fn in ipairs(toggleSyncers) do fn() end
			updateActiveCount()
		end
		updateActiveCount()
		reflowMoreLayout()
	end)()

	-- Tab Bar
	local tabBar = Instance.new("ScrollingFrame")
	tabBar.Name, tabBar.Position, tabBar.Size, tabBar.BackgroundColor3, tabBar.BorderSizePixel, tabBar.ZIndex, tabBar.Parent =
		"TabBar", UDim2.fromOffset(cx, tby), UDim2.fromOffset(pw - cx - pad, tbh), T.headerBg, 0, 6, mf
	tabBar.ScrollingDirection, tabBar.ScrollBarThickness, tabBar.ScrollBarImageColor3, tabBar.ScrollBarImageTransparency, tabBar.AutomaticCanvasSize, tabBar.CanvasSize, tabBar.ElasticBehavior =
		Enum.ScrollingDirection.X, 3, T.borderFocus, 0.25, Enum.AutomaticSize.X, UDim2.fromOffset(0, 0), Enum.ElasticBehavior.WhenScrollable
	round(tabBar, 8) stroke(tabBar, T.borderSoft, 0.85, 0.2)

	local tPad = Instance.new("UIPadding")
	tPad.PaddingLeft, tPad.PaddingRight, tPad.PaddingTop, tPad.PaddingBottom, tPad.Parent = UDim.new(0, 3), UDim.new(0, 3), UDim.new(0, 2), UDim.new(0, 2), tabBar
	local tLay = Instance.new("UIListLayout")
	tLay.FillDirection, tLay.HorizontalAlignment, tLay.VerticalAlignment, tLay.Padding, tLay.SortOrder, tLay.Parent =
		Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center, UDim.new(0, 4), Enum.SortOrder.LayoutOrder, tabBar

	local tabBtns, curTab = {}, "Info"
	for idx, info in ipairs({{"Info",38,"Info"},{"Player",48,"Player"},{"Fly",34,"Fly"},{"Farm",42,"Farm"},{"Waypt",64,"Waypoints"},{"Target",48,"Target"},{"Combat",52,"Combat"},{"Visual",46,"Visual"},{"FOV",38,"FOV"},{"Anti",40,"Anti"},{"Extra",44,"Extra"},{"Boost",46,"Boost"},{"Shader",50,"Shader"},{"Fun",36,"Fun"},{"Note",40,"Notes"},{"Key",38,"Keys"},{"Util",58,"Utilities"},{"More",44,"More"}}) do
		local tb = Instance.new("TextButton")
		tb.Name, tb.LayoutOrder, tb.Size, tb.BackgroundColor3, tb.TextColor3, tb.Font, tb.TextSize, tb.Text, tb.BorderSizePixel, tb.ZIndex, tb.Parent =
			"Tab"..info[1], idx, UDim2.fromOffset(info[2], tbh - 5), T.pillBg, T.textSub, Enum.Font.GothamBold, 9.5, info[3], 0, 7, tabBar
		round(tb, 6)
		tabBtns[info[1]] = tb
	end

	-- Horizontal TabBar scroll cues (left/right arrows so users spot all 13 tabs)
	local function mkTabCue(side, sym, xAnchor, xPos)
		local b = Instance.new("TextButton")
		b.Name = "TabCue" .. side
		b.AnchorPoint = Vector2.new(xAnchor, 0)
		b.Position = UDim2.fromOffset(xPos, tby + 1)
		b.Size = UDim2.fromOffset(13, tbh - 4)
		b.BackgroundColor3 = T.btnActive
		b.BackgroundTransparency = 0.25
		b.BorderSizePixel = 0
		b.AutoButtonColor = false
		b.Font = Enum.Font.GothamBold
		b.TextSize = 11
		b.TextColor3 = T.textLight
		b.Text = sym
		b.ZIndex = 13
		b.Visible = false
		b.Parent = mf
		round(b, 6)
		return b
	end
	local tabLeftCue = mkTabCue("Left", "‹", 0, cx + 1)
	local tabRightCue = mkTabCue("Right", "›", 1, pw - pad - 1)
	local tabScrollTw = nil
	local function nudgeTabBar(delta)
		local maxX = math.max(0, tabBar.AbsoluteCanvasSize.X - tabBar.AbsoluteSize.X)
		local target = math.clamp(tabBar.CanvasPosition.X + delta, 0, maxX)
		if tabScrollTw then pcall(function() tabScrollTw:Cancel() end) end
		tabScrollTw = TweenService:Create(tabBar, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CanvasPosition = Vector2.new(target, 0) })
		tabScrollTw:Play()
	end
	tabLeftCue.MouseButton1Click:Connect(function() nudgeTabBar(-85) end)
	tabRightCue.MouseButton1Click:Connect(function() nudgeTabBar(85) end)
	local function updTabCues()
		local maxX = math.max(0, tabBar.AbsoluteCanvasSize.X - tabBar.AbsoluteSize.X)
		local curX = tabBar.CanvasPosition.X
		tabLeftCue.Visible = maxX > 6 and curX > 6
		tabRightCue.Visible = maxX > 6 and curX < (maxX - 6)
	end
	tabBar:GetPropertyChangedSignal("CanvasPosition"):Connect(updTabCues)
	tabBar:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(updTabCues)
	tabBar:GetPropertyChangedSignal("AbsoluteSize"):Connect(updTabCues)
	table.insert(scrollThemeUpdaters, function()
		local bg = Hub.darkTheme and Color3.fromRGB(56, 138, 240) or T.btnActive
		tabLeftCue.BackgroundColor3 = bg
		tabRightCue.BackgroundColor3 = bg
		tabBar.ScrollBarImageColor3 = Hub.darkTheme and Color3.fromRGB(96, 180, 255) or T.borderFocus
	end)
	scrollHints[tabBar] = updTabCues
	updTabCues()

	local function hidePanel()
		if isGuiLocked() then return end
		if Hub.closeWpDropdown then Hub.closeWpDropdown() end
		if Hub.ui and Hub.ui.hdrSearchDrop then Hub.ui.hdrSearchDrop.Visible = false end
		if Hub.closeExtraTweenMenu then Hub.closeExtraTweenMenu(true) elseif Hub.ui and Hub.ui.extraTweenMenu then Hub.ui.extraTweenMenu.Visible = false; if Hub.ui.extraTweenArrowBtn then Hub.ui.extraTweenArrowBtn.Text = "▼" end end
		dropMenu.Visible = false
		cancelPosTween()
		mf.Visible = false
		mf.Position = centerPos
	end

	local function showPanel()
		cancelPosTween()
		mf.Position = startPos
		mf.Visible = true
		posTween = TweenService:Create(mf, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = centerPos })
		posTween:Play()
	end

	local iosToggles = {}
	local function cleanToggleLabel(raw)
		if not raw then return "" end
		local s = tostring(raw)
		s = s:gsub("%s*:%s*ON$", ""):gsub("%s*:%s*OFF$", "")
		s = s:gsub("%s*ON$", ""):gsub("%s*OFF$", "")
		return s
	end

	local function styleTgl(b, on, onT, offT, offC)
		if not b then return end
		local meta = iosToggles[b]
		if not meta then
			local isNarrow = b.Size.X.Offset > 0 and b.Size.X.Offset < 105
			local tw, th = isNarrow and 20 or 26, isNarrow and 11 or 14
			local ks = isNarrow and 7 or 10
			local padR = tw + 8
			b.TextXAlignment = Enum.TextXAlignment.Left
			b.TextTruncate = Enum.TextTruncate.AtEnd
			local padObj = Instance.new("UIPadding")
			padObj.PaddingLeft = UDim.new(0, b:GetAttribute("UniHasDot") and 18 or (isNarrow and 5 or 7))
			padObj.PaddingRight = UDim.new(0, padR)
			padObj.Parent = b

			local swTrack = Instance.new("Frame")
			swTrack.Name = "IosSwitch"
			swTrack.AnchorPoint = Vector2.new(1, 0.5)
			swTrack.Position = UDim2.new(1, padR - 4, 0.5, 0)
			swTrack.Size = UDim2.fromOffset(tw, th)
			swTrack.BackgroundColor3 = Color3.fromRGB(203, 213, 225)
			swTrack.BorderSizePixel = 0
			swTrack.Active = false
			swTrack.ZIndex = b.ZIndex + 1
			swTrack.Parent = b
			round(swTrack, 99)

			local swKnob = Instance.new("Frame")
			swKnob.Name = "Knob"
			swKnob.AnchorPoint = Vector2.new(0, 0.5)
			swKnob.Position = UDim2.new(0, 2, 0.5, 0)
			swKnob.Size = UDim2.fromOffset(ks, ks)
			swKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			swKnob.BorderSizePixel = 0
			swKnob.Active = false
			swKnob.ZIndex = b.ZIndex + 2
			swKnob.Parent = swTrack
			round(swKnob, 99)
			stroke(swKnob, Color3.fromRGB(15, 23, 42), 0.5, 0.85)

			meta = { track = swTrack, knob = swKnob, onX = tw - ks - 2, state = nil, tw = nil }
			iosToggles[b] = meta
		end

		Hub.iosToggles = iosToggles
		local dark = Hub.darkTheme
		if Hub.rainbowTheme then
			local ph = (b:GetAttribute("UniRbPh") or 0) + ((Hub.rainbow and Hub.rainbow.hue) or 0)
			ph = ph % 1
			local col = Color3.fromHSV(ph, 0.88, 1)
			b.BackgroundColor3 = on and col or Color3.fromHSV(ph, 0.58, 0.27)
			b.TextColor3 = on and Color3.fromRGB(14, 16, 26) or Color3.fromHSV(ph, 0.16, 1)
		else
			b.BackgroundColor3 = dark and (on and Color3.fromRGB(24, 48, 38) or Color3.fromRGB(30, 41, 59)) or (on and Color3.fromRGB(236, 253, 245) or T.pillBg)
			b.TextColor3 = dark and Color3.fromRGB(232, 242, 255) or T.textInk
		end
		local chosen = on and onT or offT
		b.Text = cleanToggleLabel(chosen)

		local targetCol = on and Color3.fromRGB(52, 199, 89) or (dark and Color3.fromRGB(71, 85, 105) or Color3.fromRGB(203, 213, 225))
		local targetPos = on and UDim2.new(0, meta.onX, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
		if meta.state ~= on then
			meta.state = on
			if meta.tw then pcall(function() meta.tw:Cancel() end) end
			meta.tw = TweenService:Create(meta.knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = targetPos })
			meta.tw:Play()
			TweenService:Create(meta.track, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundColor3 = targetCol }):Play()
		else
			meta.track.BackgroundColor3 = targetCol
			meta.knob.Position = targetPos
		end
	end

	Hub.styleTgl = styleTgl
	local function styleMode(b, act)
		if not b then return end
		b:SetAttribute("UniHubModeOn", act and true or false)
		if Hub.rainbowTheme then
			local ph = ((b:GetAttribute("UniRbPh") or 0) + ((Hub.rainbow and Hub.rainbow.hue) or 0)) % 1
			local col = Color3.fromHSV(ph, 0.88, 1)
			b.BackgroundColor3 = act and col or Color3.fromHSV(ph, 0.58, 0.27)
			b.TextColor3 = act and Color3.fromRGB(14, 16, 26) or Color3.fromHSV(ph, 0.16, 1)
		else
			b.BackgroundColor3 = act and T.btnActive or T.btnSky
			b.TextColor3 = act and T.textLight or T.textInk
		end
	end

	local function getTargetSummary()
		if aimAllPlayers then return "All Players" end
		local picked = {}
		for _, p in ipairs(getOtherPlayers()) do
			if aimSelectedTargets[p.Name] then table.insert(picked, p.Name) end
		end
		if #picked == 0 then return "All Players" end
		if #picked == 1 then return picked[1] end
		return #picked .. " Players"
	end

	local function setGuiLockState(locked)
		aimMenuOpen = locked
		if locked then
			lockedFramePos = mf.Position
			mf.Active = false
			minBtn.Active = false
			minBtn.Text = "🔒"
			for k, tb in pairs(tabBtns) do
				tb.Active = (k == "Combat")
			end
		else
			mf.Active = true
			minBtn.Active = true
			minBtn.Text = "−"
			for _, tb in pairs(tabBtns) do
				tb.Active = true
			end
			if lockedFramePos then
				mf.Position = lockedFramePos
			end
		end
	end

	local rebuildAimTargetMenu
	rebuildAimTargetMenu = function()
		for _, ch in ipairs(dropMenu:GetChildren()) do
			if ch:IsA("TextButton") then ch:Destroy() end
		end
		local others = getOtherPlayers()
		for nm, val in pairs(aimSelectedTargets) do
			if val then
				local exists = false
				for _, p in ipairs(others) do if p.Name == nm then exists = true break end end
				if not exists then aimSelectedTargets[nm] = nil end
			end
		end

		local allBtn = Instance.new("TextButton")
		allBtn.Name, allBtn.LayoutOrder, allBtn.Size, allBtn.BorderSizePixel, allBtn.ZIndex, allBtn.Parent =
			"Opt_All", 1, UDim2.new(1, 0, 0, 17), 0, 25, dropMenu
		allBtn.Font, allBtn.TextSize = Enum.Font.GothamBold, 8.5
		allBtn.Text = (aimAllPlayers and "✓ " or "") .. "All Players"
		allBtn:SetAttribute("UniHubModeOn", aimAllPlayers and true or false)
		if not Hub.rainbowTheme then
			allBtn.BackgroundColor3 = aimAllPlayers and T.btnActive or T.btnSky
			allBtn.TextColor3 = aimAllPlayers and T.textLight or T.textInk
		end
		round(allBtn, 5)
		allBtn.MouseButton1Click:Connect(function()
			aimAllPlayers = true
			table.clear(aimSelectedTargets)
			targetDropBtn.Text = "Target: " .. getTargetSummary() .. " ▲"
			rebuildAimTargetMenu()
		end)

		local rowCount = 1
		for idx, p in ipairs(others) do
			rowCount += 1
			local sel = (not aimAllPlayers) and (aimSelectedTargets[p.Name] == true)
			local ib = Instance.new("TextButton")
			ib.Name, ib.LayoutOrder, ib.Size, ib.BorderSizePixel, ib.ZIndex, ib.Parent =
				"Opt_" .. (idx + 1), idx + 1, UDim2.new(1, 0, 0, 17), 0, 25, dropMenu
			ib.Font, ib.TextSize = Enum.Font.GothamBold, 8.5
			ib.Text = (sel and "✓ " or "+ ") .. p.Name
			ib:SetAttribute("UniHubModeOn", sel and true or false)
			if not Hub.rainbowTheme then
				ib.BackgroundColor3 = sel and T.btnActive or T.btnIce
				ib.TextColor3 = sel and T.textLight or T.textInk
			end
			round(ib, 5)
			ib.MouseButton1Click:Connect(function()
				if aimAllPlayers then
					aimAllPlayers = false
					table.clear(aimSelectedTargets)
				end
				aimSelectedTargets[p.Name] = not (aimSelectedTargets[p.Name] == true)
				local anySel = false
				for _, v in pairs(aimSelectedTargets) do if v then anySel = true break end end
				if not anySel then aimAllPlayers = true end
				targetDropBtn.Text = "Target: " .. getTargetSummary() .. " ▲"
				rebuildAimTargetMenu()
			end)
		end

		dropMenu.CanvasSize = UDim2.fromOffset(0, rowCount * 19 + 4)
	end

	local function refreshUi()
		flySpeedBox.Text, boostSpeedBox.Text, jumpBoostBox.Text = tostring(flySpeed), tostring(boostSpeedVal), tostring(jumpBoostVal)
		keyBtn.Text = waitingForKey and "..." or toggleKey.Name
		blk.Visible = blackScreenEnabled
		if curTab ~= "Combat" then
			dropMenu.Visible = false
			setGuiLockState(false)
		end
		if isGuiLocked() and lockedFramePos then
			mf.Position = lockedFramePos
		end
		for k, p in pairs(pages) do if p then p.Visible = (curTab == k) end end
		if curTab ~= "Player" and Hub.ui.autoEquipMenu and Hub.autoEquip then
			Hub.autoEquip.menuOpen = false
			Hub.ui.autoEquipMenu.Visible = false
		end
		if Hub.ui.wpScroll then Hub.ui.wpScroll.Visible = (curTab == "Waypt") end
		if curTab ~= "Waypt" and Hub.closeWpDropdown then Hub.closeWpDropdown() end
		if curTab ~= "Extra" and Hub.closeExtraTweenMenu then Hub.closeExtraTweenMenu(true) end
		if curTab ~= "Farm" then
			local cm = mf:FindFirstChild("FarmColMenu"); if cm then cm.Visible = false end
			local se = mf:FindFirstChild("FarmStepEditor"); if se then se.Visible = false end
			if Hub.farm then Hub.farm.collectMenuOpen = false end
		end
		for _, updFn in pairs(scrollHints) do updFn() end
		for k, tb in pairs(tabBtns) do
			if Hub.rainbowTheme then
				local ph = ((tb:GetAttribute("UniRbPh") or 0) + ((Hub.rainbow and Hub.rainbow.hue) or 0)) % 1
				local col = Color3.fromHSV(ph, 0.88, 1)
				local isAct = (curTab == k)
				tb.BackgroundColor3 = isAct and col or Color3.fromHSV(ph, 0.58, 0.27)
				tb.TextColor3 = isAct and Color3.fromRGB(14, 16, 26) or Color3.fromHSV(ph, 0.16, 1)
			else
				tb.BackgroundColor3 = (curTab == k) and T.btnActive or T.pillBg
				tb.TextColor3 = (curTab == k) and T.textLight or T.textSub
			end
		end

		local anySubEsp = espHighlightEnabled or espNameEnabled or espHpEnabled or espDistEnabled or espBoxEnabled or espSkeletonEnabled or Hub.espLineEnabled
		local anyEsp = (espPlayerEnabled or espNpcEnabled) and anySubEsp
		local anyCombat = aimLockEnabled or Hub.strongLockEnabled or silentAimEnabled or shiftLockEnabled or crosshairEnabled
		local anyAnti = antiAfkEnabled or antiFlingEnabled or antiVoidEnabled or antiHitEnabled
		local anyPlr = wallTpEnabled or anchorPlayerEnabled or safeFallEnabled or spinDodgeEnabled
		local anyWalk = boostSpeedEnabled or cframeSpeedEnabled or airWalkEnabled
		local anyVis = anyEsp or xrayEnabled or spectateEnabled
		local anyAct = flying or anyWalk or jumpBoostEnabled or cframeJumpEnabled or infJumpEnabled or bunnyHopEnabled or anyCombat or anyVis or anyAnti or anyPlr or noclip or blackScreenEnabled or Hub.tgt.enabled

		if flying then stLbl.Text = string.format("%s • %d", activeMode == "Freecam" and "FCam" or (activeMode or "CFly"), flySpeed)
		elseif anyCombat then stLbl.Text = (Hub.strongLockEnabled and "SLCK • ON") or (aimLockEnabled and "LOCK • ON") or (silentAimEnabled and "SLNT • ON") or "CMB • ON"
		elseif Hub.tgt.enabled then stLbl.Text = Hub.tgt.spam and "SPAM • ON" or "TGT • ON"
		elseif anyWalk then stLbl.Text = airWalkEnabled and "AIR • ON" or string.format("SPD • +%d", boostSpeedVal)
		elseif jumpBoostEnabled or infJumpEnabled or bunnyHopEnabled or cframeJumpEnabled then stLbl.Text = string.format("JMP • +%d", jumpBoostVal)
		elseif anyAnti then stLbl.Text = "ANTI • ON"
		elseif anyPlr then stLbl.Text = "PLR • ON"
		elseif blackScreenEnabled then stLbl.Text = "BLK • ON"
		elseif spectateEnabled then stLbl.Text = "SPEC • ON"
		elseif xrayEnabled then stLbl.Text = "XRAY • ON"
		elseif anyEsp then stLbl.Text = "ESP • ON"
		else stLbl.Text = string.format("FLY • %d", flySpeed) end

		if not Hub.rainbowTheme then
			pill.BackgroundColor3 = anyAct and T.btnActive or T.pillBg
			stLbl.TextColor3 = anyAct and T.textLight or T.textSub
			toggleBtn.BackgroundColor3 = anyAct and T.btnActive or T.panelBg
			tLbl.TextColor3 = anyAct and T.textLight or T.textInk
			dot.BackgroundColor3 = anyAct and T.dotLive or T.dotIdle
		end
		if Hub.rainbowTheme and Hub.tickRainbow then Hub.tickRainbow(true) end
		tLbl.Text = anyAct and (flying and (activeMode == "Freecam" and "FCam" or (activeMode or "Fly")) or "Active") or "Terrible Onyx"

		styleMode(cflyBtn, flying and activeMode == "CFly") styleMode(vflyBtn, flying and activeMode == "VFly")
		styleMode(sflyBtn, flying and activeMode == "SFly") styleMode(oflyBtn, flying and activeMode == "Ofly")
		styleMode(fcamBtn, flying and activeMode == "Freecam") styleMode(hflyBtn, flying and activeMode == "Hfly")
		styleMode(flyNoclipBtn, noclip)

		styleTgl(boostToggleBtn, boostSpeedEnabled, "Speed Boost: ON", "Speed Boost: OFF", T.btnSky)
		styleTgl(cfSpeedToggleBtn, cframeSpeedEnabled, "CFrame Speed: ON", "CFrame Speed: OFF", T.btnSky)
		styleTgl(airWalkBtn, airWalkEnabled, "Air Walk: ON", "Air Walk: OFF", T.btnIce)

		styleTgl(jumpToggleBtn, jumpBoostEnabled, "Jump Boost: ON", "Jump Boost: OFF", T.btnSky)
		styleTgl(cfJumpBtn, cframeJumpEnabled, "CFrame Jump: ON", "CFrame Jump: OFF", T.btnIce)
		styleTgl(infJumpBtn, infJumpEnabled, "Infinite Jump: ON", "Infinite Jump: OFF", T.btnIce)
		styleTgl(bhopBtn, bunnyHopEnabled, "Bunny Hop: ON", "Bunny Hop: OFF", T.btnIce)

		styleTgl(aimPlrBtn, aimPlayerEnabled, "Aim Player: ON", "Aim Player: OFF", T.btnSky)
		styleTgl(aimNpcBtn, aimNpcEnabled, "Aim NPC: ON", "Aim NPC: OFF", T.btnSky)
		styleTgl(aimLockBtn, aimLockEnabled, "Aim Lock: ON", "Aim Lock: OFF", T.btnSky)
		if Hub.ui.strongLockBtn then styleTgl(Hub.ui.strongLockBtn, Hub.strongLockEnabled, "Strong Lock: ON", "Strong Lock: OFF", T.btnSky) end
		styleTgl(silentAimBtn, silentAimEnabled, "Silent Aim: ON", "Silent Aim: OFF", T.btnSky)
		styleTgl(wallCheckBtn, wallCheckEnabled, "Wall Check: ON", "Wall Check: OFF", T.btnSky)
		targetDropBtn.Text = "Target: " .. getTargetSummary() .. (dropMenu.Visible and " ▲" or " ▼")
		styleTgl(shiftLockBtn, shiftLockEnabled, "Shift Lock: ON", "Shift Lock: OFF", T.btnIce)
		styleTgl(crosshairBtn, crosshairEnabled, "Crosshair: ON", "Crosshair: OFF", T.btnIce)

		styleTgl(espPlrBtn, espPlayerEnabled, "ESP Player: ON", "ESP Player: OFF", T.btnSky)
		styleTgl(espNpcBtn, espNpcEnabled, "ESP NPC: ON", "ESP NPC: OFF", T.btnSky)
		styleTgl(espHlBtn, espHighlightEnabled, "Highlight: ON", "Highlight: OFF", T.btnSky)
		styleTgl(espNameBtn, espNameEnabled, "Name: ON", "Name: OFF", T.btnSky)
		styleTgl(espHpBtn, espHpEnabled, "HP: ON", "HP: OFF", T.btnIce)
		styleTgl(espDistBtn, espDistEnabled, "Distance: ON", "Distance: OFF", T.btnIce)
		styleTgl(espBoxBtn, espBoxEnabled, "Box: ON", "Box: OFF", T.btnIce)
		styleTgl(espSkelBtn, espSkeletonEnabled, "Skeleton: ON", "Skeleton: OFF", T.btnSky)

		styleTgl(xrayBtn, xrayEnabled, "X-Ray: ON", "X-Ray: OFF", T.btnSky)
		if Hub.ui and Hub.ui.espLineBtn then
			styleTgl(Hub.ui.espLineBtn, Hub.espLineEnabled, "Line: ON", "Line: OFF", T.btnSky)
			Hub.ui.lineOrigBtn.Text = "From: " .. Hub.getLineOriginName()
			styleTgl(Hub.ui.antiSitBtn, Hub.antiSitEnabled, "Anti Sit: ON", "Anti Sit: OFF", T.btnSky)
			if Hub.ui.extraInstantPromptBtn then styleTgl(Hub.ui.extraInstantPromptBtn, (Hub.farm and Hub.farm.instantPromptOn) or false, "Instant Prompt: ON", "Instant Prompt: OFF", T.btnSkyDeep) end
			if Hub.ui.extraAutoPromptBtn then styleTgl(Hub.ui.extraAutoPromptBtn, (Hub.farm and Hub.farm.autoPromptOn) or false, "Auto Prompt: ON", "Auto Prompt: OFF", T.btnSky) end
			if Hub.ui.extraPromptBoostBtn then styleTgl(Hub.ui.extraPromptBoostBtn, (Hub.farm and Hub.farm.promptBoostOn) or false, "No Line of Sight / Range: ON", "No Line of Sight / Range: OFF", T.btnIce) end
			if Hub.ui.extraAutoClickDetBtn then styleTgl(Hub.ui.extraAutoClickDetBtn, (Hub.farm and Hub.farm.autoClickDetOn) or false, "Auto ClickDetector: ON", "Auto ClickDetector: OFF", T.btnSky) end
			if Hub.syncExtraTweenBtn then Hub.syncExtraTweenBtn() elseif Hub.ui.extraTweenModeBtn and Hub.tweenCfg then Hub.ui.extraTweenModeBtn.Text = "Tween: " .. tostring(Hub.tweenCfg.mode or "Normal") end
			if Hub.ui.tweenAllBtn then styleTgl(Hub.ui.tweenAllBtn, Hub.tweenAllFeatures == true, "Tween All Features: ON", "Tween All Features: OFF", T.btnSkyDeep) end
			if Hub.ui.autoSaveCacheBtn then styleTgl(Hub.ui.autoSaveCacheBtn, Hub.autoSaveCache ~= false, "Auto Save Cache: ON", "Auto Save Cache: OFF", T.btnActive) end
			if Hub.ui.extraTweenSpdBox and Hub.tweenCfg and not Hub.ui.extraTweenSpdBox:IsFocused() then Hub.ui.extraTweenSpdBox.Text = tostring(Hub.tweenCfg.speed or 80) end
			styleTgl(Hub.ui.spinBtn, spinDodgeEnabled, "Spin Dodge: ON", "Spin Dodge: OFF", T.btnSky)
			styleTgl(Hub.ui.zoomBtn, Hub.maxZoomUnlocked, "Zoom: 1200", "Zoom: Normal", T.btnIce)
			if curTab == "Waypt" and Hub.renderWaypoints then Hub.renderWaypoints() end
		if Hub.ui.kbToggleBtn then styleTgl(Hub.ui.kbToggleBtn, Hub.keyboardGuiOn, "Virtual Keyboard: ON", "Virtual Keyboard: OFF", T.pillBg) end
		end
		styleTgl(spectateBtn, spectateEnabled, "Spectate: ON", "Spectate: OFF", T.btnSkyDeep)
		targetPickerBtn.Text = "Player: " .. tostring(selectedTargetName)

		styleTgl(antiAfkBtn, antiAfkEnabled, "Anti AFK: ON", "Anti AFK: OFF", T.btnSky)
		styleTgl(antiFlingBtn, antiFlingEnabled, "Anti Fling: ON", "Anti Fling: OFF", T.btnSky)
		styleTgl(antiVoidBtn, antiVoidEnabled, "Anti Void: ON", "Anti Void: OFF", T.btnIce)
		styleTgl(antiHitBtn, antiHitEnabled, "Anti Hit: ON", "Anti Hit: OFF", T.btnIce)
		if Hub.antiExt then
			styleTgl(Hub.ui.antiRagdollBtn, Hub.antiExt.ragdoll, "Anti Ragdoll: ON", "Anti Ragdoll: OFF", T.btnSky)
			styleTgl(Hub.ui.antiStunBtn, Hub.antiExt.stun, "Anti Stun: ON", "Anti Stun: OFF", T.btnSky)
			styleTgl(Hub.ui.antiShakeBtn, Hub.antiExt.shake, "Anti Shake: ON", "Anti Shake: OFF", T.btnIce)
			styleTgl(Hub.ui.antiBlindBtn, Hub.antiExt.blind, "Anti Blind: ON", "Anti Blind: OFF", T.btnIce)
			styleTgl(Hub.ui.antiSlowBtn, Hub.antiExt.slow, "Anti Slow: ON", "Anti Slow: OFF", T.btnSky)
			styleTgl(Hub.ui.antiSwimBtn, Hub.antiExt.swim, "Anti Swim: ON", "Anti Swim: OFF", T.btnSky)
		end

		styleTgl(plrNoclipBtn, noclip, "Noclip: ON", "Noclip: OFF", T.btnSky)
		styleTgl(plrWallTpBtn, wallTpEnabled, "Wall Teleport: ON", "Wall Teleport: OFF", T.btnSky)
		styleTgl(plrAnchorBtn, anchorPlayerEnabled, "Anchor: ON", "Anchor: OFF", T.btnIce)
		styleTgl(safeFallBtn, safeFallEnabled, "Safe Fall: ON", "Safe Fall: OFF", T.btnIce)
		if Hub.safeMode and Hub.ui.safeModeBtn then
			styleTgl(Hub.ui.safeModeBtn, Hub.safeMode.enabled, "Safe Mode (<25% HP): ON", "Safe Mode (<25% HP): OFF", T.btnSkyDeep)
		end
		if Hub.moveExt then
			if Hub.ui.autoSprintBtn then styleTgl(Hub.ui.autoSprintBtn, Hub.moveExt.autoSprint, "Auto Sprint: ON", "Auto Sprint: OFF", T.btnSky) end
			if Hub.ui.moonWalkBtn then styleTgl(Hub.ui.moonWalkBtn, Hub.moveExt.moonWalk, "Moon Walk: ON", "Moon Walk: OFF", T.btnSkyDeep) end
			if Hub.ui.lowGravBtn then styleTgl(Hub.ui.lowGravBtn, Hub.moveExt.lowGrav, "Low Gravity: ON", "Low Gravity: OFF", T.btnSky) end
			if Hub.ui.lowGravBox and not Hub.ui.lowGravBox:IsFocused() then
				Hub.ui.lowGravBox.Text = tostring(Hub.moveExt.lowGravVal or 60)
			end
			if Hub.ui.clickTpToolBtn and Hub.clickTp then
				styleTgl(Hub.ui.clickTpToolBtn, Hub.clickTp.hasTool, "Click TP Tool: ON", "Click TP Tool: OFF", T.btnSkyDeep)
			end
			if Hub.plrExtra then
				if Hub.ui.walkWaterBtn then styleTgl(Hub.ui.walkWaterBtn, Hub.plrExtra.walkWater, "Walk on Water: ON", "Walk on Water: OFF", T.btnSkyDeep) end
				if Hub.ui.invisBtn then styleTgl(Hub.ui.invisBtn, Hub.plrExtra.invisLocal, "Invisible (Local): ON", "Invisible (Local): OFF", T.btnSkyDeep) end
				if Hub.ui.walkAroundBtn then styleTgl(Hub.ui.walkAroundBtn, Hub.plrExtra.walkAround, "Walk Around: ON", "Walk Around: OFF", T.btnSky) end
				if Hub.ui.walkAroundRadBox and not Hub.ui.walkAroundRadBox:IsFocused() then
					Hub.ui.walkAroundRadBox.Text = tostring(Hub.plrExtra.walkAroundRadius or 18)
				end
			if Hub.ui.swimAirBtn and Hub.swimAir then styleTgl(Hub.ui.swimAirBtn, Hub.swimAir.enabled, "Swim in Air: ON", "Swim in Air: OFF", T.btnSkyDeep) end
				if Hub.ui.camFaceBtn then styleTgl(Hub.ui.camFaceBtn, Hub.plrExtra.camFace, "Face Camera: ON", "Face Camera: OFF", T.btnSky) end
			end
			if Hub.farm and Hub.ui.farmSafeBtn then
				styleTgl(Hub.ui.farmSafeBtn, Hub.farm.safeOn, "Auto Safe Zone: ON", "Auto Safe Zone: OFF", T.btnSkyDeep)
				if Hub.ui.farmCollectBtn then styleTgl(Hub.ui.farmCollectBtn, Hub.farm.collectOn, "Auto Collect: ON", "Auto Collect: OFF", T.btnSkyDeep) end
				if Hub.ui.farmMoveModeBtn then Hub.ui.farmMoveModeBtn.Text = "Move: " .. tostring(Hub.farm.moveMode or "TP") .. " ▾" end
				if Hub.ui.farmAutoTouchBtn then styleTgl(Hub.ui.farmAutoTouchBtn, Hub.farm.autoTouchOn, "Auto Touch: ON", "Auto Touch: OFF", T.btnSky) end
				if Hub.ui.farmAutoRescanBtn then styleTgl(Hub.ui.farmAutoRescanBtn, Hub.farm.autoRescanOn, "Smart Rescan: ON", "Smart Rescan: OFF", T.btnIce) end
				if Hub.ui.farmRunBtn then styleTgl(Hub.ui.farmRunBtn, Hub.farm.running, "Run Steps: ON", "Run Steps: OFF", T.btnActive) end
				if Hub.ui.farmLoopBtn then styleTgl(Hub.ui.farmLoopBtn, Hub.farm.loop, "Loop: ON", "Loop: OFF", T.btnSky) end
			end
		end
		if Hub.ui.blackScrBtn then
			styleTgl(Hub.ui.blackScrBtn, blackScreenEnabled, "Black Screen: ON", "Black Screen: OFF", T.btnIce)
		end
		if Hub.ui and Hub.ui.fbBtn then
			if Hub.ui.espItemBtn then styleTgl(Hub.ui.espItemBtn, Hub.espItemEnabled, "ESP Item: ON", "ESP Item: OFF", T.btnSkyDeep) end
			styleTgl(Hub.ui.fbBtn, Hub.fullbright, "Fullbright: ON", "Fullbright: OFF", T.btnSky)
			styleTgl(Hub.ui.fogBtn, Hub.noFog, "No Fog: ON", "No Fog: OFF", T.btnSky)
			Hub.ui.fovBox.Text = tostring(Hub.fovVal)
			if Hub.ui.camZoomBox then Hub.ui.camZoomBox.Text = tostring(Hub.camZoomDist) end
			if Hub.ui.cam1stBtn then styleMode(Hub.ui.cam1stBtn, Hub.camViewMode == 1) end
			if Hub.ui.cam3rdBtn then styleMode(Hub.ui.cam3rdBtn, Hub.camViewMode == 3) end
			if Hub.ui.camResetBtn then styleMode(Hub.ui.camResetBtn, Hub.camViewMode == 0) end
			if Hub.ui.fovLockBtn then styleTgl(Hub.ui.fovLockBtn, Hub.fovLocked, "Lock FOV: ON", "Lock FOV: OFF") end
			Hub.ui.gravBox.Text = tostring(Hub.gravityVal)
			styleTgl(Hub.ui.muteBtn, Hub.muteOn, "Mute: ON", "Mute: OFF", T.btnSky)
			Hub.ui.tpPlrBtn.Text = "Teleport: " .. tostring(selectedTargetName)
			local tg = Hub.tgt
			styleTgl(Hub.ui.tgtToggle, tg.enabled and not tg.spam, "Target: ON", "Target: OFF", T.btnSky)
			styleTgl(Hub.ui.tgtSpamBtn, tg.enabled and tg.spam, "Spam TP: ON", "Spam TP: OFF", T.btnSky)
			Hub.ui.tgtStyleBtn.Text = "Style: " .. Hub.tgtStyleLabel[tg.style] .. " ▼"
			local tgTxt
			if tg.name ~= "Auto" then tgTxt = tg.name
			elseif tg.auto == "Off" then tgTxt = "none"
			elseif tg.enabled and tg.current then tgTxt = "Auto • " .. tg.current.Name
			else tgTxt = "Auto • " .. Hub.tgtAutoLabel[tg.auto] end
			Hub.ui.tgtPicker.Text = "Player: " .. tgTxt
			if Hub.ui.tgtNpcPicker then
				Hub.ui.tgtNpcPicker.Text = (tg.npcName and tg.npcName ~= "") and ("NPC: " .. tg.npcName) or "NPC: Off"
			end
			Hub.ui.tgtAutoBtn.Text = "Auto: " .. Hub.tgtAutoLabel[tg.auto] .. " ▼"
			Hub.ui.tgtMoveBtn.Text = "Move: " .. Hub.tgtMoveLabel[tg.move] .. " ▼"
			if not Hub.ui.tgtDistBox:IsFocused() then Hub.ui.tgtDistBox.Text = tostring(tg.dist) end
			if not Hub.ui.tgtHeightBox:IsFocused() then Hub.ui.tgtHeightBox.Text = tostring(tg.height) end
			if Hub.shaderRefresh then Hub.shaderRefresh() end
			Hub.ui.themeBtn.Text = "Theme: " .. tostring(Hub.themeMode or "Rainbow")
			if Hub.ui.autoHopMemBtn and Hub.autoHopMem then
				styleTgl(Hub.ui.autoHopMemBtn, Hub.autoHopMem.enabled, "Auto Hop at High Memory: ON", "Auto Hop at High Memory: OFF", T.btnSkyDeep)
			end
			if Hub.ui.autoHopMemBox and Hub.autoHopMem and not Hub.ui.autoHopMemBox:IsFocused() then
				Hub.ui.autoHopMemBox.Text = tostring(Hub.autoHopMem.limitMb)
			end
			if Hub.ui.perfHudBtn and Hub.perfHud then
				styleTgl(Hub.ui.perfHudBtn, Hub.perfHud.enabled, "Performance Monitor HUD: ON", "Performance Monitor HUD: OFF", T.btnSky)
			end
			if Hub.ui.visFpsPingBtn and Hub.perfHud then
				styleTgl(Hub.ui.visFpsPingBtn, Hub.perfHud.enabled, "Show FPS & Ping: ON", "Show FPS & Ping: OFF", T.btnSkyDeep)
			end
			if Hub.visExtra then
				if Hub.ui.hideNamesBtn then styleTgl(Hub.ui.hideNamesBtn, Hub.visExtra.hideNames, "Hide Overhead Names: ON", "Hide Overhead Names: OFF", T.btnSky) end
				if Hub.ui.liftShadowsBtn then styleTgl(Hub.ui.liftShadowsBtn, Hub.visExtra.liftShadows, "Brighten Shadows: ON", "Brighten Shadows: OFF", T.btnIce) end
			end
			if Hub.ui.autoEquipBtn and Hub.autoEquip then
				styleTgl(Hub.ui.autoEquipBtn, Hub.autoEquip.enabled, "Auto Equip Tool: ON", "Auto Equip Tool: OFF", T.btnSky)
				if Hub.updateAutoEquipLabel then Hub.updateAutoEquipLabel() end
			end
			if Hub.ui.autoRejoinBtn then
				styleTgl(Hub.ui.autoRejoinBtn, Hub.autoRejoinOn, "Auto Rejoin on Disconnect: ON", "Auto Rejoin on Disconnect: OFF", T.btnSkyDeep)
			end
		end
	end

	local function cyclePlr(step)
		local opts = { "Random" }
		for _, p in ipairs(getOtherPlayers()) do table.insert(opts, p.Name) end
		local idx = 1
		for i, nm in ipairs(opts) do if nm == selectedTargetName then idx = i break end end
		selectedTargetName = opts[((idx - 1 + step) % #opts) + 1]
		if spectateEnabled then startSpectate() end
		refreshUi()
	end

	for k, tb in pairs(tabBtns) do
		tb.MouseButton1Click:Connect(function()
			if isGuiLocked() and k ~= "Combat" then return end
			if Hub.closeExtraTweenMenu then Hub.closeExtraTweenMenu(true) end
			curTab = k
			refreshUi()
		end)
	end

	-- ── Header Feature Search (right next to FPS | Ping) ──
	;(function()
		local sBox = Hub.ui.hdrSearchBox
		if sBox then
			local sDrop = Instance.new("Frame")
			sDrop.Name = "HdrSearchDrop"
			sDrop.Position = UDim2.fromOffset(cx + 30, pad + hh + 2)
			sDrop.Size = UDim2.fromOffset(math.max(170, pw - cx - pad - 32), 0)
			sDrop.BackgroundColor3 = T.panelBg
			sDrop.BackgroundTransparency = 0.04
			sDrop.BorderSizePixel = 0
			sDrop.ClipsDescendants = true
			sDrop.Visible = false
			sDrop.ZIndex = 60
			sDrop.Parent = mf
			round(sDrop, 7)
			local sDropStroke = stroke(sDrop, T.borderFocus, 1, 0.2)

			local sList = Instance.new("ScrollingFrame")
			sList.Name = "HdrSearchList"
			sList.Size = UDim2.fromScale(1, 1)
			sList.BackgroundTransparency = 1
			sList.BorderSizePixel = 0
			sList.ScrollingDirection = Enum.ScrollingDirection.Y
			sList.ScrollBarThickness = 3
			sList.ScrollBarImageColor3 = T.borderFocus
			sList.CanvasSize = UDim2.fromOffset(0, 0)
			sList.ZIndex = 61
			sList.Parent = sDrop
			local sPad = Instance.new("UIPadding", sList)
			sPad.PaddingLeft, sPad.PaddingRight, sPad.PaddingTop, sPad.PaddingBottom = UDim.new(0, 3), UDim.new(0, 3), UDim.new(0, 3), UDim.new(0, 3)
			local sLay = Instance.new("UIListLayout", sList)
			sLay.Padding = UDim.new(0, 2)
			sLay.SortOrder = Enum.SortOrder.LayoutOrder

			local currentMatches = {}

			local function cleanBtnText(t)
				if type(t) ~= "string" then return "" end
				local s = t:gsub("^%s+", ""):gsub("%s+$", "")
				s = s:gsub("%s*:%s*ON$", ""):gsub("%s*:%s*OFF$", "")
				s = s:gsub("%s*▾$", ""):gsub("%s*▼$", "")
				return s
			end

			local function collectFeatures()
				local out, seen = {}, {}
				for tabName, pageObj in pairs(pages) do
					if pageObj and pageObj.Parent then
						for _, desc in ipairs(pageObj:GetDescendants()) do
							if desc:IsA("TextButton") and desc.Visible then
								local raw = cleanBtnText(desc.Text)
								if #raw >= 2 and #raw <= 44 and raw ~= "+" and raw ~= "-" and raw ~= "×" and raw ~= "Reset" and raw ~= "Try" and raw ~= "Clr" and raw ~= "Del" then
									local key = tabName .. "|" .. raw:lower()
									if not seen[key] then
										seen[key] = true
										table.insert(out, {
											tab = tabName,
											page = pageObj,
											btn = desc,
											label = raw,
											search = (raw .. " " .. tostring(desc.Name) .. " " .. tabName):lower(),
										})
									end
								end
							end
						end
					end
				end
				table.sort(out, function(a, b)
					if a.tab == b.tab then return a.label < b.label end
					return a.tab < b.tab
				end)
				return out
			end

			local function flashTarget(btn)
				if not btn or not btn.Parent then return end
				local hl = Instance.new("UIStroke")
				hl.Color = Color3.fromRGB(250, 204, 21)
				hl.Thickness = 2
				hl.Transparency = 0
				hl.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				hl.Parent = btn
				task.delay(1.3, function()
					if hl and hl.Parent then
						local tw = TweenService:Create(hl, TweenInfo.new(0.45), { Transparency = 1 })
						tw:Play()
						task.delay(0.5, function() if hl and hl.Parent then hl:Destroy() end end)
					end
				end)
			end

			local function jumpToFeature(item)
				if not item then return end
				if isGuiLocked() and item.tab ~= "Combat" then return end
				sDrop.Visible = false
				if Hub.closeExtraTweenMenu then Hub.closeExtraTweenMenu(true) end
				curTab = item.tab
				refreshUi()
				task.defer(function()
					local tb = tabBtns[item.tab]
					if tb and tabBar then
						local tx = math.max(0, (tb.AbsolutePosition.X - tabBar.AbsolutePosition.X) + tabBar.CanvasPosition.X - 36)
						local maxX = math.max(0, tabBar.AbsoluteCanvasSize.X - tabBar.AbsoluteSize.X)
						tabBar.CanvasPosition = Vector2.new(math.clamp(tx, 0, maxX), 0)
					end
					if item.page and item.page:IsA("ScrollingFrame") and item.btn and item.btn.Parent then
						local dy = (item.btn.AbsolutePosition.Y - item.page.AbsolutePosition.Y) + item.page.CanvasPosition.Y - 24
						local maxY = math.max(0, item.page.AbsoluteCanvasSize.Y - item.page.AbsoluteSize.Y)
						item.page.CanvasPosition = Vector2.new(0, math.clamp(dy, 0, maxY))
					end
					flashTarget(item.btn)
				end)
			end

			local function rebuildSearch()
				for _, ch in ipairs(sList:GetChildren()) do
					if ch:IsA("TextButton") or ch:IsA("TextLabel") then ch:Destroy() end
				end
				currentMatches = {}
				local q = (sBox.Text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
				if q == "" then
					sDrop.Visible = false
					return
				end
				local all = collectFeatures()
				for _, item in ipairs(all) do
					if item.search:find(q, 1, true) then
						table.insert(currentMatches, item)
						if #currentMatches >= 12 then break end
					end
				end
				local isDark = Hub.darkTheme or Hub.rainbowTheme
				sDrop.BackgroundColor3 = isDark and Color3.fromRGB(22, 31, 48) or T.panelBg
				sDropStroke.Color = isDark and Color3.fromRGB(96, 180, 255) or T.borderFocus
				if #currentMatches == 0 then
					local none = Instance.new("TextLabel")
					none.Size = UDim2.new(1, 0, 0, 20)
					none.BackgroundTransparency = 1
					none.Font = Enum.Font.Gotham
					none.TextSize = 8.5
					none.TextColor3 = isDark and Color3.fromRGB(148, 175, 214) or T.textSub
					none.Text = "No features found"
					none.ZIndex = 62
					none.Parent = sList
					sList.CanvasSize = UDim2.fromOffset(0, 26)
					sDrop.Size = UDim2.fromOffset(sDrop.Size.X.Offset, 26)
					sDrop.Visible = true
					return
				end
				for idx, item in ipairs(currentMatches) do
					local row = Instance.new("TextButton")
					row.LayoutOrder = idx
					row.Size = UDim2.new(1, 0, 0, 19)
					row.BackgroundColor3 = isDark and Color3.fromRGB(32, 44, 68) or T.btnSky
					row.BorderSizePixel = 0
					row.TextColor3 = isDark and Color3.fromRGB(235, 243, 255) or T.textInk
					row.Font = Enum.Font.GothamBold
					row.TextSize = 8
					row.TextXAlignment = Enum.TextXAlignment.Left
					row.TextTruncate = Enum.TextTruncate.AtEnd
					row.Text = string.format("[%s]  %s", item.tab, item.label)
					row.ZIndex = 62
					row.Parent = sList
					round(row, 4)
					local rp = Instance.new("UIPadding", row)
					rp.PaddingLeft = UDim.new(0, 6)
					row.Activated:Connect(function()
						jumpToFeature(item)
					end)
				end
				local totalH = #currentMatches * 21 + 4
				sList.CanvasSize = UDim2.fromOffset(0, totalH)
				sDrop.Size = UDim2.fromOffset(sDrop.Size.X.Offset, math.min(totalH, 138))
				sDrop.Visible = true
			end

			sBox:GetPropertyChangedSignal("Text"):Connect(rebuildSearch)
			sBox.Focused:Connect(function()
				if (sBox.Text or "") ~= "" then rebuildSearch() end
			end)
			sBox.FocusLost:Connect(function(enterPressed)
				if enterPressed and #currentMatches > 0 then
					jumpToFeature(currentMatches[1])
				end
				task.delay(0.18, function()
					if not sBox:IsFocused() then sDrop.Visible = false end
				end)
			end)
			table.insert(scrollThemeUpdaters, function()
				local isDark = Hub.darkTheme or Hub.rainbowTheme
				sBox.BackgroundColor3 = isDark and Color3.fromRGB(20, 28, 44) or T.pillBg
				sBox.TextColor3 = isDark and Color3.fromRGB(235, 243, 255) or T.textInk
				sBox.PlaceholderColor3 = isDark and Color3.fromRGB(148, 175, 214) or T.textSub
				if Hub.ui.hdrSearchStroke then Hub.ui.hdrSearchStroke.Color = isDark and Color3.fromRGB(72, 110, 168) or T.borderSoft end
			end)
			Hub.ui.hdrSearchDrop = sDrop
		end
	end)()

	local function tglFly(m)
		if flying and activeMode == m then stopFly() else startFly(m) end
		refreshUi()
	end
	cflyBtn.MouseButton1Click:Connect(function() tglFly("CFly") end)
	vflyBtn.MouseButton1Click:Connect(function() tglFly("VFly") end)
	sflyBtn.MouseButton1Click:Connect(function() tglFly("SFly") end)
	oflyBtn.MouseButton1Click:Connect(function() tglFly("Ofly") end)
	fcamBtn.MouseButton1Click:Connect(function() tglFly("Freecam") end)
	hflyBtn.MouseButton1Click:Connect(function() tglFly("Hfly") end)
	flyNoclipBtn.MouseButton1Click:Connect(function() setNoclip(not noclip, refreshUi) end)

	flyMinusBtn.MouseButton1Click:Connect(function() flySpeed = math.max(CFG.minSpeed, math.floor(flySpeed - CFG.flyStep)) refreshUi() end)
	flyPlusBtn.MouseButton1Click:Connect(function() flySpeed = math.floor(flySpeed + CFG.flyStep) refreshUi() end)
	flySpeedBox.FocusLost:Connect(function() local n = tonumber(flySpeedBox.Text:match("%-?%d+")) if n then flySpeed = math.floor(n) end refreshUi() end)

	local function holdDir(b, d)
		b.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then verticalDir = d end end)
		b.InputEnded:Connect(function(i) if (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1) and verticalDir == d then verticalDir = 0 end end)
	end
	holdDir(upBtn, 1) holdDir(downBtn, -1)

	setKeyBtn.MouseButton1Click:Connect(function() waitingForKey = true refreshUi() end)
	keyBtn.MouseButton1Click:Connect(function() if flying then stopFly() else startFly(activeMode or "CFly") end refreshUi() end)

	boostMinusBtn.MouseButton1Click:Connect(function() boostSpeedVal = math.max(0, math.floor(boostSpeedVal - CFG.boostStep)) refreshUi() end)
	boostPlusBtn.MouseButton1Click:Connect(function() boostSpeedVal = math.floor(boostSpeedVal + CFG.boostStep) refreshUi() end)
	boostSpeedBox.FocusLost:Connect(function() local n = tonumber(boostSpeedBox.Text:match("%-?%d+")) if n then boostSpeedVal = math.max(0, math.floor(n)) end refreshUi() end)
	boostToggleBtn.MouseButton1Click:Connect(function()
		boostSpeedEnabled = not boostSpeedEnabled
		if not boostSpeedEnabled and not (flying and activeMode == "Hfly") then restoreWalk() end
		refreshUi()
	end)
	cfSpeedToggleBtn.MouseButton1Click:Connect(function() cframeSpeedEnabled = not cframeSpeedEnabled refreshUi() end)
	airWalkBtn.MouseButton1Click:Connect(function()
		airWalkEnabled = not airWalkEnabled
		if airWalkEnabled then
			local _, hrp, hum = getChar()
			local fo = (hrp and hum and math.max(2.8, (hum.HipHeight or 2) + hrp.Size.Y * 0.5 + 0.15)) or 3.15
			airWalkFloorY = hrp and (hrp.Position.Y - fo - 0.05) or nil
		else destroyAirStep() end
		refreshUi()
	end)

	local function updJumpUi() local _, _, hum = getChar() if hum then applyJumpBoost(hum) end refreshUi() end
	jumpMinusBtn.MouseButton1Click:Connect(function() jumpBoostVal = math.max(0, math.floor(jumpBoostVal - CFG.jumpStep)) updJumpUi() end)
	jumpPlusBtn.MouseButton1Click:Connect(function() jumpBoostVal = math.floor(jumpBoostVal + CFG.jumpStep) updJumpUi() end)
	jumpBoostBox.FocusLost:Connect(function() local n = tonumber(jumpBoostBox.Text:match("%-?%d+")) if n then jumpBoostVal = math.max(0, math.floor(n)) end updJumpUi() end)
	jumpToggleBtn.MouseButton1Click:Connect(function() jumpBoostEnabled = not jumpBoostEnabled updJumpUi() end)
	cfJumpBtn.MouseButton1Click:Connect(function() cframeJumpEnabled = not cframeJumpEnabled refreshUi() end)
	infJumpBtn.MouseButton1Click:Connect(function() infJumpEnabled = not infJumpEnabled refreshUi() end)
	bhopBtn.MouseButton1Click:Connect(function()
		bunnyHopEnabled = not bunnyHopEnabled
		Hub.bhopCd = 0
		if bunnyHopEnabled then
			local _, hrp, hum = getChar()
			if hum and hrp and isGrounded(hum, hrp) then
				Hub.bhopCd = 0.06
				autoJump(hum, hrp)
			end
		end
		refreshUi()
	end)

	-- Combat Events
	aimPlrBtn.MouseButton1Click:Connect(function() aimPlayerEnabled = not aimPlayerEnabled refreshUi() end)
	aimNpcBtn.MouseButton1Click:Connect(function() aimNpcEnabled = not aimNpcEnabled refreshUi() end)
	aimLockBtn.MouseButton1Click:Connect(function() aimLockEnabled = not aimLockEnabled refreshUi() end)
	if Hub.ui.strongLockBtn then
		Hub.ui.strongLockBtn.MouseButton1Click:Connect(function()
			Hub.strongLockEnabled = not Hub.strongLockEnabled
			if Hub.saveUiSelections then Hub.saveUiSelections() end
			refreshUi()
		end)
	end
	silentAimBtn.MouseButton1Click:Connect(function()
		silentAimEnabled = not silentAimEnabled
		if silentAimEnabled then setupSilentAimHook() else silentAimActive = false silentAimPos = nil end
		refreshUi()
	end)
	wallCheckBtn.MouseButton1Click:Connect(function() wallCheckEnabled = not wallCheckEnabled refreshUi() end)
	targetDropBtn.MouseButton1Click:Connect(function()
		local nextOpen = not dropMenu.Visible
		if nextOpen then
			rebuildAimTargetMenu()
			dropMenu.Visible = true
			setGuiLockState(true)
		else
			dropMenu.Visible = false
			setGuiLockState(false)
		end
		refreshUi()
	end)
	shiftLockBtn.MouseButton1Click:Connect(function() setShiftLock(not shiftLockEnabled) refreshUi() end)
	crosshairBtn.MouseButton1Click:Connect(function() setCrosshair(not crosshairEnabled) refreshUi() end)

	espPlrBtn.MouseButton1Click:Connect(function()
		espPlayerEnabled = not espPlayerEnabled
		if not espPlayerEnabled then
			for _, r in pairs(plrEspRecords) do hideRecordVisuals(r) end
		end
		refreshUi()
	end)
	espNpcBtn.MouseButton1Click:Connect(function()
		espNpcEnabled = not espNpcEnabled
		syncNpcEspPool()
		refreshUi()
	end)
	espHlBtn.MouseButton1Click:Connect(function() espHighlightEnabled = not espHighlightEnabled refreshUi() end)
	espNameBtn.MouseButton1Click:Connect(function() espNameEnabled = not espNameEnabled refreshUi() end)
	espHpBtn.MouseButton1Click:Connect(function() espHpEnabled = not espHpEnabled refreshUi() end)
	espDistBtn.MouseButton1Click:Connect(function() espDistEnabled = not espDistEnabled refreshUi() end)
	espBoxBtn.MouseButton1Click:Connect(function() espBoxEnabled = not espBoxEnabled refreshUi() end)
	espSkelBtn.MouseButton1Click:Connect(function() espSkeletonEnabled = not espSkeletonEnabled refreshUi() end)
	xrayBtn.MouseButton1Click:Connect(function() setXray(not xrayEnabled) refreshUi() end)
	local function openVisualPicker()
		Hub.openPicker(targetPickerBtn, {
			searchable = true,
			current = selectedTargetName,
			options = function() return Hub.playerOptions("🎲 Random", "Random") end,
			onPick = function(v)
				selectedTargetName = v
				if spectateEnabled then startSpectate() end
				refreshUi()
			end,
		})
	end
	targetPickerBtn.MouseButton1Click:Connect(openVisualPicker)
	nextPlrBtn.MouseButton1Click:Connect(openVisualPicker)
	spectateBtn.MouseButton1Click:Connect(function() if not spectateEnabled then startSpectate() else stopSpectate() end refreshUi() end)

	antiAfkBtn.MouseButton1Click:Connect(function() setAntiAfk(not antiAfkEnabled) refreshUi() end)
	Hub.ui.antiRagdollBtn.MouseButton1Click:Connect(function()
		Hub.antiExt.ragdoll = not Hub.antiExt.ragdoll
		local _, _, hum = getChar()
		if hum and not Hub.antiExt.ragdoll then
			pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true) hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true) end)
		end
		refreshUi()
	end)
	Hub.ui.antiStunBtn.MouseButton1Click:Connect(function() Hub.antiExt.stun = not Hub.antiExt.stun refreshUi() end)
	Hub.ui.antiShakeBtn.MouseButton1Click:Connect(function() Hub.antiExt.shake = not Hub.antiExt.shake refreshUi() end)
	Hub.ui.antiBlindBtn.MouseButton1Click:Connect(function() Hub.antiExt.blind = not Hub.antiExt.blind refreshUi() end)
	Hub.ui.antiSlowBtn.MouseButton1Click:Connect(function() Hub.antiExt.slow = not Hub.antiExt.slow refreshUi() end)
	Hub.ui.antiSwimBtn.MouseButton1Click:Connect(function()
		Hub.antiExt.swim = not Hub.antiExt.swim
		local _, _, hum = getChar()
		if hum and not Hub.antiExt.swim then pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, true) end) end
		refreshUi()
	end)
	antiFlingBtn.MouseButton1Click:Connect(function() antiFlingEnabled = not antiFlingEnabled if antiFlingEnabled then applyAntiFling() end refreshUi() end)
	antiVoidBtn.MouseButton1Click:Connect(function() antiVoidEnabled = not antiVoidEnabled if antiVoidEnabled then captureSpawn() scanHazards() end refreshUi() end)
	antiHitBtn.MouseButton1Click:Connect(function()
		antiHitEnabled = not antiHitEnabled
		if antiHitEnabled then syncAntiHit() else table.clear(antiHitTargets) end
		refreshUi()
	end)

	plrNoclipBtn.MouseButton1Click:Connect(function() setNoclip(not noclip, refreshUi) end)
	plrWallTpBtn.MouseButton1Click:Connect(function() wallTpEnabled = not wallTpEnabled refreshUi() end)
	plrAnchorBtn.MouseButton1Click:Connect(function() setAnchorPlr(not anchorPlayerEnabled) refreshUi() end)
	safeFallBtn.MouseButton1Click:Connect(function() safeFallEnabled = not safeFallEnabled refreshUi() end)
	Hub.ui.safeModeBtn.MouseButton1Click:Connect(function()
		Hub.safeMode.enabled = not Hub.safeMode.enabled
		if not Hub.safeMode.enabled then Hub.clearSafePlatform(false) end
		refreshUi()
	end)
	Hub.ui.safeModeRetBtn.MouseButton1Click:Connect(function()
		Hub.clearSafePlatform(true)
		refreshUi()
	end)
	Hub.ui.autoSprintBtn.MouseButton1Click:Connect(function()
		Hub.moveExt.autoSprint = not Hub.moveExt.autoSprint
		if not Hub.moveExt.autoSprint then
			local _, _, hum = getChar()
			if hum and not boostSpeedEnabled then pcall(function() hum.WalkSpeed = savedWalkSpeed or 16 end) end
		end
		refreshUi()
	end)
	Hub.ui.moonWalkBtn.MouseButton1Click:Connect(function()
		Hub.moveExt.moonWalk = not Hub.moveExt.moonWalk
		if not Hub.moveExt.moonWalk then
			local _, _, hum = getChar()
			if hum then pcall(function() hum.AutoRotate = true end) end
		end
		refreshUi()
	end)
	Hub.moveExt.lowGravVal = Hub.moveExt.lowGravVal or 60
	Hub.ui.lowGravBtn.Activated:Connect(function()
		Hub.moveExt.lowGrav = not Hub.moveExt.lowGrav
		if Hub.moveExt.lowGrav then
			Hub.moveExt.savedGrav = workspace.Gravity
			workspace.Gravity = Hub.moveExt.lowGravVal or 60
		else
			workspace.Gravity = Hub.moveExt.savedGrav or 196.2
		end
		refreshUi()
	end)
	Hub.ui.lowGravBox.FocusLost:Connect(function()
		local n = tonumber(Hub.ui.lowGravBox.Text:match("%-?%d+%.?%d*"))
		local val = math.clamp(n or 60, 0, 500)
		Hub.moveExt.lowGravVal = val
		if Hub.moveExt.lowGrav then
			pcall(function() workspace.Gravity = val end)
		end
		refreshUi()
	end)
	-- Click TP Tool (Equip tool, click/tap anywhere to teleport)
	Hub.giveClickTpTool = function()
		local bp = player:FindFirstChildOfClass("Backpack")
		if not bp then return end
		for _, c in ipairs({ bp, player.Character }) do
			if c then
				for _, o in ipairs(c:GetChildren()) do
					if o:IsA("Tool") and o.Name == "Click TP" then o:Destroy() end
				end
			end
		end
		local tool = Instance.new("Tool")
		tool.Name = "Click TP"
		tool.ToolTip = "Click anywhere to teleport"
		tool.RequiresHandle = false
		tool.CanBeDropped = false
		tool.Activated:Connect(function()
			local _, hrp = getChar()
			local mouse = player:GetMouse()
			if hrp and mouse and mouse.Hit then
				local pos = mouse.Hit.Position + Vector3.new(0, 3.2, 0)
				pcall(function()
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.CFrame = CFrame.new(pos)
				end)
			end
		end)
		tool.Parent = bp
		Hub.clickTp.tool = tool
	end
	Hub.removeClickTpTool = function()
		local bp = player:FindFirstChildOfClass("Backpack")
		for _, c in ipairs({ bp, player.Character }) do
			if c then
				for _, o in ipairs(c:GetChildren()) do
					if o:IsA("Tool") and o.Name == "Click TP" then o:Destroy() end
				end
			end
		end
		Hub.clickTp.tool = nil
	end
	Hub.ui.clickTpToolBtn.Activated:Connect(function()
		Hub.clickTp.hasTool = not Hub.clickTp.hasTool
		if Hub.clickTp.hasTool then Hub.giveClickTpTool() else Hub.removeClickTpTool() end
		refreshUi()
	end)
	Hub.track(player.CharacterAdded:Connect(function()
		if Hub.clickTp and Hub.clickTp.hasTool then
			task.wait(0.8)
			if Hub.clickTp.hasTool then Hub.giveClickTpTool() end
		end
	end))
	Hub.ui.sitStandBtn.Activated:Connect(function()
		local _, _, hum = getChar()
		if hum then pcall(function() hum.Sit = not hum.Sit end) end
	end)
	Hub.ui.plrRespawnBtn.Activated:Connect(function()
		local _, _, hum = getChar()
		if hum then pcall(function() hum.Health = 0 end) end
	end)
	Hub.ui.unstuckBtn.Activated:Connect(function()
		local _, hrp, hum = getChar()
		if hrp then
			pcall(function()
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				hrp.Anchored = false
			end)
		end
		if hum then
			pcall(function() hum.PlatformStand = false; hum.Sit = false end)
		end
	end)
	Hub.ui.plrCopyPosBtn.Activated:Connect(function()
		local _, hrp = getChar()
		if hrp then
			local p = hrp.Position
			Hub.copyText(string.format("%.2f, %.2f, %.2f", p.X, p.Y, p.Z))
			Hub.ui.plrCopyPosBtn.Text = "Copied!"
			task.delay(1.5, function()
				if Hub.ui.plrCopyPosBtn and Hub.ui.plrCopyPosBtn.Parent then Hub.ui.plrCopyPosBtn.Text = "Copy Position" end
			end)
		end
	end)
	Hub.ui.walkWaterBtn.Activated:Connect(function()
		local pe = Hub.plrExtra
		pe.walkWater = not pe.walkWater
		if not pe.walkWater and pe.waterPlat then
			pcall(function() pe.waterPlat:Destroy() end)
			pe.waterPlat = nil
		end
		refreshUi()
	end)
	-- Swim in Air (Fly tab)
	Hub.ui.swimAirBtn.Activated:Connect(function()
		local sw = Hub.swimAir
		sw.enabled = not sw.enabled
		local _, _, hum = getChar()
		if sw.enabled then
			sw.savedGrav = workspace.Gravity
			pcall(function() workspace.Gravity = 0 end)
			if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Swimming) end) end
		else
			pcall(function() workspace.Gravity = sw.savedGrav or 196.2 end)
			if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end) end
		end
		refreshUi()
	end)
	Hub.track(RunService.Heartbeat:Connect(function()
		if not Hub.swimAir or not Hub.swimAir.enabled then return end
		local _, _, hum = getChar()
		if hum and hum:GetState() ~= Enum.HumanoidStateType.Swimming then
			pcall(function() hum:ChangeState(Enum.HumanoidStateType.Swimming) end)
		end
	end))
	-- Client-side Local BTools (Move / Clone / Delete)
	Hub.removeBtools = function()
		local bp = player:FindFirstChildOfClass("Backpack")
		for _, c in ipairs({ bp, player.Character }) do
			if c then
				for _, o in ipairs(c:GetChildren()) do
					if o:IsA("Tool") and (o.Name == "BT: Move" or o.Name == "BT: Clone" or o.Name == "BT: Delete") then
						o:Destroy()
					end
				end
			end
		end
	end
	Hub.giveBtools = function()
		local bp = player:FindFirstChildOfClass("Backpack")
		if not bp then return end
		Hub.removeBtools()
		-- 1. Move Tool (click part to select, click destination to place)
		local mvTool = Instance.new("Tool"); mvTool.Name = "BT: Move"; mvTool.RequiresHandle = false; mvTool.CanBeDropped = false
		local mvSel = nil
		mvTool.Activated:Connect(function()
			local mouse = player:GetMouse()
			if not mouse then return end
			if not mvSel or not mvSel.Parent then
				if mouse.Target and mouse.Target:IsA("BasePart") and not mouse.Target.Locked then
					mvSel = mouse.Target
				end
			else
				pcall(function() mvSel.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, mvSel.Size.Y * 0.5, 0)) end)
				mvSel = nil
			end
		end)
		mvTool.Parent = bp
		-- 2. Clone Tool
		local clTool = Instance.new("Tool"); clTool.Name = "BT: Clone"; clTool.RequiresHandle = false; clTool.CanBeDropped = false
		clTool.Activated:Connect(function()
			local mouse = player:GetMouse()
			if mouse and mouse.Target and mouse.Target:IsA("BasePart") and not mouse.Target.Locked then
				pcall(function()
					local dup = mouse.Target:Clone()
					dup.Position = mouse.Target.Position + Vector3.new(0, mouse.Target.Size.Y + 0.5, 0)
					dup.Parent = mouse.Target.Parent
				end)
			end
		end)
		clTool.Parent = bp
		-- 3. Delete Tool (local client only)
		local dlTool = Instance.new("Tool"); dlTool.Name = "BT: Delete"; dlTool.RequiresHandle = false; dlTool.CanBeDropped = false
		dlTool.Activated:Connect(function()
			local mouse = player:GetMouse()
			if mouse and mouse.Target and mouse.Target:IsA("BasePart") and not mouse.Target.Locked then
				pcall(function() mouse.Target:Destroy() end)
			end
		end)
		dlTool.Parent = bp
	end
	Hub.ui.giveBtoolsBtn.Activated:Connect(function()
		Hub.giveBtools()
		Hub.ui.giveBtoolsBtn.Text = "BTools Given!"
		task.delay(1.5, function() if Hub.ui.giveBtoolsBtn and Hub.ui.giveBtoolsBtn.Parent then Hub.ui.giveBtoolsBtn.Text = "Give BTools" end end)
	end)
	-- ═══════════════════════════════════════════════════════════════════════
	-- INVISIBLE (LOCAL) & WALK AROUND (Player Tab)
	-- ═══════════════════════════════════════════════════════════════════════
	Hub.applyInvisLocal = function(on)
		local pe = Hub.plrExtra
		pe.invisLocal = on and true or false
		local ch = player.Character
		if not ch then return end
		if pe.invisLocal then
			for _, o in ipairs(ch:GetDescendants()) do
				if o:IsA("BasePart") or o:IsA("Decal") or o:IsA("Texture") then
					if pe.invisSaved[o] == nil then pe.invisSaved[o] = o.Transparency end
					pcall(function() o.Transparency = 1 end)
				elseif o:IsA("Humanoid") then
					if pe.invisSaved[o] == nil then pe.invisSaved[o] = o.DisplayDistanceType end
					pcall(function() o.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
				end
			end
		else
			for obj, val in pairs(pe.invisSaved) do
				if obj and obj.Parent then
					if obj:IsA("BasePart") or obj:IsA("Decal") or obj:IsA("Texture") then
						pcall(function() obj.Transparency = val end)
					elseif obj:IsA("Humanoid") then
						pcall(function() obj.DisplayDistanceType = val end)
					end
				end
			end
			pe.invisSaved = {}
		end
	end
	Hub.ui.invisBtn.Activated:Connect(function()
		Hub.applyInvisLocal(not Hub.plrExtra.invisLocal)
		refreshUi()
	end)
	Hub.track(player.CharacterAdded:Connect(function(ch)
		Hub.plrExtra.invisSaved = {}
		if Hub.plrExtra.invisLocal then
			task.wait(0.35)
			Hub.applyInvisLocal(true)
		end
		ch.DescendantAdded:Connect(function(o)
			if Hub.plrExtra.invisLocal and (o:IsA("BasePart") or o:IsA("Decal") or o:IsA("Texture")) then
				if Hub.plrExtra.invisSaved[o] == nil then Hub.plrExtra.invisSaved[o] = o.Transparency end
				pcall(function() o.Transparency = 1 end)
			end
		end)
	end))

	Hub.ui.walkAroundBtn.Activated:Connect(function()
		local pe = Hub.plrExtra
		pe.walkAround = not pe.walkAround
		local ch = player.Character
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if pe.walkAround and hrp then
			pe.walkAroundOrigin = hrp.Position
		elseif not pe.walkAround and hum and hrp then
			pcall(function() hum:MoveTo(hrp.Position) end)
		end
		refreshUi()
	end)
	Hub.ui.walkAroundRadBox.FocusLost:Connect(function()
		local v = tonumber(Hub.ui.walkAroundRadBox.Text)
		if v then
			Hub.plrExtra.walkAroundRadius = math.clamp(math.floor(v + 0.5), 5, 120)
		end
		Hub.ui.walkAroundRadBox.Text = tostring(Hub.plrExtra.walkAroundRadius)
	end)
	task.spawn(function()
		while task.wait(0.95) do
			if Hub.unloaded then break end
			local pe = Hub.plrExtra
			if pe and pe.walkAround then
				local ch = player.Character
				local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
				local hum = ch and ch:FindFirstChildOfClass("Humanoid")
				if hrp and hum then
					if not pe.walkAroundOrigin then pe.walkAroundOrigin = hrp.Position end
					local ang = math.random() * math.pi * 2
					local dist = math.random(3, math.max(5, pe.walkAroundRadius or 18))
					local tgt = pe.walkAroundOrigin + Vector3.new(math.cos(ang) * dist, 0, math.sin(ang) * dist)
					pcall(function() hum:MoveTo(tgt) end)
				end
			end
		end
	end)

	-- ═══════════════════════════════════════════════════════════════════════
	-- FARM TAB v2: Instant Prompt, Universal Auto Collect & Step Sequencer
	-- ═══════════════════════════════════════════════════════════════════════
	;(function()
		local HttpSvc = game:GetService("HttpService")
		local vimF = nil
		pcall(function() vimF = game:GetService("VirtualInputManager") end)
		Hub.farm = Hub.farm or {
			-- Instant Prompt & Interact
			instantPromptOn = false,
			autoPromptOn = false,
			promptBoostOn = false,
			promptRange = 24,
			promptDelayMs = 150,
			autoClickDetOn = false,
			origPrompts = {},
			promptConn = nil,
			-- Auto Safe Zone
			safeOn = false, safeHpPct = 30, safeCF = nil,
			-- Universal Auto Collect
			collectOn = false, collectItems = {}, collectFilter = "", collectMenuOpen = false,
			moveMode = "TP", -- "TP" | "Tween" | "Walk"
			tweenSpeed = 80,
			maxRange = 300, -- 0 = unlimited
			collectDelay = 0.35,
			autoTouchOn = false,
			autoRescanOn = false,
			activeTween = nil,
			collectedCount = 0,
			farmStartTime = nil,
			lastCollectKey = nil,
			lastRescanT = 0,
			-- Step Sequencer
			running = false, loop = true, runToken = 0, activeIdx = 0,
			gameKey = tostring(game.PlaceId or 0),
			steps = {}, stepsFile = "UniHub_FarmSteps_" .. tostring(game.PlaceId or 0) .. ".json",
			editIdx = nil,
		}
		local FM = Hub.farm
		FM.origPrompts = FM.origPrompts or {}
		local fw = iw - 6
		local fhalf = math.floor((fw - 4) / 2)

		local function getCurrentStepsFile()
			local gid = tostring(game.PlaceId or 0)
			FM.gameKey = gid
			FM.stepsFile = "UniHub_FarmSteps_" .. gid .. ".json"
			return FM.stepsFile, gid
		end
		local function saveFarmSteps()
			local fname, gid = getCurrentStepsFile()
			local payload = { placeId = gid, steps = FM.steps }
			local ok, raw = pcall(function() return HttpSvc:JSONEncode(payload) end)
			if not ok then return end
			if Hub.env then
				Hub.env.UniV11_FarmStepsByGame = Hub.env.UniV11_FarmStepsByGame or {}
				Hub.env.UniV11_FarmStepsByGame[gid] = raw
			end
			if type(writefile) == "function" then
				pcall(writefile, fname, raw)
			end
		end
		local function loadFarmSteps()
			local fname, gid = getCurrentStepsFile()
			FM.steps = {}
			local raw = nil
			if type(isfile) == "function" and type(readfile) == "function" then
				local okEx, exists = pcall(isfile, fname)
				if okEx and exists then
					local okR, data = pcall(readfile, fname)
					if okR and type(data) == "string" and data ~= "" then raw = data end
				end
			end
			if not raw and Hub.env and type(Hub.env.UniV11_FarmStepsByGame) == "table" and type(Hub.env.UniV11_FarmStepsByGame[gid]) == "string" then
				raw = Hub.env.UniV11_FarmStepsByGame[gid]
			end
			if raw then
				local okD, dec = pcall(function() return HttpSvc:JSONDecode(raw) end)
				if okD and type(dec) == "table" then
					if dec.placeId ~= nil and tostring(dec.placeId) == gid and type(dec.steps) == "table" then
						FM.steps = dec.steps
					end
				end
			end
		end
		loadFarmSteps()

		-- ── Instant Prompt helpers (safe restore of original properties) ──
		local function applyPromptProps(pp)
			if not pp or not pp:IsA("ProximityPrompt") then return end
			local orig = FM.origPrompts[pp]
			if not orig then
				orig = {
					hold = pp.HoldDuration,
					los = pp.RequiresLineOfSight,
					dist = pp.MaxActivationDistance,
				}
				FM.origPrompts[pp] = orig
			end
			pcall(function()
				pp.HoldDuration = FM.instantPromptOn and 0 or orig.hold
				if FM.promptBoostOn then
					pp.RequiresLineOfSight = false
					pp.MaxActivationDistance = math.max(orig.dist, FM.promptRange or 24)
				else
					pp.RequiresLineOfSight = orig.los
					pp.MaxActivationDistance = orig.dist
				end
			end)
		end

		local function syncAllPrompts()
			for _, o in ipairs(workspace:GetDescendants()) do
				if o:IsA("ProximityPrompt") then
					applyPromptProps(o)
				end
			end
			if FM.instantPromptOn or FM.promptBoostOn then
				if not FM.promptConn then
					FM.promptConn = workspace.DescendantAdded:Connect(function(o)
						if o:IsA("ProximityPrompt") then
							task.defer(applyPromptProps, o)
						end
					end)
				end
			else
				if FM.promptConn then
					pcall(function() FM.promptConn:Disconnect() end)
					FM.promptConn = nil
				end
				for pp, orig in pairs(FM.origPrompts) do
					if pp and pp.Parent then
						pcall(function()
							pp.HoldDuration = orig.hold
							pp.RequiresLineOfSight = orig.los
							pp.MaxActivationDistance = orig.dist
						end)
					end
				end
				table.clear(FM.origPrompts)
			end
		end

		local function getPromptWorldPos(pp)
			if not pp or not pp.Parent then return nil end
			local par = pp.Parent
			if par:IsA("Attachment") then return par.WorldPosition end
			if par:IsA("BasePart") then return par.Position end
			if par:IsA("Model") then return par:GetPivot().Position end
			return nil
		end

		local function triggerPromptSafe(pp)
			if not pp or not pp.Parent or not pp.Enabled then return false end
			local prevHold = pp.HoldDuration
			if FM.instantPromptOn then
				pcall(function() pp.HoldDuration = 0 end)
			end
			if type(fireproximityprompt) == "function" then
				local ok = pcall(fireproximityprompt, pp)
				if ok then return true end
			end
			local okFb = pcall(function()
				pp.HoldDuration = 0
				pp:InputHoldBegin()
				task.wait(0.02)
				pp:InputHoldEnd()
				if not FM.instantPromptOn then pp.HoldDuration = prevHold end
			end)
			return okFb
		end

		local function triggerNearestPrompt(maxDist)
			local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not hrp then return false end
			local best, bestD = nil, maxDist or 60
			for _, pp in ipairs(workspace:GetDescendants()) do
				if pp:IsA("ProximityPrompt") and pp.Enabled then
					local pos = getPromptWorldPos(pp)
					if pos then
						local d = (pos - hrp.Position).Magnitude
						if d <= bestD then
							best, bestD = pp, d
						end
					end
				end
			end
			if best then
				return triggerPromptSafe(best)
			end
			return false
		end

		local function cancelActiveTween()
			if FM.activeTween then
				pcall(function() FM.activeTween:Cancel() end)
				FM.activeTween = nil
			end
		end

		Hub.farmCleanup = function()
			FM.running = false
			FM.runToken += 1
			FM.collectOn = false
			FM.autoPromptOn = false
			FM.autoClickDetOn = false
			FM.autoTouchOn = false
			FM.instantPromptOn = false
			FM.promptBoostOn = false
			FM.safeOn = false
			cancelActiveTween()
			pcall(syncAllPrompts)
			if FM.safePlat then pcall(function() FM.safePlat:Destroy() end) FM.safePlat = nil end
		end

		local fScroll = Instance.new("ScrollingFrame")
		fScroll.Name = "FarmPage"
		fScroll.Position = UDim2.fromOffset(cx, by)
		fScroll.Size = UDim2.fromOffset(iw, bh)
		fScroll.BackgroundTransparency = 1
		fScroll.BorderSizePixel = 0
		fScroll.ScrollingDirection = Enum.ScrollingDirection.Y
		fScroll.ScrollBarThickness = 0
		fScroll.CanvasSize = UDim2.fromOffset(0, 560)
		fScroll.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
		fScroll.ZIndex = 6
		fScroll.Visible = false
		fScroll.Parent = mf
		pages.Farm = fScroll
		Hub.ui.fScroll = fScroll
		attachScrollHint(fScroll)

		-- ── Wire Instant Prompt & Auto Prompt controls living in Extra Tab ──
		Hub.setInstantPrompt = function(on)
			FM.instantPromptOn = on and true or false
			syncAllPrompts()
			refreshUi()
		end
		if Hub.ui.extraInstantPromptBtn then
			Hub.ui.extraInstantPromptBtn.Activated:Connect(function()
				Hub.setInstantPrompt(not FM.instantPromptOn)
			end)
		end
		if Hub.ui.extraAutoPromptBtn then
			Hub.ui.extraAutoPromptBtn.Activated:Connect(function()
				FM.autoPromptOn = not FM.autoPromptOn
				refreshUi()
			end)
		end
		if Hub.ui.extraPromptBoostBtn then
			Hub.ui.extraPromptBoostBtn.Activated:Connect(function()
				FM.promptBoostOn = not FM.promptBoostOn
				syncAllPrompts()
				refreshUi()
			end)
		end
		if Hub.ui.extraPromptRangeBox then
			Hub.ui.extraPromptRangeBox.Text = tostring(FM.promptRange)
			Hub.ui.extraPromptRangeBox.FocusLost:Connect(function()
				local v = tonumber(Hub.ui.extraPromptRangeBox.Text:match("%d+"))
				if v then FM.promptRange = math.clamp(math.floor(v), 5, 150) end
				Hub.ui.extraPromptRangeBox.Text = tostring(FM.promptRange)
				if FM.promptBoostOn then syncAllPrompts() end
			end)
		end
		if Hub.ui.extraPromptDelayBox then
			Hub.ui.extraPromptDelayBox.Text = tostring(FM.promptDelayMs)
			Hub.ui.extraPromptDelayBox.FocusLost:Connect(function()
				local v = tonumber(Hub.ui.extraPromptDelayBox.Text:match("%d+"))
				if v then FM.promptDelayMs = math.clamp(math.floor(v), 50, 5000) end
				Hub.ui.extraPromptDelayBox.Text = tostring(FM.promptDelayMs)
			end)
		end
		if Hub.ui.extraTrigNearBtn then
			Hub.ui.extraTrigNearBtn.Activated:Connect(function()
				local ok = triggerNearestPrompt(math.max(40, FM.promptRange or 24))
				Hub.ui.extraTrigNearBtn.Text = ok and "Triggered!" or "None nearby"
				task.delay(1.0, function() if Hub.ui.extraTrigNearBtn and Hub.ui.extraTrigNearBtn.Parent then Hub.ui.extraTrigNearBtn.Text = "Trigger Nearest" end end)
			end)
		end
		if Hub.ui.extraAutoClickDetBtn then
			Hub.ui.extraAutoClickDetBtn.Activated:Connect(function()
				FM.autoClickDetOn = not FM.autoClickDetOn
				refreshUi()
			end)
		end

		-- ── AUTO SAFE ZONE ──
		Hub.mkSectionHdr(fScroll, "AUTO SAFE ZONE", 0)
		Hub.ui.farmSafeBtn = mkBtn(fScroll, "FarmSafeOn", 0, 17, fw - 60, 22, T.btnSkyDeep, T.textInk, "Auto Safe Zone: OFF", 8.5)
		local farmSafeHpBox = mkBox(fScroll, "FarmSafeHp", fw - 56, 17, 56, 22, tostring(FM.safeHpPct), 8.5)
		farmSafeHpBox.PlaceholderText = "HP %"
		local farmSetSafeBtn = mkBtn(fScroll, "FarmSetSafe", 0, 42, fhalf, 21, T.btnIce, T.textInk, "Set Safe Zone", 8)
		local farmGoSafeBtn = mkBtn(fScroll, "FarmGoSafe", fhalf + 4, 42, fw - fhalf - 4, 21, T.btnSky, T.textInk, "Go Safe Zone", 8)

		-- ── UNIVERSAL AUTO COLLECT ──
		Hub.mkSectionHdr(fScroll, "UNIVERSAL AUTO COLLECT", 69)
		Hub.ui.farmCollectBtn = mkBtn(fScroll, "FarmCollectOn", 0, 86, fw - 88, 22, T.btnSkyDeep, T.textInk, "Auto Collect: OFF", 8.5)
		Hub.ui.farmMoveModeBtn = mkBtn(fScroll, "FarmMoveMode", fw - 84, 86, 84, 22, T.btnSky, T.textInk, "Move: " .. tostring(FM.moveMode or "TP") .. " ▾", 8)

		local colDropBtn = mkBtn(fScroll, "FarmColDrop", 0, 111, fw - 68, 21, T.pillBg, T.textInk, "Item: None", 8)
		colDropBtn.TextXAlignment = Enum.TextXAlignment.Left
		colDropBtn.TextTruncate = Enum.TextTruncate.AtEnd
		local colPad = Instance.new("UIPadding", colDropBtn); colPad.PaddingLeft = UDim.new(0, 6)
		local colArrowBtn = mkBtn(fScroll, "FarmColArrow", fw - 64, 111, 22, 21, T.btnSky, T.textInk, "▼", 8)
		local colScanBtn = mkBtn(fScroll, "FarmColScan", fw - 38, 111, 38, 21, T.btnIce, T.textInk, "Scan", 8)
		local colFilterBox = mkBox(fScroll, "FarmColFilter", 0, 135, fw, 21, "", 8)
		colFilterBox.PlaceholderText = "Optional item name filter (e.g. Coin, Gem)"

		local thirdW = math.floor((fw - 8) / 3)
		local tweenSpdBox = mkBox(fScroll, "FarmTweenSpd", 0, 159, thirdW, 20, tostring(FM.tweenSpeed), 7.8)
		tweenSpdBox.PlaceholderText = "Spd (80)"
		local colRangeBox = mkBox(fScroll, "FarmColRange", thirdW + 4, 159, thirdW, 20, tostring(FM.maxRange), 7.8)
		colRangeBox.PlaceholderText = "Range"
		local colDelayBox = mkBox(fScroll, "FarmColDelay", (thirdW + 4) * 2, 159, fw - (thirdW + 4) * 2, 20, string.format("%.2f", FM.collectDelay), 7.8)
		colDelayBox.PlaceholderText = "Delay s"

		Hub.ui.farmAutoTouchBtn = mkBtn(fScroll, "FarmAutoTouch", 0, 182, fhalf, 21, T.btnSky, T.textInk, "Auto Touch: OFF", 8)
		Hub.ui.farmAutoRescanBtn = mkBtn(fScroll, "FarmAutoRescan", fhalf + 4, 182, fw - fhalf - 4, 21, T.btnIce, T.textInk, "Smart Rescan: OFF", 8)

		local farmStatsLbl = Instance.new("TextLabel")
		farmStatsLbl.Position = UDim2.fromOffset(2, 206)
		farmStatsLbl.Size = UDim2.fromOffset(fw - 54, 18)
		farmStatsLbl.BackgroundTransparency = 1
		farmStatsLbl.Font = Enum.Font.GothamBold
		farmStatsLbl.TextSize = 7.8
		farmStatsLbl.TextXAlignment = Enum.TextXAlignment.Left
		farmStatsLbl.TextColor3 = T.textSub
		farmStatsLbl.Text = "Collected: 0  •  Uptime: 00:00"
		farmStatsLbl.ZIndex = 8
		farmStatsLbl.Parent = fScroll
		local farmResetStatsBtn = mkBtn(fScroll, "FarmResetStats", fw - 50, 206, 50, 18, T.btnIce, T.textInk, "Reset", 7.5)

		local function updateStatsLabel()
			local up = 0
			if FM.collectOn and FM.farmStartTime then
				up = math.max(0, math.floor(os.clock() - FM.farmStartTime))
			end
			farmStatsLbl.Text = string.format("Collected: %d  •  Uptime: %02d:%02d", FM.collectedCount or 0, math.floor(up / 60), up % 60)
		end

		Hub.ui.farmMoveModeBtn.Activated:Connect(function()
			local modes = { "TP", "Tween", "Walk" }
			local idx = 1
			for i, m in ipairs(modes) do if m == FM.moveMode then idx = i break end end
			FM.moveMode = modes[(idx % #modes) + 1]
			if FM.moveMode == "Walk" and Hub.tweenCfg then
				Hub.tweenCfg.mode = "Raycast"
				if Hub.syncExtraTweenBtn then Hub.syncExtraTweenBtn() end
				if Hub.saveUiSelections then Hub.saveUiSelections() end
			end
			cancelActiveTween()
			refreshUi()
		end)
		tweenSpdBox.FocusLost:Connect(function()
			local v = tonumber(tweenSpdBox.Text:match("%d+"))
			if v then FM.tweenSpeed = math.clamp(math.floor(v), 10, 500); if Hub.tweenCfg then Hub.tweenCfg.speed = FM.tweenSpeed end; if Hub.saveUiSelections then Hub.saveUiSelections() end end
			tweenSpdBox.Text = tostring(FM.tweenSpeed)
		end)
		colRangeBox.FocusLost:Connect(function()
			local v = tonumber(colRangeBox.Text:match("%d+"))
			if v then FM.maxRange = math.clamp(math.floor(v), 0, 5000) end
			colRangeBox.Text = tostring(FM.maxRange)
		end)
		colDelayBox.FocusLost:Connect(function()
			local v = tonumber(colDelayBox.Text:match("%d+%.?%d*"))
			if v then FM.collectDelay = math.clamp(v, 0.05, 10) end
			colDelayBox.Text = string.format("%.2f", FM.collectDelay)
		end)
		Hub.ui.farmAutoTouchBtn.Activated:Connect(function()
			FM.autoTouchOn = not FM.autoTouchOn
			refreshUi()
		end)
		Hub.ui.farmAutoRescanBtn.Activated:Connect(function()
			FM.autoRescanOn = not FM.autoRescanOn
			refreshUi()
		end)
		farmResetStatsBtn.Activated:Connect(function()
			FM.collectedCount = 0
			FM.farmStartTime = FM.collectOn and os.clock() or nil
			updateStatsLabel()
		end)

		local colMenu = Instance.new("ScrollingFrame")
		colMenu.Name = "FarmColMenu"
		colMenu.Size = UDim2.fromOffset(fw, 88)
		colMenu.BackgroundColor3 = Color3.fromRGB(20, 26, 42)
		colMenu.BorderSizePixel = 0
		colMenu.ScrollBarThickness = 3
		colMenu.CanvasSize = UDim2.fromOffset(0, 0)
		colMenu.ZIndex = 30
		colMenu.Visible = false
		colMenu.Parent = mf
		round(colMenu, 6) stroke(colMenu, T.borderFocus, 1, 0.2)

		local function updateColLabel()
			local names = {}
			for nm, v in pairs(FM.collectItems) do if v then table.insert(names, nm) end end
			table.sort(names)
			if #names == 0 then colDropBtn.Text = "Item: None"
			elseif #names == 1 then colDropBtn.Text = "Item: " .. names[1]
			else colDropBtn.Text = string.format("Items (%d)", #names) end
			colArrowBtn.Text = FM.collectMenuOpen and "▲" or "▼"
		end

		local function scanCollectibleNames()
			local found, seen = {}, {}
			local kw = { "coin", "gem", "crystal", "orb", "cash", "money", "token", "star", "chest", "fruit", "drop", "pickup", "item", "key", "gift", "egg", "shard", "gold", "silver", "diamond", "loot", "crate", "berry", "ore" }
			local function addName(nm)
				if type(nm) == "string" and nm ~= "" and not seen[nm] then
					seen[nm] = true
					table.insert(found, nm)
				end
			end
			for _, o in ipairs(workspace:GetDescendants()) do
				if #found >= 55 then break end
				if o:IsA("ProximityPrompt") or o:IsA("ClickDetector") then
					local par = o.Parent
					if par and par.Parent then
						addName((par:IsA("BasePart") and par.Parent:IsA("Model") and par.Parent ~= workspace) and par.Parent.Name or par.Name)
					end
				elseif o:IsA("Tool") and o.Parent == workspace then
					addName(o.Name)
				elseif o:IsA("BasePart") or o:IsA("Model") then
					local lo = o.Name:lower()
					for _, k in ipairs(kw) do
						if lo:find(k, 1, true) then addName(o.Name) break end
					end
				end
			end
			table.sort(found)
			return found
		end

		local function rebuildColMenu()
			for _, ch in ipairs(colMenu:GetChildren()) do if ch:IsA("GuiObject") then ch:Destroy() end end
			local items = scanCollectibleNames()
			local y = 4
			if #items == 0 then
				local el = Instance.new("TextLabel")
				el.Position = UDim2.fromOffset(6, y); el.Size = UDim2.fromOffset(fw - 12, 20)
				el.BackgroundTransparency = 1; el.Font = Enum.Font.GothamMedium; el.TextSize = 8
				el.TextColor3 = Color3.fromRGB(160, 178, 205); el.Text = "No items found — use filter box"
				el.ZIndex = 31; el.Parent = colMenu
				y += 22
			else
				for _, nm in ipairs(items) do
					local sel = FM.collectItems[nm] == true
					local rowB = mkBtn(colMenu, "ColOpt", 4, y, fw - 12, 19, sel and T.btnActive or Color3.fromRGB(30, 41, 59), sel and T.textLight or Color3.fromRGB(232, 242, 255), (sel and "✓ " or "   ") .. nm, 8)
					rowB.TextXAlignment = Enum.TextXAlignment.Left; rowB.TextTruncate = Enum.TextTruncate.AtEnd; rowB.ZIndex = 31
					rowB.Activated:Connect(function()
						FM.collectItems[nm] = not FM.collectItems[nm]
						updateColLabel()
						rebuildColMenu()
					end)
					y += 21
				end
			end
			colMenu.CanvasSize = UDim2.fromOffset(0, y + 4)
		end

		local function toggleColMenu(force)
			if force ~= nil then FM.collectMenuOpen = force else FM.collectMenuOpen = not FM.collectMenuOpen end
			if FM.collectMenuOpen then
				rebuildColMenu()
				local sc = (Hub.ui.uiScale and Hub.ui.uiScale.Scale) or 1
				local abs = (colDropBtn.AbsolutePosition - mf.AbsolutePosition) / math.max(0.1, sc)
				colMenu.Position = UDim2.fromOffset(abs.X, abs.Y + 23)
				colMenu.Visible = true
			else
				colMenu.Visible = false
			end
			updateColLabel()
		end
		colDropBtn.Activated:Connect(function() toggleColMenu() end)
		colArrowBtn.Activated:Connect(function() toggleColMenu() end)
		colScanBtn.Activated:Connect(function() rebuildColMenu(); toggleColMenu(true) end)
		colFilterBox.FocusLost:Connect(function() FM.collectFilter = (colFilterBox.Text or ""):lower() end)

		-- ── SET AUTO FARM (STEPS: Pick Hub button, Action, Click Spot, Prompt, Wait) ──
		FM.pickingStepIdx = nil
		FM.pickingClickIdx = nil
		FM.safePlat = nil
		FM.prevCF = nil

		local function syncHdrPickPill()
			local p = Hub.ui.hdrPickPill
			if not p then return end
			if FM.recStepIdx then
				local st = FM.steps[FM.recStepIdx]
				local cnt = (st and type(st.events) == "table") and #st.events or 0
				p.Text = string.format("REC #%d (%d ev) • Stop", FM.recStepIdx, cnt)
				p.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
				p.Visible = true
			elseif FM.pickingClickIdx then
				p.Text = string.format("Tap Spot #%d... (×)", FM.pickingClickIdx)
				p.BackgroundColor3 = Color3.fromRGB(14, 165, 233)
				p.Visible = true
			elseif FM.pickingStepIdx then
				p.Text = string.format("Picking #%d... (×)", FM.pickingStepIdx)
				p.BackgroundColor3 = Color3.fromRGB(37, 99, 235)
				p.Visible = true
			else
				p.Visible = false
			end
		end

		Hub.isStepSelectableButton = function(obj)
			if not obj or not obj:IsA("TextButton") then return false end
			local nm = tostring(obj.Name or "")
			local tx = tostring(obj.Text or ""):lower()
			local badExact = {
				WpPickPlr = true, WpPickNpc = true, TgtPicker = true,
				FarmColDrop = true, FarmColArrow = true, FarmColScan = true, FarmMoveMode = true,
				FarmAddStep = true, FarmAddClick = true, FarmAddPrompt = true, FarmAddWait = true, FarmClearSteps = true,
				FarmRunAll = true, FarmLoop = true, FarmRecAction = true, FarmAddAction = true, FarmClrAction = true,
				FarmResetStats = true,
				StepPick = true, StepUp = true, StepDn = true, StepRm = true,
				AutoEquipDrop = true, AutoEquipArrow = true,
				NextPlr = true, ColOpt = true, HdrPickStatusPill = true,
			}
			if badExact[nm] then return false end
			if nm:match("Pick") or nm:match("Picker") or nm:match("Drop") or nm:match("Arrow") or nm:match("^Del%d+$") then
				return false
			end
			if tx:find("^select") or tx:find("^plr:") or tx:find("^npc:") or tx:find("^item:") or tx:find("^items %(") or tx:find("^tools:") or tx:find("^tool:") or tx:find("^swap %(") or tx == "▼" or tx == "▲" then
				return false
			end
			return true
		end

		local function ensureSkySafeZone(teleportNow)
			local ch = player.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			if not hrp then return end
			if not FM.prevCF then FM.prevCF = hrp.CFrame end
			local plat = FM.safePlat
			if not (plat and plat.Parent) then
				plat = Instance.new("Part")
				plat.Name = "UniHub_SkySafeZone"
				plat.Anchored = true
				plat.CanCollide = true
				plat.Size = Vector3.new(120, 4, 120)
				plat.Material = Enum.Material.SmoothPlastic
				plat.Color = Color3.fromRGB(56, 189, 248)
				plat.Transparency = 0.25
				plat.TopSurface = Enum.SurfaceType.Smooth
				plat.BottomSurface = Enum.SurfaceType.Smooth
				local targetPos = FM.safeCF and FM.safeCF.Position or (hrp.Position + Vector3.new(0, 350, 0))
				plat.CFrame = CFrame.new(targetPos - Vector3.new(0, 3, 0))
				plat.Parent = workspace
				FM.safePlat = plat
				FM.safeCF = CFrame.new(targetPos + Vector3.new(0, 2, 0))
			end
			if teleportNow then
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.CFrame = CFrame.new(plat.Position + Vector3.new(0, 5, 0))
			end
		end
		local function clearSkySafeZone(returnBack)
			if FM.safePlat then pcall(function() FM.safePlat:Destroy() end) FM.safePlat = nil end
			if returnBack and FM.prevCF then
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if hrp then hrp.CFrame = FM.prevCF end
				FM.prevCF = nil
			end
		end

		-- ── SET AUTO COLLECT (3-STEP LOOP) ──
		FM.collectCarryLoop = FM.collectCarryLoop or false
		FM.collectReturnPos = FM.collectReturnPos or nil
		FM.collectHoldWait = FM.collectHoldWait or 0.40
		FM.collectReturnWait = FM.collectReturnWait or 0.60
		FM.collectStepTxt = "Idle — Step 1: Collect -> Step 2: Carry Back -> Step 3: Loop"

		Hub.mkSectionHdr(fScroll, "SET AUTO COLLECT (3-STEP LOOP)", 229)
		local setRetPosBtn = mkBtn(fScroll, "FarmColSetRet", 0, 246, fhalf, 21, T.btnIce, T.textInk, "Set Return Spot", 8)
		local carryLoopBtn = mkBtn(fScroll, "FarmColCarryLoop", fhalf + 4, 246, fw - fhalf - 4, 21, T.btnSkyDeep, T.textInk, "3-Step Loop: OFF", 8)
		local holdWaitBox = mkBox(fScroll, "FarmColHoldWait", 0, 270, fhalf, 20, string.format("%.2f", FM.collectHoldWait), 7.8)
		holdWaitBox.PlaceholderText = "Carry wait (s)"
		local retWaitBox = mkBox(fScroll, "FarmColRetWait", fhalf + 4, 270, fw - fhalf - 4, 20, string.format("%.2f", FM.collectReturnWait), 7.8)
		retWaitBox.PlaceholderText = "Return wait (s)"
		local colLoopLbl = Instance.new("TextLabel")
		colLoopLbl.Position = UDim2.fromOffset(2, 293)
		colLoopLbl.Size = UDim2.fromOffset(fw - 4, 16)
		colLoopLbl.BackgroundTransparency = 1
		colLoopLbl.Font = Enum.Font.GothamMedium
		colLoopLbl.TextSize = 7.6
		colLoopLbl.TextXAlignment = Enum.TextXAlignment.Left
		colLoopLbl.TextTruncate = Enum.TextTruncate.AtEnd
		colLoopLbl.TextColor3 = T.textSub
		colLoopLbl.Text = FM.collectStepTxt
		colLoopLbl.ZIndex = 8
		colLoopLbl.Parent = fScroll

		local function refreshCarryLoopUi()
			styleTgl(carryLoopBtn, FM.collectCarryLoop == true, "3-Step Loop: ON", "3-Step Loop: OFF", T.btnSkyDeep)
			colLoopLbl.Text = FM.collectStepTxt
		end
		setRetPosBtn.Activated:Connect(function()
			local ch = player.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			if hrp then
				FM.collectReturnPos = hrp.Position
				FM.collectStepTxt = string.format("Return spot set: %.0f, %.0f, %.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
				colLoopLbl.Text = FM.collectStepTxt
			end
		end)
		holdWaitBox.FocusLost:Connect(function()
			local v = tonumber(holdWaitBox.Text)
			if v then FM.collectHoldWait = math.clamp(v, 0.05, 10) end
			holdWaitBox.Text = string.format("%.2f", FM.collectHoldWait)
		end)
		retWaitBox.FocusLost:Connect(function()
			local v = tonumber(retWaitBox.Text)
			if v then FM.collectReturnWait = math.clamp(v, 0.05, 15) end
			retWaitBox.Text = string.format("%.2f", FM.collectReturnWait)
		end)
		carryLoopBtn.Activated:Connect(function()
			FM.collectCarryLoop = not FM.collectCarryLoop
			if FM.collectCarryLoop then
				if not FM.collectReturnPos then
					local ch = player.Character
					local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
					if hrp then FM.collectReturnPos = hrp.Position end
				end
				FM.collectStepTxt = "Step 1: Collecting item..."
				FM.collectOn = true
				FM.farmStartTime = FM.farmStartTime or os.clock()
				if Hub.refreshUi then Hub.refreshUi() end
				task.spawn(function()
					while FM.collectCarryLoop and not Hub.unloaded do
						-- Step 1: Enable Auto Collect & wait for an item pickup
						local beforeCnt = FM.collectedCount or 0
						FM.collectOn = true
						FM.collectStepTxt = "Step 1: Auto Collect ON — grabbing item..."
						colLoopLbl.Text = FM.collectStepTxt
						if Hub.refreshUi then pcall(Hub.refreshUi) end
						local t0 = os.clock()
						while FM.collectCarryLoop and not Hub.unloaded and (FM.collectedCount or 0) <= beforeCnt and (os.clock() - t0) < 25 do
							task.wait(0.15)
						end
						if not FM.collectCarryLoop or Hub.unloaded then break end

						-- Step 2: Turn Auto Collect OFF & carry item back to return spot
						FM.collectOn = false
						FM.collectStepTxt = "Step 2: Collect OFF — carrying back..."
						colLoopLbl.Text = FM.collectStepTxt
						if Hub.refreshUi then pcall(Hub.refreshUi) end
						task.wait(math.clamp(FM.collectHoldWait or 0.4, 0.05, 10))
						local ch = player.Character
						local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
						if hrp and FM.collectReturnPos then
							if (FM.moveMode == "Tween" or FM.moveMode == "Walk") and Hub.tweenMoveTo then
								if FM.moveMode == "Walk" and Hub.tweenCfg then Hub.tweenCfg.mode = "Raycast" end
								Hub.tweenMoveTo(hrp, FM.collectReturnPos, function() return not FM.collectCarryLoop end)
							else
								pcall(function()
									hrp.AssemblyLinearVelocity = Vector3.zero
									hrp.CFrame = CFrame.new(FM.collectReturnPos)
								end)
							end
						end
						if not FM.collectCarryLoop or Hub.unloaded then break end

						-- Step 3: Pause at return spot, then automatically loop again
						FM.collectStepTxt = "Step 3: Returned — looping..."
						colLoopLbl.Text = FM.collectStepTxt
						task.wait(math.clamp(FM.collectReturnWait or 0.6, 0.05, 15))
					end
					FM.collectStepTxt = "Stopped"
					if colLoopLbl and colLoopLbl.Parent then colLoopLbl.Text = FM.collectStepTxt end
					refreshCarryLoopUi()
				end)
			else
				FM.collectOn = false
				FM.collectStepTxt = "Stopped"
				if Hub.refreshUi then pcall(Hub.refreshUi) end
			end
			refreshCarryLoopUi()
		end)
		refreshCarryLoopUi()

		Hub.mkSectionHdr(fScroll, "SET AUTO FARM (GAME #" .. tostring(game.PlaceId or 0) .. ")", 316)
		Hub.ui.farmRunBtn = mkBtn(fScroll, "FarmRunAll", 0, 333, fw - 78, 24, T.btnActive, T.textLight, "Run Steps: OFF", 8.5)
		Hub.ui.farmLoopBtn = mkBtn(fScroll, "FarmLoop", fw - 74, 333, 74, 24, T.btnSky, T.textInk, "Loop: ON", 8)
		local farmStatusLbl = Instance.new("TextLabel")
		farmStatusLbl.Position = UDim2.fromOffset(2, 360)
		farmStatusLbl.Size = UDim2.fromOffset(fw - 4, 14)
		farmStatusLbl.BackgroundTransparency = 1
		farmStatusLbl.Font = Enum.Font.GothamMedium
		farmStatusLbl.TextSize = 8
		farmStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
		farmStatusLbl.TextColor3 = T.textSub
		farmStatusLbl.Text = "Idle • " .. tostring(#FM.steps) .. " steps"
		farmStatusLbl.ZIndex = 8
		farmStatusLbl.Parent = fScroll

		FM.recStepIdx = nil
		FM.recStartT = 0
		FM.recLastMoveT = 0
		FM.recLastPos = nil

		-- 6 compact step-builder buttons proportioned to fw
		local sGap = 3
		local totalBtnW = fw - sGap * 5
		local bw1 = math.floor(totalBtnW * 0.17) -- + Step
		local bw2 = math.floor(totalBtnW * 0.18) -- + Act
		local bw3 = math.floor(totalBtnW * 0.17) -- + Clk
		local bw4 = math.floor(totalBtnW * 0.18) -- + Prm
		local bw5 = math.floor(totalBtnW * 0.16) -- + Wt
		local bw6 = totalBtnW - bw1 - bw2 - bw3 - bw4 - bw5 -- Clr
		local bx = 0
		local addStepBtn = mkBtn(fScroll, "FarmAddStep", bx, 376, bw1, 22, T.btnSkyDeep, T.textInk, "+ Step", 7.3); bx += bw1 + sGap
		local addActBtn = mkBtn(fScroll, "FarmAddAction", bx, 376, bw2, 22, Color3.fromRGB(191, 219, 254), T.textInk, "+ Act", 7.3); bx += bw2 + sGap
		local addClkBtn = mkBtn(fScroll, "FarmAddClick", bx, 376, bw3, 22, T.btnSky, T.textInk, "+ Clk", 7.3); bx += bw3 + sGap
		local addPrmBtn = mkBtn(fScroll, "FarmAddPrompt", bx, 376, bw4, 22, Color3.fromRGB(209, 250, 229), T.textInk, "+ Prm", 7.3); bx += bw4 + sGap
		local addWaitBtn = mkBtn(fScroll, "FarmAddWait", bx, 376, bw5, 22, T.btnIce, T.textInk, "+ Wt", 7.3); bx += bw5 + sGap
		local clrStepsBtn = mkBtn(fScroll, "FarmClearSteps", bx, 376, bw6, 22, Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), "Clr", 7.3)

		local stepsContainer = Instance.new("Frame")
		stepsContainer.Name = "FarmStepsList"
		stepsContainer.Position = UDim2.fromOffset(0, 402)
		stepsContainer.Size = UDim2.fromOffset(fw, 10)
		stepsContainer.BackgroundTransparency = 1
		stepsContainer.ZIndex = 7
		stepsContainer.Parent = fScroll

		local function doClickAt(sx, sy, cnt, delayMs)
			local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
			local insetY = 0
			pcall(function() insetY = game:GetService("GuiService"):GetGuiInset().Y end)
			local cxP = (sx and sx > 2) and sx or math.floor(vp.X * 0.5)
			local cyP = (sy and sy > 2) and (sy + insetY) or math.floor(vp.Y * 0.5)
			local dly = math.max(0.03, (delayMs or 150) / 1000)
			for _ = 1, math.max(1, cnt or 1) do
				if not FM.running or Hub.unloaded then break end
				if vimF then
					pcall(function()
						vimF:SendMouseMoveEvent(cxP, cyP, game)
						task.wait(0.015)
						vimF:SendMouseButtonEvent(cxP, cyP, 0, true, game, 0)
						task.wait(0.025)
						vimF:SendMouseButtonEvent(cxP, cyP, 0, false, game, 0)
					end)
				end
				local t0 = os.clock()
				while os.clock() - t0 < dly do
					if not FM.running or Hub.unloaded then break end
					task.wait(0.03)
				end
			end
		end

		Hub.track(UIS.InputBegan:Connect(function(inp, gp)
			if not (FM.pickingClickIdx and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch)) then
				return
			end
			local px, py = math.floor(inp.Position.X + 0.5), math.floor(inp.Position.Y + 0.5)
			local hp = Hub.ui.hdrPickPill
			if hp and hp.Visible then
				local ap, as = hp.AbsolutePosition, hp.AbsoluteSize
				if px >= ap.X and px <= ap.X + as.X and py >= ap.Y and py <= ap.Y + as.Y then return end
			end
			local idx = FM.pickingClickIdx
			local st = FM.steps[idx]
			FM.pickingClickIdx = nil
			syncHdrPickPill()
			if st then
				st.x, st.y = px, py
				st.label = string.format("Click (%d,%d)", px, py)
				farmStatusLbl.Text = string.format("Step #%d click set: (%d, %d)", idx, px, py)
				saveFarmSteps()
				if Hub.farm.renderSteps then Hub.farm.renderSteps() end
			end
		end))

		local function findHubButtonByName(btnName)
			if type(btnName) ~= "string" or btnName == "" then return nil end
			for _, o in ipairs(mf:GetDescendants()) do
				if o:IsA("TextButton") and o.Name == btnName and Hub.isPinnableButton(o) then
					return o
				end
			end
			return nil
		end

		local function stepSummary(st)
			if st.kind == "click" then
				if st.x and st.y then return string.format("Click (%d,%d)", st.x, st.y) end
				return "Click (Center)"
			elseif st.kind == "prompt" then
				return "Nearest Prompt"
			elseif st.kind == "wait" then
				return string.format("Wait %.1fs", st.delay or 1)
			elseif st.kind == "action" then
				return string.format("Action (%d ev)", type(st.events) == "table" and #st.events or 0)
			elseif st.label and st.label ~= "" then
				return tostring(st.label)
			end
			return "Empty (Tap Pick)"
		end

		local renderSteps
		Hub.bindStepToButton = function(idx, obj)
			local st = FM.steps[idx]
			if not st or not obj then return end
			local pinLbl = obj:GetAttribute("UniPinLabel")
			local wpIdx = obj:GetAttribute("UniPinWpIdx")
			local pinAct = obj:GetAttribute("UniPinAction")
			st.kind = "hubBtn"
			st.btnName = obj.Name
			st.wpIdx = wpIdx
			st.action = pinAct
			if wpIdx ~= nil and Hub.waypoints and Hub.waypoints[wpIdx] then
				st.wpName = Hub.waypoints[wpIdx].name
			end
			st.label = (type(pinLbl) == "string" and pinLbl ~= "") and pinLbl or tostring(obj.Text ~= "" and obj.Text or obj.Name)
			st.delay = st.delay or 0.5
			FM.pickingStepIdx = nil
			syncHdrPickPill()
			farmStatusLbl.Text = string.format("Bound #%d -> %s", idx, st.label)
			saveFarmSteps()
			renderSteps()
		end

		renderSteps = function()
			for _, ch in ipairs(stepsContainer:GetChildren()) do ch:Destroy() end
			local y = 0
			if #FM.steps == 0 then
				local el = Instance.new("TextLabel")
				el.Position = UDim2.fromOffset(0, 2); el.Size = UDim2.fromOffset(fw, 22)
				el.BackgroundTransparency = 1; el.Font = Enum.Font.GothamMedium; el.TextSize = 8
				el.TextColor3 = T.textSub; el.Text = "Tap + Step / + Act / + Clk / + Prm to build a farm"
				el.ZIndex = 8; el.Parent = stepsContainer
				y = 26
			else
				for idx, st in ipairs(FM.steps) do
					local isAct = (FM.running and FM.activeIdx == idx)
					local isRec = (FM.recStepIdx == idx)
					local isPick = (FM.pickingStepIdx == idx or FM.pickingClickIdx == idx)
					local row = Instance.new("Frame")
					row.Name = "FarmStepRow" .. idx
					row.Position = UDim2.fromOffset(0, y)
					row.Size = UDim2.fromOffset(fw, 26)
					row.BackgroundColor3 = isRec and Color3.fromRGB(153, 27, 27) or (isAct and Color3.fromRGB(22, 101, 52) or (isPick and Color3.fromRGB(30, 64, 175) or (Hub.darkTheme and Color3.fromRGB(30, 41, 59) or T.pillBg)))
					row.BorderSizePixel = 0; row.ZIndex = 7; row.Parent = stepsContainer
					round(row, 6)
					stroke(row, isRec and Color3.fromRGB(252, 165, 165) or (isAct and Color3.fromRGB(74, 222, 128) or (isPick and Color3.fromRGB(147, 197, 253) or T.borderSoft)), 0.85, 0.2)

					local lbl = Instance.new("TextLabel")
					lbl.Position = UDim2.fromOffset(5, 0); lbl.Size = UDim2.fromOffset(fw - 122, 26)
					lbl.BackgroundTransparency = 1; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 7.6
					lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.TextTruncate = Enum.TextTruncate.AtEnd
					lbl.TextColor3 = (isAct or isPick) and Color3.fromRGB(240, 253, 244) or (Hub.darkTheme and Color3.fromRGB(235, 243, 255) or T.textInk)
					lbl.Text = string.format("#%d %s", idx, stepSummary(st))
					lbl.ZIndex = 8; lbl.Parent = row

					local dBox = mkBox(row, "StepDly", fw - 116, 4, 28, 18, string.format("%.1f", st.delay or 0.5), 7.2)
					dBox.PlaceholderText = "s"
					dBox.FocusLost:Connect(function()
						local v = tonumber(dBox.Text)
						if v then st.delay = math.clamp(v, 0, 120); saveFarmSteps() end
						dBox.Text = string.format("%.1f", st.delay or 0.5)
					end)

					local pickTxt = isRec and "Stop" or (isPick and "..." or ((st.kind == "action") and "Rec" or ((st.kind == "click") and "Set" or ((st.kind == "prompt") and "Try" or "Pick"))))
					local pickBg = isRec and Color3.fromRGB(239, 68, 68) or (isPick and T.btnActive or T.btnSkyDeep)
					local pickFg = (isRec or isPick) and Color3.fromRGB(255, 255, 255) or T.textInk
					local pickB = mkBtn(row, "StepPick", fw - 86, 4, 30, 18, pickBg, pickFg, pickTxt, 7.2)
					local upB = mkBtn(row, "StepUp", fw - 54, 4, 15, 18, T.btnIce, T.textInk, "▲", 6.5)
					local dnB = mkBtn(row, "StepDn", fw - 37, 4, 15, 18, T.btnIce, T.textInk, "▼", 6.5)
					local rmB = mkBtn(row, "StepRm", fw - 20, 4, 17, 18, Color3.fromRGB(254, 226, 226), Color3.fromRGB(185, 28, 28), "×", 8)

					pickB.Activated:Connect(function()
						if st.kind == "prompt" then
							local ok = triggerNearestPrompt(math.max(40, FM.promptRange or 24))
							farmStatusLbl.Text = ok and ("Prompt #" .. idx .. " triggered!") or ("No prompt near #" .. idx)
							return
						elseif st.kind == "action" then
							if FM.recStepIdx == idx then
								FM.recStepIdx = nil
								saveFarmSteps()
								farmStatusLbl.Text = string.format("Saved #%d Action (%d ev)", idx, type(st.events) == "table" and #st.events or 0)
							else
								FM.pickingStepIdx = nil; FM.pickingClickIdx = nil
								st.events = {}
								FM.recStepIdx = idx
								FM.recStartT = os.clock()
								FM.recLastMoveT = 0
								local h = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
								FM.recLastPos = h and h.Position or nil
								farmStatusLbl.Text = string.format("REC #%d... tap Stop when done", idx)
							end
						elseif st.kind == "click" then
							if FM.pickingClickIdx == idx then
								FM.pickingClickIdx = nil
							else
								FM.pickingStepIdx = nil
								FM.pickingClickIdx = idx
								farmStatusLbl.Text = string.format("Tap anywhere on screen for #%d click spot", idx)
							end
						else
							if FM.pickingStepIdx == idx then
								FM.pickingStepIdx = nil
								farmStatusLbl.Text = "Pick cancelled"
							else
								FM.pickingClickIdx = nil
								FM.pickingStepIdx = idx
								farmStatusLbl.Text = string.format("Pick mode: tap any Hub feature for #%d", idx)
							end
						end
						syncHdrPickPill()
						renderSteps()
					end)
					upB.Activated:Connect(function()
						if idx > 1 then FM.steps[idx], FM.steps[idx - 1] = FM.steps[idx - 1], FM.steps[idx]; saveFarmSteps(); renderSteps() end
					end)
					dnB.Activated:Connect(function()
						if idx < #FM.steps then FM.steps[idx], FM.steps[idx + 1] = FM.steps[idx + 1], FM.steps[idx]; saveFarmSteps(); renderSteps() end
					end)
					rmB.Activated:Connect(function()
						if FM.pickingStepIdx == idx then FM.pickingStepIdx = nil end
						if FM.pickingClickIdx == idx then FM.pickingClickIdx = nil end
						if FM.recStepIdx == idx then FM.recStepIdx = nil end
						syncHdrPickPill()
						table.remove(FM.steps, idx); saveFarmSteps(); renderSteps()
					end)
					y += 29
				end
			end
			stepsContainer.Size = UDim2.fromOffset(fw, math.max(10, y))
			fScroll.CanvasSize = UDim2.fromOffset(0, 503 + y)
			if not FM.running and not FM.pickingStepIdx and not FM.pickingClickIdx then
				farmStatusLbl.Text = "Idle • " .. tostring(#FM.steps) .. " steps (box = wait s)"
			end
		end
		Hub.farm.renderSteps = renderSteps
		if Hub.ui.hdrPickPill then
			Hub.ui.hdrPickPill.Activated:Connect(function()
				if FM.recStepIdx then saveFarmSteps() end
				FM.recStepIdx = nil
				FM.pickingStepIdx = nil
				FM.pickingClickIdx = nil
				syncHdrPickPill()
				renderSteps()
			end)
		end
		renderSteps()

		local function smartWait(sec, myTok)
			local t0 = os.clock()
			while os.clock() - t0 < sec do
				if Hub.unloaded or not FM.running or FM.runToken ~= myTok then return false end
				task.wait(0.05)
			end
			return true
		end

		local function runStepSequencer()
			FM.runToken += 1
			local myTok = FM.runToken
			task.spawn(function()
				while FM.running and FM.runToken == myTok and not Hub.unloaded do
					if #FM.steps == 0 then
						farmStatusLbl.Text = "No steps — tap + Step first"
						FM.running = false
						refreshUi()
						break
					end
					for idx = 1, #FM.steps do
						if not FM.running or FM.runToken ~= myTok or Hub.unloaded then break end
						local st = FM.steps[idx]
						if not st then break end
						FM.activeIdx = idx
						farmStatusLbl.Text = string.format("Running %d/%d: %s", idx, #FM.steps, stepSummary(st))
						renderSteps()

						if st.kind == "click" then
							doClickAt(st.x, st.y, st.count or 1, 150)
							if not smartWait(st.delay or 0.5, myTok) then break end
						elseif st.kind == "prompt" then
							triggerNearestPrompt(math.max(40, FM.promptRange or 24))
							if not smartWait(st.delay or 0.3, myTok) then break end
						elseif st.kind == "wait" then
							if not smartWait(st.delay or 1, myTok) then break end
						elseif st.kind == "action" then
							local evs = type(st.events) == "table" and st.events or {}
							local guiSvc = game:GetService("GuiService")
							local inset = Vector2.zero
							pcall(function() inset = guiSvc:GetGuiInset() end)
							local heldKeys = {}
							local function releaseAllHeld()
								if not vimF then return end
								for code, isHeld in pairs(heldKeys) do
									if isHeld then
										local okKc, kc = pcall(function() return Enum.KeyCode[code] end)
										if okKc and kc then pcall(function() vimF:SendKeyEvent(false, kc, false, game) end) end
										heldKeys[code] = nil
									end
								end
							end
							local tStart = os.clock()
							for _, ev in ipairs(evs) do
								if not FM.running or FM.runToken ~= myTok or Hub.unloaded then break end
								local waitDur = (ev.t or 0) - (os.clock() - tStart)
								if waitDur > 0 and not smartWait(waitDur, myTok) then break end
								local curCh = player.Character
								local curHum = curCh and curCh:FindFirstChildOfClass("Humanoid")
								local curHrp = curCh and curCh:FindFirstChild("HumanoidRootPart")
								if ev.k == "move" and curHum and ev.x and ev.y and ev.z then
									pcall(function() curHum:MoveTo(Vector3.new(ev.x, ev.y, ev.z)) end)
								elseif ev.k == "jump" then
									if curHum then pcall(function() curHum.Jump = true end) end
									if vimF then
										pcall(function()
											vimF:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
											task.delay(0.08, function()
												pcall(function() vimF:SendKeyEvent(false, Enum.KeyCode.Space, false, game) end)
											end)
										end)
									end
								elseif ev.k == "click" and vimF and ev.x and ev.y then
									local cxE = ev.x
									local cyE = ev.y + (ev.hasInset and 0 or inset.Y)
									pcall(function()
										vimF:SendMouseMoveEvent(cxE, cyE, game)
										task.wait(0.015)
										vimF:SendMouseButtonEvent(cxE, cyE, 0, true, game, 0)
										task.wait(0.03)
										vimF:SendMouseButtonEvent(cxE, cyE, 0, false, game, 0)
									end)
								elseif ev.k == "key" and vimF and ev.code then
									local okKc, kc = pcall(function() return Enum.KeyCode[ev.code] end)
									if okKc and kc then
										local isDown = (ev.down == true)
										heldKeys[ev.code] = isDown or nil
										pcall(function() vimF:SendKeyEvent(isDown, kc, false, game) end)
										if isDown and ev.code == "E" and curHrp then
											triggerNearestPrompt(math.max(12, FM.promptRange or 24))
										end
									end
								end
							end
							releaseAllHeld()
							if not smartWait(st.delay or 0.3, myTok) then break end
						elseif st.kind == "hubBtn" then
							if st.wpIdx ~= nil and Hub.tpWaypoint then
								local tIdx = st.wpIdx
								if st.wpName and Hub.waypoints then
									for wi, wp in ipairs(Hub.waypoints) do
										if wp.name == st.wpName then tIdx = wi break end
									end
								end
								pcall(Hub.tpWaypoint, tIdx)
							elseif st.action == "tpSelPlr" then
								if not (Hub.wpSelPlayer and Hub.wpSelPlayer.Parent == Players) and Hub.cycleWpPlayer then Hub.cycleWpPlayer() end
								if Hub.wpSelPlayer and Hub.wpSelPlayer.Character and Hub.tpToModel then Hub.tpToModel(Hub.wpSelPlayer.Character) end
							elseif st.action == "tpSelNpc" then
								if not (Hub.wpSelNpc and Hub.wpSelNpc.Parent) and Hub.cycleWpNpc then Hub.cycleWpNpc() end
								if Hub.wpSelNpc and Hub.tpToModel then Hub.tpToModel(Hub.wpSelNpc) end
							else
								local targetBtn = findHubButtonByName(st.btnName)
								if targetBtn and Hub.fireTargetButton then
									pcall(Hub.fireTargetButton, targetBtn)
								end
							end
							if not smartWait(st.delay or 0.5, myTok) then break end
						end
					end
					if not FM.loop then FM.running = false; break end
					task.wait(0.08)
				end
				if FM.runToken == myTok then
					FM.activeIdx = 0
					renderSteps()
					refreshUi()
				end
			end)
		end

		addStepBtn.Activated:Connect(function()
			table.insert(FM.steps, { kind = "hubBtn", label = "", delay = 0.5 })
			local newIdx = #FM.steps
			FM.pickingClickIdx = nil
			FM.pickingStepIdx = newIdx
			syncHdrPickPill()
			farmStatusLbl.Text = string.format("Pick mode: tap any Hub feature for #%d", newIdx)
			saveFarmSteps()
			renderSteps()
		end)
		addClkBtn.Activated:Connect(function()
			table.insert(FM.steps, { kind = "click", count = 1, delay = 0.3 })
			local newIdx = #FM.steps
			FM.pickingStepIdx = nil
			FM.pickingClickIdx = newIdx
			syncHdrPickPill()
			farmStatusLbl.Text = string.format("Tap anywhere on screen for #%d click spot", newIdx)
			saveFarmSteps()
			renderSteps()
		end)
		addPrmBtn.Activated:Connect(function()
			table.insert(FM.steps, { kind = "prompt", label = "Nearest Prompt", delay = 0.3 })
			saveFarmSteps()
			renderSteps()
			farmStatusLbl.Text = string.format("Added Prompt #%d (triggers nearest)", #FM.steps)
		end)
		addWaitBtn.Activated:Connect(function()
			table.insert(FM.steps, { kind = "wait", delay = 1.0 })
			saveFarmSteps()
			renderSteps()
		end)
		addActBtn.Activated:Connect(function()
			table.insert(FM.steps, { kind = "action", events = {}, delay = 0.3 })
			saveFarmSteps()
			renderSteps()
			farmStatusLbl.Text = string.format("Added Action #%d — tap Rec inside row!", #FM.steps)
		end)

		local function pushRecEvent(ev)
			local idx = FM.recStepIdx
			if not idx then return end
			local st = FM.steps[idx]
			if not st then FM.recStepIdx = nil; syncHdrPickPill(); return end
			if type(st.events) ~= "table" then st.events = {} end
			table.insert(st.events, ev)
			syncHdrPickPill()
		end

		Hub.track(RunService.Heartbeat:Connect(function()
			if not (FM.recStepIdx and not Hub.unloaded) then return end
			local now = os.clock()
			if now - FM.recLastMoveT >= 0.22 then
				local h = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if h and (not FM.recLastPos or (h.Position - FM.recLastPos).Magnitude >= 1.5) then
					FM.recLastMoveT = now
					FM.recLastPos = h.Position
					pushRecEvent({
						t = math.floor((now - FM.recStartT) * 100) / 100,
						k = "move",
						x = math.floor(h.Position.X * 10) / 10,
						y = math.floor(h.Position.Y * 10) / 10,
						z = math.floor(h.Position.Z * 10) / 10,
					})
				end
			end
		end))
		Hub.track(UIS.JumpRequest:Connect(function()
			if FM.recStepIdx and not Hub.unloaded then
				pushRecEvent({ t = math.floor((os.clock() - FM.recStartT) * 100) / 100, k = "jump" })
			end
		end))
		Hub.track(UIS.InputBegan:Connect(function(inp, gp)
			if not (FM.recStepIdx and not Hub.unloaded) then return end
			local tRel = math.floor((os.clock() - FM.recStartT) * 100) / 100
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				local px, py = math.floor(inp.Position.X + 0.5), math.floor(inp.Position.Y + 0.5)
				local hp = Hub.ui.hdrPickPill
				if hp and hp.Visible then
					local ap, as = hp.AbsolutePosition, hp.AbsoluteSize
					if px >= ap.X and px <= ap.X + as.X and py >= ap.Y and py <= ap.Y + as.Y then return end
				end
				if mf.Visible then
					local mp, ms = mf.AbsolutePosition, mf.AbsoluteSize
					if px >= mp.X and px <= mp.X + ms.X and py >= mp.Y and py <= mp.Y + ms.Y then return end
				end
				pushRecEvent({ t = tRel, k = "click", x = px, y = py, hasInset = false })
			elseif inp.UserInputType == Enum.UserInputType.Keyboard and inp.KeyCode ~= Enum.KeyCode.Unknown then
				pushRecEvent({ t = tRel, k = "key", code = inp.KeyCode.Name, down = true })
			end
		end))
		Hub.track(UIS.InputEnded:Connect(function(inp, gp)
			if not (FM.recStepIdx and not Hub.unloaded) then return end
			if inp.UserInputType == Enum.UserInputType.Keyboard and inp.KeyCode ~= Enum.KeyCode.Unknown then
				local tRel = math.floor((os.clock() - FM.recStartT) * 100) / 100
				pushRecEvent({ t = tRel, k = "key", code = inp.KeyCode.Name, down = false })
			end
		end))
		clrStepsBtn.Activated:Connect(function()
			FM.pickingStepIdx = nil; FM.pickingClickIdx = nil; syncHdrPickPill()
			FM.steps = {}; saveFarmSteps(); renderSteps()
		end)
		Hub.ui.farmRunBtn.Activated:Connect(function()
			FM.pickingStepIdx = nil; FM.pickingClickIdx = nil; syncHdrPickPill()
			FM.running = not FM.running
			if FM.running then runStepSequencer() else FM.runToken += 1; FM.activeIdx = 0; renderSteps() end
			refreshUi()
		end)
		Hub.ui.farmLoopBtn.Activated:Connect(function()
			FM.loop = not FM.loop
			refreshUi()
		end)

		-- Safe Zone handlers
		Hub.ui.farmSafeBtn.Activated:Connect(function()
			FM.safeOn = not FM.safeOn
			if FM.safeOn then
				ensureSkySafeZone(true)
			else
				clearSkySafeZone(false)
			end
			refreshUi()
		end)
		farmSafeHpBox.FocusLost:Connect(function()
			local v = tonumber(farmSafeHpBox.Text)
			if v then FM.safeHpPct = math.clamp(math.floor(v + 0.5), 5, 95) end
			farmSafeHpBox.Text = tostring(FM.safeHpPct)
		end)
		farmSetSafeBtn.Activated:Connect(function()
			local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if hrp then
				FM.safeCF = hrp.CFrame
				if FM.safePlat then pcall(function() FM.safePlat.CFrame = CFrame.new(hrp.Position - Vector3.new(0, 3, 0)) end) end
				farmSetSafeBtn.Text = "Saved!"
				task.delay(1.2, function() if farmSetSafeBtn.Parent then farmSetSafeBtn.Text = "Set Safe Zone" end end)
			end
		end)
		farmGoSafeBtn.Activated:Connect(function()
			ensureSkySafeZone(true)
		end)
		Hub.ui.farmCollectBtn.Activated:Connect(function()
			FM.collectOn = not FM.collectOn
			if FM.collectOn then
				FM.farmStartTime = FM.farmStartTime or os.clock()
			else
				cancelActiveTween()
			end
			updateStatsLabel()
			refreshUi()
		end)

		-- ── Background loop 1: Auto Prompt & Auto ClickDetector ──
		task.spawn(function()
			while not Hub.unloaded do
				local waitSec = math.max(0.05, (FM.promptDelayMs or 150) / 1000)
				task.wait(waitSec)
				if Hub.unloaded then break end
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if not hrp then continue end

				if FM.autoPromptOn then
					local bestP, bestD = nil, (FM.promptBoostOn and (FM.promptRange or 24) or 60)
					for _, pp in ipairs(workspace:GetDescendants()) do
						if pp:IsA("ProximityPrompt") and pp.Enabled then
							local pos = getPromptWorldPos(pp)
							if pos then
								local d = (pos - hrp.Position).Magnitude
								local maxD = FM.promptBoostOn and math.max(pp.MaxActivationDistance, FM.promptRange or 24) or pp.MaxActivationDistance
								if d <= maxD and d < bestD then
									bestP, bestD = pp, d
								end
							end
						end
					end
					if bestP then
						triggerPromptSafe(bestP)
					end
				end

				if FM.autoClickDetOn and type(fireclickdetector) == "function" then
					local bestCd, bestD = nil, math.max(12, FM.promptRange or 24)
					for _, cd in ipairs(workspace:GetDescendants()) do
						if cd:IsA("ClickDetector") and cd.Parent then
							local par = cd.Parent
							local pos = par:IsA("BasePart") and par.Position or (par:IsA("Model") and par:GetPivot().Position)
							if pos then
								local d = (pos - hrp.Position).Magnitude
								if d <= math.min(cd.MaxActivationDistance, math.max(12, FM.promptRange or 24)) and d < bestD then
									bestCd, bestD = cd, d
								end
							end
						end
					end
					if bestCd then
						pcall(fireclickdetector, bestCd)
					end
				end
			end
		end)

		-- ── Background loop 2: Auto Safe Zone, Universal Auto Collect & Auto Touch ──
		task.spawn(function()
			while not Hub.unloaded do
				local dly = math.clamp(FM.collectDelay or 0.35, 0.05, 10)
				task.wait(dly)
				if Hub.unloaded then break end
				local ch = player.Character
				local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
				local hum = ch and ch:FindFirstChildOfClass("Humanoid")

				if FM.collectOn then
					updateStatsLabel()
				end
				if FM.autoRescanOn and FM.collectMenuOpen and (os.clock() - (FM.lastRescanT or 0)) >= 3.0 then
					FM.lastRescanT = os.clock()
					rebuildColMenu()
				end

				if FM.safeOn and hrp and hum and hum.MaxHealth > 0 then
					if not (FM.safePlat and FM.safePlat.Parent) then
						ensureSkySafeZone(true)
					else
						local dp = hrp.Position - FM.safePlat.Position
						local horiz = math.sqrt(dp.X * dp.X + dp.Z * dp.Z)
						local pct = (hum.Health / hum.MaxHealth) * 100
						if dp.Y < -6 or horiz > 65 or (pct > 0 and pct <= (FM.safeHpPct or 30)) then
							cancelActiveTween()
							hrp.AssemblyLinearVelocity = Vector3.zero
							hrp.CFrame = CFrame.new(FM.safePlat.Position + Vector3.new(0, 5, 0))
						end
					end
				end

				local hasSel = false
				for _, v in pairs(FM.collectItems) do if v then hasSel = true break end end
				local flt = FM.collectFilter or ""

				if (FM.collectOn or FM.autoTouchOn) and hrp and (hasSel or flt ~= "") then
					local maxD = (FM.maxRange and FM.maxRange > 0) and FM.maxRange or math.huge
					local bestObj, bestPos, bestDist = nil, nil, maxD
					for _, o in ipairs(workspace:GetDescendants()) do
						if o:IsA("BasePart") or o:IsA("Model") or o:IsA("Tool") then
							local match = (FM.collectItems[o.Name] == true) or (flt ~= "" and o.Name:lower():find(flt, 1, true) ~= nil)
							if match and not o:IsDescendantOf(ch) then
								local pos = o:IsA("BasePart") and o.Position or (o:IsA("Model") and o:GetPivot().Position) or (o:IsA("Tool") and o:FindFirstChild("Handle") and o.Handle.Position)
								if pos then
									local d = (pos - hrp.Position).Magnitude
									if d < bestDist then bestDist, bestPos, bestObj = d, pos, o end
								end
							end
						end
					end

					if bestObj and bestPos then
						if FM.collectOn then
							local targetCF = CFrame.new(bestPos + Vector3.new(0, 2, 0))
							if FM.moveMode == "Tween" then
								cancelActiveTween()
								if Hub.tweenMoveTo then
									Hub.tweenMoveTo(hrp, bestPos + Vector3.new(0, 2, 0), function() return not FM.collectOn end)
								else
									local spd = math.max(10, (Hub.tweenCfg and Hub.tweenCfg.speed) or FM.tweenSpeed or 80)
									local dur = math.clamp(bestDist / spd, 0.05, 8.0)
									local okTw, tw = pcall(function()
										return TweenService:Create(hrp, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = targetCF })
									end)
									if okTw and tw then
										FM.activeTween = tw
										tw:Play()
										pcall(function() tw.Completed:Wait() end)
										FM.activeTween = nil
									end
								end
							elseif FM.moveMode == "Walk" then
								cancelActiveTween()
								if Hub.tweenMoveTo then
									if Hub.tweenCfg then Hub.tweenCfg.mode = "Raycast" end
									Hub.tweenMoveTo(hrp, bestPos + Vector3.new(0, 2, 0), function() return not FM.collectOn end)
								elseif hum then
									pcall(function() hum:MoveTo(bestPos) end)
								end
							else
								cancelActiveTween()
								hrp.AssemblyLinearVelocity = Vector3.zero
								hrp.CFrame = targetCF
							end
						end

						if (bestPos - hrp.Position).Magnitude <= math.max(18, FM.promptRange or 24) then
							local pp = bestObj:FindFirstChildWhichIsA("ProximityPrompt", true)
							if pp then triggerPromptSafe(pp) end
							local cd = bestObj:FindFirstChildWhichIsA("ClickDetector", true)
							if cd and type(fireclickdetector) == "function" then pcall(fireclickdetector, cd) end
							if FM.autoTouchOn and type(firetouchinterest) == "function" then
								local tPart = bestObj:IsA("BasePart") and bestObj or bestObj:FindFirstChildWhichIsA("BasePart", true)
								if tPart and tPart:FindFirstChildOfClass("TouchTransmitter") then
									pcall(firetouchinterest, hrp, tPart, 0)
									task.wait(0.02)
									pcall(firetouchinterest, hrp, tPart, 1)
								end
							end
							if FM.collectOn and FM.lastCollectKey ~= bestObj then
								FM.lastCollectKey = bestObj
								FM.collectedCount = (FM.collectedCount or 0) + 1
								updateStatsLabel()
							end
						end
					end
				end
			end
		end)
	end)()

	Hub.ui.clearBtoolsBtn.Activated:Connect(function()
		Hub.removeBtools()
		Hub.ui.clearBtoolsBtn.Text = "Cleared!"
		task.delay(1.5, function() if Hub.ui.clearBtoolsBtn and Hub.ui.clearBtoolsBtn.Parent then Hub.ui.clearBtoolsBtn.Text = "Clear BTools" end end)
	end)
	Hub.ui.autoEquipMsBox.FocusLost:Connect(function()
		local ms = math.clamp(math.floor(tonumber(Hub.ui.autoEquipMsBox.Text:match("%d+")) or 350), 50, 2000)
		Hub.autoEquip.interval = ms / 1000
		Hub.ui.autoEquipMsBox.Text = tostring(ms)
	end)
	if Hub.ui.camResetAllBtn then
		Hub.ui.camResetAllBtn.Activated:Connect(function()
			Hub.fovVal = 70; Hub.camZoomDist = 14; Hub.camYawOffset = 0; Hub.camViewMode = 0
			pcall(function() if camera then camera.FieldOfView = 70 end end)
			pcall(function() player.CameraMinZoomDistance = 0.5; player.CameraMaxZoomDistance = 128 end)
			refreshUi()
		end)
	end
	Hub.ui.camFaceBtn.Activated:Connect(function()
		local pe = Hub.plrExtra
		pe.camFace = not pe.camFace
		if not pe.camFace then
			local _, _, hum = getChar()
			if hum then pcall(function() hum.AutoRotate = true end) end
		end
		refreshUi()
	end)
	Hub.track(RunService.Heartbeat:Connect(function(dt)
		local pe = Hub.plrExtra
		if not pe or (not pe.walkWater and not pe.camFace) then return end
		local _, hrp, hum = getChar()
		if not hrp or not hum then return end
		if pe.walkWater then
			local ter = workspace:FindFirstChildOfClass("Terrain")
			if ter then
				local pos = hrp.Position
				local minV = Vector3.new(pos.X - 2, pos.Y - 6, pos.Z - 2)
				local maxV = Vector3.new(pos.X + 2, pos.Y + 1, pos.Z + 2)
				local okR, mats = pcall(function()
					local reg = Region3.new(minV, maxV):ExpandToGrid(4)
					return ter:ReadVoxels(reg, 4)
				end)
				local overWater = false
				if okR and mats then
					for x = 1, mats.Size.X do
						for y = 1, mats.Size.Y do
							for z = 1, mats.Size.Z do
								if mats[x][y][z] == Enum.Material.Water then overWater = true break end
							end
							if overWater then break end
						end
						if overWater then break end
					end
				end
				if overWater then
					if not pe.waterPlat or not pe.waterPlat.Parent then
						local wp = Instance.new("Part")
						wp.Name = "UniHub_WaterWalk"
						wp.Size = Vector3.new(10, 0.5, 10)
						wp.Transparency = 1
						wp.Anchored = true
						wp.CanCollide = true
						wp.Parent = workspace
						pe.waterPlat = wp
					end
					local footOff = (hum.RigType == Enum.HumanoidRigType.R15 and hum.HipHeight + hrp.Size.Y * 0.5 or 3.0)
					pe.waterPlat.CFrame = CFrame.new(pos.X, pos.Y - footOff - 0.25, pos.Z)
				elseif pe.waterPlat then
					pe.waterPlat.CFrame = CFrame.new(0, -5000, 0)
				end
			end
		end
		if pe.camFace and not flying and camera then
			local look = camera.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.05 then
				pcall(function()
					hum.AutoRotate = false
					hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat.Unit)
				end)
			end
		end
	end))
	if Hub.ui.espItemBtn then
		Hub.ui.espItemBtn.MouseButton1Click:Connect(function()
			Hub.espItemEnabled = not Hub.espItemEnabled
			if not Hub.espItemEnabled and Hub.clearItemEsp then Hub.clearItemEsp() end
			refreshUi()
		end)
	end

	Hub.ui.blackScrBtn.MouseButton1Click:Connect(function() blackScreenEnabled = not blackScreenEnabled refreshUi() end)
	Hub.ui.noParticlesBtn.Activated:Connect(function()
		local cnt = 0
		pcall(function()
			for _, o in ipairs(workspace:GetDescendants()) do
				if o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Fire") or o:IsA("Smoke") then
					o.Enabled = false; cnt += 1
				end
			end
		end)
		Hub.ui.noParticlesBtn.Text = string.format("Disabled %d Effects!", cnt)
		task.delay(1.8, function()
			if Hub.ui.noParticlesBtn and Hub.ui.noParticlesBtn.Parent then Hub.ui.noParticlesBtn.Text = "Disable Particles & Trails Only" end
		end)
	end)
	Hub.ui.restoreGfxBtn.MouseButton1Click:Connect(function()
		pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Automatic end)
		pcall(function() Lighting.GlobalShadows = true end)
		pcall(function()
			local ter = workspace:FindFirstChildOfClass("Terrain")
			if ter then ter.Decoration = true end
		end)
		pcall(function()
			for _, obj in ipairs(workspace:GetDescendants()) do
				if obj:IsA("BasePart") and obj.LocalTransparencyModifier > 0 and obj.LocalTransparencyModifier <= 1 then
					obj.LocalTransparencyModifier = 0
				end
			end
		end)
		Hub.ui.restoreGfxBtn.Text = "Graphics Restored!"
		task.delay(1.8, function()
			if Hub.ui.restoreGfxBtn and Hub.ui.restoreGfxBtn.Parent then
				Hub.ui.restoreGfxBtn.Text = "Restore Default Graphics"
			end
		end)
	end)

	Hub.ui.fbBtn.MouseButton1Click:Connect(function() Hub.setFullbright(not Hub.fullbright) if Hub.saveUiSelections then Hub.saveUiSelections() end refreshUi() end)
	Hub.ui.fogBtn.MouseButton1Click:Connect(function() Hub.setNoFog(not Hub.noFog) if Hub.saveUiSelections then Hub.saveUiSelections() end refreshUi() end)
	Hub.ui.hideNamesBtn.Activated:Connect(function()
		Hub.visExtra.hideNames = not Hub.visExtra.hideNames
		local mode = Hub.visExtra.hideNames and Enum.HumanoidDisplayDistanceType.None or Enum.HumanoidDisplayDistanceType.Viewer
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player and p.Character then
				local h = p.Character:FindFirstChildOfClass("Humanoid")
				if h then pcall(function() h.DisplayDistanceType = mode end) end
			end
		end
		refreshUi()
	end)
	Hub.ui.liftShadowsBtn.Activated:Connect(function()
		local ve = Hub.visExtra
		ve.liftShadows = not ve.liftShadows
		pcall(function()
			if ve.liftShadows then
				ve.savedAmbient = Lighting.Ambient
				Lighting.Ambient = Color3.fromRGB(115, 125, 145)
			else
				Lighting.Ambient = ve.savedAmbient or Color3.fromRGB(70, 70, 70)
			end
		end)
		refreshUi()
	end)
	Hub.ui.fpsBoostBtn.MouseButton1Click:Connect(function()
		gfxDelTex()
		pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level03 end)
		refreshUi()
	end)
	Hub.ui.ultraLowBtn.MouseButton1Click:Connect(function()
		gfxDelTex()
		gfxDelEff()
		gfxDelAnim()
		gfxLowChunk()
		Hub.setFullbright(false)
		Hub.setNoFog(true)
		pcall(function()
			settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
			Hub.Lighting.GlobalShadows = false
		end)
		refreshUi()
	end)
	Hub.ui.fovMinBtn.MouseButton1Click:Connect(function()
		Hub.fovVal = math.clamp(Hub.fovVal - 5, 40, 120)
		origFov = Hub.fovVal
		pcall(function() camera.FieldOfView = Hub.fovVal end)
		refreshUi()
	end)
	Hub.ui.fovMaxBtn.MouseButton1Click:Connect(function()
		Hub.fovVal = math.clamp(Hub.fovVal + 5, 40, 120)
		origFov = Hub.fovVal
		pcall(function() camera.FieldOfView = Hub.fovVal end)
		refreshUi()
	end)
	Hub.ui.fovResetBtn.MouseButton1Click:Connect(function()
		Hub.fovVal = 70
		origFov = 70
		pcall(function() camera.FieldOfView = 70 end)
		refreshUi()
	end)
	Hub.ui.fovBox.FocusLost:Connect(function()
		local n = tonumber(Hub.ui.fovBox.Text:match("%d+"))
		if n then
			Hub.fovVal = math.clamp(math.floor(n), 40, 120)
			origFov = Hub.fovVal
			pcall(function() camera.FieldOfView = Hub.fovVal end)
		end
		refreshUi()
	end)
	Hub.ui.rejoinBtn.MouseButton1Click:Connect(function() Hub.rejoin() end)
	Hub.ui.hopBtn.MouseButton1Click:Connect(function() Hub.serverHop() end)
	Hub.ui.autoHopMemBtn.MouseButton1Click:Connect(function()
		Hub.autoHopMem.enabled = not Hub.autoHopMem.enabled
		Hub.autoHopMem.hopping = false
		Hub.autoHopMem.acc = 0
		refreshUi()
	end)
	Hub.ui.autoHopMemBox.FocusLost:Connect(function()
		local n = tonumber(Hub.ui.autoHopMemBox.Text:match("%d+%.?%d*"))
		Hub.autoHopMem.limitMb = math.max(100, math.floor((n and n > 0) and n or 1800))
		refreshUi()
	end)
	Hub.track(RunService.Heartbeat:Connect(function(dt)
		local ah = Hub.autoHopMem
		if not ah or not ah.enabled or ah.hopping then return end
		ah.acc = (ah.acc or 0) + (dt or 0)
		if ah.acc < 5 then return end
		ah.acc = 0
		local ok, memMb = pcall(function()
			return (Hub.Stats or game:GetService("Stats")):GetTotalMemoryUsageMb()
		end)
		if ok and type(memMb) == "number" and memMb >= (ah.limitMb or 1800) then
			ah.hopping = true
			Hub.serverHop()
		end
	end))
	-- Live Performance Monitor HUD (Draggable Floating Pill)
	Hub.togglePerfHud = function()
		local ph = Hub.perfHud
		ph.enabled = not ph.enabled
		if ph.enabled and (not ph.gui or not ph.gui.Parent) then
			local pill = Instance.new("Frame")
			pill.Name = "UniHub_PerfHud"
			pill.Position = UDim2.fromOffset(14, 14)
			pill.Size = UDim2.fromOffset(224, 26)
			pill.BackgroundColor3 = Color3.fromRGB(16, 24, 40)
			pill.BackgroundTransparency = 0.14
			pill.BorderSizePixel = 0
			pill.Active = true
			pill.ZIndex = 40
			pill.Parent = mf.Parent
			round(pill, 13)
			local pst = stroke(pill, Color3.fromRGB(108, 172, 255), 1.35, 0.12)
			local pGrad = Instance.new("UIGradient")
			pGrad.Name = "UniRbStrokeGrad"
			pGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(56, 189, 248)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(168, 85, 247)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(244, 114, 182)),
			})
			pGrad.Parent = pst
			local pGloss = Instance.new("Frame")
			pGloss.Position = UDim2.fromOffset(11, 1)
			pGloss.Size = UDim2.new(1, -22, 0, 1)
			pGloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			pGloss.BackgroundTransparency = 0.78
			pGloss.BorderSizePixel = 0
			pGloss.ZIndex = 41
			pGloss.Parent = pill
			local pGrip = Instance.new("TextLabel")
			pGrip.Position = UDim2.new(1, -18, 0, 0)
			pGrip.Size = UDim2.fromOffset(14, 26)
			pGrip.BackgroundTransparency = 1
			pGrip.Font = Enum.Font.GothamBold
			pGrip.TextSize = 10
			pGrip.TextColor3 = Color3.fromRGB(160, 185, 220)
			pGrip.TextTransparency = 0.45
			pGrip.Text = "⋮⋮"
			pGrip.ZIndex = 41
			pGrip.Parent = pill
			ph.grad = pGrad
			-- Smooth PC + Mobile drag (UserInputService)
			local dragging, dragStart, startPos
			pill.InputBegan:Connect(function(inp)
				if Hub.dragLocked then return end
				if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					dragging = true
					dragStart = inp.Position
					startPos = pill.Position
				end
			end)
			pill.InputEnded:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					dragging = false
				end
			end)
			local uis = game:GetService("UserInputService")
			Hub.track(uis.InputChanged:Connect(function(inp)
				if dragging and pill.Parent and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
					local delta = inp.Position - dragStart
					pill.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
				end
			end))
			local dot = Instance.new("Frame")
			dot.Position = UDim2.fromOffset(10, 9)
			dot.Size = UDim2.fromOffset(8, 8)
			dot.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
			dot.BorderSizePixel = 0
			dot.ZIndex = 41
			dot.Parent = pill
			round(dot, 4)
			local lbl = Instance.new("TextLabel")
			lbl.Position = UDim2.fromOffset(24, 0)
			lbl.Size = UDim2.fromOffset(194, 26)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.TextSize = 10
			lbl.TextColor3 = Color3.fromRGB(235, 245, 255)
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.Text = "FPS --  •  Ping --ms  •  Mem --MB"
			lbl.ZIndex = 41
			lbl.Parent = pill
			ph.gui, ph.lbl, ph.dot = pill, lbl, dot
		elseif not ph.enabled and ph.gui then
			pcall(function() ph.gui:Destroy() end)
			ph.gui, ph.lbl, ph.dot = nil, nil, nil
		end
		refreshUi()
	end
	Hub.ui.perfHudBtn.Activated:Connect(Hub.togglePerfHud)
	if Hub.ui.visFpsPingBtn then Hub.ui.visFpsPingBtn.Activated:Connect(Hub.togglePerfHud) end
	Hub.track(RunService.RenderStepped:Connect(function(dt)
		local ph = Hub.perfHud
		if not ph or not ph.enabled or not ph.lbl or not ph.lbl.Parent then return end
		ph.frames = (ph.frames or 0) + 1
		ph.acc = (ph.acc or 0) + (dt or 0)
		if ph.acc < 0.5 then return end
		local fps = math.floor((ph.frames / math.max(ph.acc, 0.001)) + 0.5)
		ph.frames, ph.acc = 0, 0
		local ping = Hub.getPingMs and Hub.getPingMs() or 0
		local okM, memMb = pcall(function() return math.floor((Hub.Stats or game:GetService("Stats")):GetTotalMemoryUsageMb()) end)
		local mem = (okM and type(memMb) == "number") and memMb or 0
		ph.lbl.Text = string.format("FPS %d  •  Ping %dms  •  %dMB", fps, ping, mem)
		if ph.dot then
			if fps >= 45 and mem < 1600 then
				ph.dot.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
			elseif fps >= 25 and mem < 2100 then
				ph.dot.BackgroundColor3 = Color3.fromRGB(251, 191, 36)
			else
				ph.dot.BackgroundColor3 = Color3.fromRGB(248, 113, 113)
			end
		end
	end))
	-- Auto Rejoin on Disconnect
	Hub.ui.autoRejoinBtn.MouseButton1Click:Connect(function()
		Hub.autoRejoinOn = not Hub.autoRejoinOn
		refreshUi()
	end)
	pcall(function()
		Hub.track(game:GetService("GuiService").ErrorMessageChanged:Connect(function(msg)
			if Hub.autoRejoinOn and msg and #tostring(msg) > 0 then
				task.wait(1.5)
				Hub.rejoin()
			end
		end))
	end)
	-- Clean Memory (GC) & Copy Server Link
	Hub.ui.cleanMemBtn.MouseButton1Click:Connect(function()
		local ok1, before = pcall(function() return (Hub.Stats or game:GetService("Stats")):GetTotalMemoryUsageMb() end)
		pcall(function() collectgarbage("collect") end)
		local ok2, after = pcall(function() return (Hub.Stats or game:GetService("Stats")):GetTotalMemoryUsageMb() end)
		local freed = (ok1 and ok2 and before and after) and math.max(0, math.floor((before - after) * 10 + 0.5) / 10) or 0
		Hub.ui.cleanMemBtn.Text = freed > 0 and string.format("Freed %.1f MB", freed) or "Memory Cleaned"
		task.delay(2.2, function()
			if Hub.ui.cleanMemBtn and Hub.ui.cleanMemBtn.Parent then
				Hub.ui.cleanMemBtn.Text = "Clean Memory (GC)"
			end
		end)
	end)
	Hub.ui.copyLinkBtn.MouseButton1Click:Connect(function()
		Hub.copyText("https://www.roblox.com/games/" .. tostring(game.PlaceId))
		Hub.ui.copyLinkBtn.Text = "Link Copied!"
		task.delay(1.8, function()
			if Hub.ui.copyLinkBtn and Hub.ui.copyLinkBtn.Parent then
				Hub.ui.copyLinkBtn.Text = "Copy Server Link"
			end
		end)
	end)
	-- Hop Smallest Server (Roblox public server list, lowest player count)
	Hub.ui.hopSmallBtn.Activated:Connect(function()
		Hub.ui.hopSmallBtn.Text = "Searching Small Server..."
		task.spawn(function()
			local foundId, foundPlr = nil, math.huge
			local ok, res = pcall(function()
				local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId)
				local raw = game:HttpGet(url)
				return game:GetService("HttpService"):JSONDecode(raw)
			end)
			if ok and res and type(res.data) == "table" then
				for _, srv in ipairs(res.data) do
					if type(srv) == "table" and srv.id and srv.id ~= game.JobId and (srv.playing or 0) < (srv.maxPlayers or 1) and (srv.playing or 999) < foundPlr then
						foundId = srv.id
						foundPlr = srv.playing or 0
					end
				end
			end
			if foundId then
				if Hub.ui.hopSmallBtn and Hub.ui.hopSmallBtn.Parent then
					Hub.ui.hopSmallBtn.Text = string.format("Joining (%d plr)...", foundPlr)
				end
				pcall(function() Hub.TeleportService:TeleportToPlaceInstance(game.PlaceId, foundId, player) end)
			else
				if Hub.ui.hopSmallBtn and Hub.ui.hopSmallBtn.Parent then
					Hub.ui.hopSmallBtn.Text = "Fallback: Random Hop..."
				end
				Hub.serverHop()
			end
			task.delay(3, function()
				if Hub.ui.hopSmallBtn and Hub.ui.hopSmallBtn.Parent then
					Hub.ui.hopSmallBtn.Text = "Hop Smallest Server"
				end
			end)
		end)
	end)
	-- FPS Cap (0 = Uncapped)
	Hub.ui.fpsCapBtn.Activated:Connect(function()
		local v = math.clamp(math.floor(tonumber(Hub.ui.fpsCapBox.Text:match("%d+")) or 240), 0, 999)
		Hub.ui.fpsCapBox.Text = tostring(v)
		if typeof(setfpscap) == "function" then
			pcall(setfpscap, v)
			Hub.ui.fpsCapBtn.Text = (v == 0) and "FPS Uncapped!" or string.format("FPS Cap Set: %d", v)
		else
			Hub.ui.fpsCapBtn.Text = "setfpscap Not Supported"
		end
		task.delay(2, function()
			if Hub.ui.fpsCapBtn and Hub.ui.fpsCapBtn.Parent then
				Hub.ui.fpsCapBtn.Text = "Apply FPS Cap (0 = Uncap)"
			end
		end)
	end)
	-- Copy Full Server Info
	Hub.ui.srvInfoBtn.Activated:Connect(function()
		local okM, memMb = pcall(function() return math.floor((Hub.Stats or game:GetService("Stats")):GetTotalMemoryUsageMb()) end)
		local info = string.format("PlaceId: %d | JobId: %s | Players: %d/%d | Ping: %dms | Mem: %dMB",
			game.PlaceId, tostring(game.JobId), #Players:GetPlayers(), Players.MaxPlayers, Hub.getPingMs and Hub.getPingMs() or 0, (okM and memMb or 0))
		Hub.copyText(info)
		Hub.ui.srvInfoBtn.Text = "Server Info Copied!"
		task.delay(1.8, function() if Hub.ui.srvInfoBtn and Hub.ui.srvInfoBtn.Parent then Hub.ui.srvInfoBtn.Text = "Copy Full Server Info" end end)
	end)
	-- Master Game Volume (0-100%)
	Hub.ui.volApplyBtn.Activated:Connect(function()
		local pct = math.clamp(math.floor(tonumber(Hub.ui.volBox.Text:match("%d+")) or 100), 0, 100)
		Hub.ui.volBox.Text = tostring(pct)
		local mult = pct / 100
		pcall(function()
			for _, s in ipairs(workspace:GetDescendants()) do
				if s:IsA("Sound") then
					if s:GetAttribute("UniOrigVol") == nil then s:SetAttribute("UniOrigVol", s.Volume) end
					s.Volume = (s:GetAttribute("UniOrigVol") or 0.5) * mult
				end
			end
		end)
		Hub.ui.volApplyBtn.Text = string.format("Volume Set: %d%%", pct)
		task.delay(1.6, function() if Hub.ui.volApplyBtn and Hub.ui.volApplyBtn.Parent then Hub.ui.volApplyBtn.Text = "Apply Game Volume (%)" end end)
	end)
	-- Quick Scale Presets
	local function setPresetScale(val)
		Hub.uiScaleVal = val
		if Hub.syncScaleKnob then Hub.syncScaleKnob() end
	end
	Hub.ui.sc1Btn.Activated:Connect(function() setPresetScale(1.0) end)
	Hub.ui.sc15Btn.Activated:Connect(function() setPresetScale(1.5) end)
	Hub.ui.sc2Btn.Activated:Connect(function() setPresetScale(2.0) end)
	Hub.ui.sc25Btn.Activated:Connect(function() setPresetScale(2.5) end)
	Hub.ui.copyIdBtn.MouseButton1Click:Connect(function() Hub.copyServerId() end)
	Hub.ui.resetBtn.MouseButton1Click:Connect(function()
		local _, _, hum = getChar()
		if hum then pcall(function() hum.Health = 0 end) end
	end)
	Hub.ui.gravMinBtn.MouseButton1Click:Connect(function() Hub.setGravity(Hub.gravityVal - 25) refreshUi() end)
	Hub.ui.gravMaxBtn.MouseButton1Click:Connect(function() Hub.setGravity(Hub.gravityVal + 25) refreshUi() end)
	Hub.ui.gravResetBtn.MouseButton1Click:Connect(function() Hub.setGravity(Hub.origGravity) refreshUi() end)
	Hub.ui.gravBox.FocusLost:Connect(function()
		local n = tonumber(Hub.ui.gravBox.Text:match("%d+"))
		if n then Hub.setGravity(n) end
		refreshUi()
	end)
	Hub.ui.dayBtn.MouseButton1Click:Connect(function() Hub.setTime(14) end)
	Hub.ui.nightBtn.MouseButton1Click:Connect(function() Hub.setTime(0) end)
	Hub.ui.muteBtn.MouseButton1Click:Connect(function() Hub.setMute(not Hub.muteOn) refreshUi() end)
	Hub.ui.tpPlrBtn.MouseButton1Click:Connect(function() Hub.tpToSelectedPlayer() end)
	Hub.ui.copyPosBtn.MouseButton1Click:Connect(function() Hub.copyPos() end)
	-- Full-Hub Animated Rainbow Prism Suite (Zero-Flash, Visible-Only, Zero-Lag)
	Hub.themeMode = Hub.themeMode or "Rainbow"
	Hub.rainbowTheme = (Hub.themeMode == "Rainbow")
	Hub.darkTheme = (Hub.themeMode == "Midnight Dark" or Hub.rainbowTheme)
	Hub.rainbow = Hub.rainbow or { hue = 0, acc = 0, cache = nil, grads = {}, espAcc = 0 }
	Hub.isUiVisible = function(obj)
		local p = obj
		local root = mf.Parent
		while p and p ~= root do
			if p:IsA("GuiObject") and not p.Visible then return false end
			p = p.Parent
		end
		return true
	end
	Hub.ensureRainbowGrad = function(obj, name)
		if not obj then return nil end
		local g = obj:FindFirstChild(name)
		if not g then
			g = Instance.new("UIGradient")
			g.Name = name
			g.Rotation = 25
			g.Parent = obj
		end
		return g
	end
	Hub.rebuildRainbowCache = function()
		local root = mf.Parent
		if not root then return end
		local cache = { btns = {}, boxes = {}, lbls = {}, frames = {} }
		local bIdx = 0
		for _, obj in ipairs(root:GetDescendants()) do
			if obj:IsA("TextButton") and obj.BackgroundTransparency < 0.9 then
				bIdx += 1
				local off = (bIdx * 0.032) % 1
				obj:SetAttribute("UniRbPh", off)
				local st = obj:FindFirstChildOfClass("UIStroke")
				table.insert(cache.btns, {
					o = obj, st = st, off = off,
					origBg = obj.BackgroundColor3, origTxt = obj.TextColor3,
					origSt = st and st.Color or nil, origAuto = obj.AutoButtonColor,
				})
			elseif obj:IsA("TextBox") then
				local st = obj:FindFirstChildOfClass("UIStroke")
				table.insert(cache.boxes, {
					o = obj, st = st,
					origBg = obj.BackgroundColor3, origTxt = obj.TextColor3,
					origSt = st and st.Color or nil,
				})
			elseif obj:IsA("TextLabel") then
				table.insert(cache.lbls, { o = obj, origTxt = obj.TextColor3 })
			elseif obj:IsA("Frame") and obj ~= mf and obj ~= hdr and obj ~= tabBar and obj ~= Hub.ui.scaleBar and obj.Name ~= "BlackScreen" and obj.Name ~= "IosSwitch" and obj.Name ~= "Knob" then
				local st = obj:FindFirstChildOfClass("UIStroke")
				if st or obj.BackgroundTransparency < 0.5 then
					table.insert(cache.frames, {
						o = obj, st = st,
						origBg = obj.BackgroundColor3,
						origSt = st and st.Color or nil,
					})
				end
			end
		end
		Hub.rainbow.cache = cache
		Hub.rainbow.grads.mf = Hub.ensureRainbowGrad(mf, "UniRbGrad")
		Hub.rainbow.grads.hdr = Hub.ensureRainbowGrad(hdr, "UniRbGrad")
		Hub.rainbow.grads.tabBar = Hub.ensureRainbowGrad(tabBar, "UniRbGrad")
		local tb = root:FindFirstChild("ToggleBtn", true)
		if tb and tb:IsA("GuiObject") then
			Hub.rainbow.grads.toggle = Hub.ensureRainbowGrad(tb, "UniRbGrad")
			Hub.rainbow.toggleBtn = tb
		end
	end
	Hub.restoreNonRainbowColors = function()
		local rb = Hub.rainbow
		if rb.grads then
			for _, g in pairs(rb.grads) do if g and g.Parent then g.Enabled = false end end
		end
		if rb.cache then
			for _, it in ipairs(rb.cache.btns) do
				if it.o and it.o.Parent then
					it.o.BackgroundColor3 = it.origBg
					it.o.TextColor3 = it.origTxt
					it.o.AutoButtonColor = (it.origAuto ~= nil) and it.origAuto or true
					if it.st and it.st.Parent and it.origSt then it.st.Color = it.origSt end
				end
			end
			for _, it in ipairs(rb.cache.boxes) do
				if it.o and it.o.Parent then
					it.o.BackgroundColor3 = it.origBg
					it.o.TextColor3 = it.origTxt
					if it.st and it.st.Parent and it.origSt then it.st.Color = it.origSt end
				end
			end
			for _, it in ipairs(rb.cache.lbls) do
				if it.o and it.o.Parent then it.o.TextColor3 = it.origTxt end
			end
			for _, it in ipairs(rb.cache.frames) do
				if it.o and it.o.Parent then
					it.o.BackgroundColor3 = it.origBg
					if it.st and it.st.Parent and it.origSt then it.st.Color = it.origSt end
				end
			end
		end
	end
	Hub.tickRainbow = function(force)
		if not Hub.rainbowTheme then return end
		pcall(function()
			local rb = Hub.rainbow
			if not rb.cache then Hub.rebuildRainbowCache() end
			local h = rb.hue
			local c1 = Color3.fromHSV(h, 0.90, 1)
			local c2 = Color3.fromHSV((h + 0.33) % 1, 0.90, 1)
			local c3 = Color3.fromHSV((h + 0.66) % 1, 0.90, 1)
			local gSeqVivid = ColorSequence.new({ ColorSequenceKeypoint.new(0, c1), ColorSequenceKeypoint.new(0.5, c2), ColorSequenceKeypoint.new(1, c3) })
			if rb.grads.toggle then rb.grads.toggle.Color = gSeqVivid; rb.grads.toggle.Rotation = (h * 360) % 360 end
			if Hub.perfHud and Hub.perfHud.enabled and Hub.perfHud.gui and Hub.perfHud.gui.Parent then
				local ps = Hub.perfHud.gui:FindFirstChildOfClass("UIStroke")
				if ps then
					ps.Color = Color3.fromRGB(255, 255, 255)
					local pg = ps:FindFirstChild("UniRbStrokeGrad")
					if pg then pg.Color = gSeqVivid; pg.Rotation = (h * 360) % 360 else ps.Color = c1 end
				end
				if Hub.perfHud.dot then Hub.perfHud.dot.BackgroundColor3 = c2 end
				if Hub.perfHud.lbl then Hub.perfHud.lbl.TextColor3 = Color3.fromHSV((h + 0.1) % 1, 0.30, 1) end
			end
			if Hub.more and Hub.more.hudMeta then
				for _, m in pairs(Hub.more.hudMeta) do
					if m and m.pill and m.pill.Parent and m.pill.Visible then
						local ph = (h + (m.idx or 1) * 0.08) % 1
						local pc1 = Color3.fromHSV(ph, 0.90, 1)
						local pc2 = Color3.fromHSV((ph + 0.33) % 1, 0.90, 1)
						local pc3 = Color3.fromHSV((ph + 0.66) % 1, 0.90, 1)
						if m.stroke and m.stroke.Parent then
							if m.grad and m.grad.Parent then
								m.stroke.Color = Color3.fromRGB(255, 255, 255)
								m.grad.Color = ColorSequence.new({
									ColorSequenceKeypoint.new(0, pc1),
									ColorSequenceKeypoint.new(0.5, pc2),
									ColorSequenceKeypoint.new(1, pc3),
								})
								m.grad.Rotation = (ph * 360) % 360
							else
								m.stroke.Color = pc1
							end
						end
						if m.dot and m.dot.Parent then m.dot.BackgroundColor3 = pc2 end
						if m.lbl and m.lbl.Parent then m.lbl.TextColor3 = Color3.fromHSV((ph + 0.1) % 1, 0.28, 1) end
					end
				end
			end
			if Hub.more and Hub.more.studioCard and Hub.more.studioCard.card and Hub.more.studioCard.card.Parent then
				local sc = Hub.more.studioCard
				if sc.stroke and sc.grad then
					sc.stroke.Color = Color3.fromRGB(255, 255, 255)
					sc.grad.Color = gSeqVivid
					sc.grad.Rotation = (h * 240) % 360
				end
				if sc.badge then sc.badge.TextColor3 = c1 end
				if sc.badgeStroke then sc.badgeStroke.Color = c2 end
				if sc.searchStroke then sc.searchStroke.Color = c3 end
			end
			if Hub.espItemEnabled and Hub.itemTags then
				for _, bb in pairs(Hub.itemTags) do
					if bb and bb.Parent then
						local tl = bb:FindFirstChild("Txt")
						if tl then tl.TextColor3 = c1 end
					end
				end
			end
			if not mf.Visible and not force then return end
			local bg1 = Color3.fromHSV(h, 0.68, 0.16)
			local bg2 = Color3.fromHSV((h + 0.33) % 1, 0.68, 0.18)
			local bg3 = Color3.fromHSV((h + 0.66) % 1, 0.68, 0.16)
			local bar1 = Color3.fromHSV(h, 0.72, 0.34)
			local bar2 = Color3.fromHSV((h + 0.33) % 1, 0.72, 0.38)
			local bar3 = Color3.fromHSV((h + 0.66) % 1, 0.72, 0.34)
			local gSeqBg = ColorSequence.new({ ColorSequenceKeypoint.new(0, bg1), ColorSequenceKeypoint.new(0.5, bg2), ColorSequenceKeypoint.new(1, bg3) })
			local gSeqBar = ColorSequence.new({ ColorSequenceKeypoint.new(0, bar1), ColorSequenceKeypoint.new(0.5, bar2), ColorSequenceKeypoint.new(1, bar3) })
			if rb.grads.mf then rb.grads.mf.Color = gSeqBg; rb.grads.mf.Rotation = (h * 360) % 360 end
			if rb.grads.hdr then rb.grads.hdr.Color = gSeqBar end
			if rb.grads.tabBar then rb.grads.tabBar.Color = gSeqBar end
			local mfStroke = mf:FindFirstChildOfClass("UIStroke"); if mfStroke then mfStroke.Color = c1 end
			local hdrSt = hdr:FindFirstChildOfClass("UIStroke"); if hdrSt then hdrSt.Color = c2 end
			local tbSt = tabBar:FindFirstChildOfClass("UIStroke"); if tbSt then tbSt.Color = c3 end
			if Hub.ui.scaleBar and Hub.ui.scaleBarGrad then
				Hub.ui.scaleBar.BackgroundColor3 = bar1
				Hub.ui.scaleBarGrad.Color = gSeqVivid
			end
			local cache = rb.cache
			if cache then
				for idx, it in ipairs(cache.btns) do
					local b = it.o
					if b and b.Parent and Hub.isUiVisible(b) then
						local ph = (h + (it.off or (idx * 0.032))) % 1
						local col = Color3.fromHSV(ph, 0.88, 1)
						local iosMeta = Hub.iosToggles and Hub.iosToggles[b]
						local isAct = (tabBtns and tabBtns[curTab] == b) or (b == rb.toggleBtn) or (iosMeta and iosMeta.state == true) or (b:GetAttribute("UniHubModeOn") == true) or (type(b.Text) == "string" and b.Text:find(": ON", 1, true) ~= nil)
						if b.AutoButtonColor then b.AutoButtonColor = false end
						if isAct then
							b.BackgroundColor3 = col
							b.TextColor3 = Color3.fromRGB(14, 16, 26)
						else
							b.BackgroundColor3 = Color3.fromHSV(ph, 0.58, 0.27)
							b.TextColor3 = Color3.fromHSV(ph, 0.16, 1)
						end
						if it.st and it.st.Parent then it.st.Color = col end
					end
				end
				for idx, it in ipairs(cache.boxes) do
					local bx = it.o
					if bx and bx.Parent and Hub.isUiVisible(bx) then
						local ph = (h + idx * 0.06) % 1
						bx.BackgroundColor3 = Color3.fromHSV(ph, 0.55, 0.18)
						bx.TextColor3 = Color3.fromRGB(255, 255, 255)
						if it.st and it.st.Parent then it.st.Color = Color3.fromHSV(ph, 0.90, 1) end
					end
				end
				for idx, it in ipairs(cache.lbls) do
					local lb = it.o
					if lb and lb.Parent and Hub.isUiVisible(lb) then
						lb.TextColor3 = Color3.fromHSV((h + idx * 0.05) % 1, 0.42, 1)
					end
				end
				for idx, it in ipairs(cache.frames) do
					local fr = it.o
					if fr and fr.Parent and Hub.isUiVisible(fr) then
						local ph = (h + idx * 0.07) % 1
						fr.BackgroundColor3 = Color3.fromHSV(ph, 0.55, 0.22)
						if it.st and it.st.Parent then it.st.Color = Color3.fromHSV(ph, 0.90, 1) end
					end
				end
			end
		end)
	end
	Hub.applyThemeMode = function()
		local m = Hub.themeMode or "Rainbow"
		Hub.rainbowTheme = (m == "Rainbow")
		Hub.darkTheme = (m == "Midnight Dark" or Hub.rainbowTheme)
		if m == "Rainbow" then
			if not Hub.rainbow.cache then Hub.rebuildRainbowCache() end
			mf.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			hdr.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			tabBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			for _, g in pairs(Hub.rainbow.grads) do if g and g.Parent then g.Enabled = true end end
			local ms = mf:FindFirstChildOfClass("UIStroke"); if ms then ms.Thickness = 2.0 end
			dropMenu.BackgroundColor3 = Color3.fromRGB(20, 22, 38)
		elseif m == "Midnight Dark" then
			Hub.restoreNonRainbowColors()
			mf.BackgroundColor3 = Color3.fromRGB(19, 26, 40)
			hdr.BackgroundColor3 = Color3.fromRGB(28, 39, 58)
			tabBar.BackgroundColor3 = Color3.fromRGB(28, 39, 58)
			titleLbl.TextColor3 = Color3.fromRGB(235, 243, 255)
			fpsLbl.TextColor3 = Color3.fromRGB(148, 175, 214)
			Hub.ui.scaleBar.BackgroundColor3 = Color3.fromRGB(28, 39, 58)
			Hub.ui.scaleBarGrad.Color = ColorSequence.new(Color3.fromRGB(36, 49, 72), Color3.fromRGB(24, 34, 52))
			dropMenu.BackgroundColor3 = Color3.fromRGB(22, 31, 48)
			local ms = mf:FindFirstChildOfClass("UIStroke"); if ms then ms.Color = T.borderFocus; ms.Thickness = 1.2 end
		else
			Hub.restoreNonRainbowColors()
			mf.BackgroundColor3 = T.panelBg
			hdr.BackgroundColor3 = T.headerBg
			tabBar.BackgroundColor3 = T.headerBg
			titleLbl.TextColor3 = T.textInk
			fpsLbl.TextColor3 = T.textSub
			Hub.ui.scaleBar.BackgroundColor3 = T.headerBg
			Hub.ui.scaleBarGrad.Color = ColorSequence.new(Color3.fromRGB(224, 241, 255), Color3.fromRGB(205, 230, 255))
			dropMenu.BackgroundColor3 = T.panelBg
			local ms = mf:FindFirstChildOfClass("UIStroke"); if ms then ms.Color = T.borderSoft; ms.Thickness = 1.2 end
		end
		for _, fn in ipairs(scrollThemeUpdaters) do fn() end
		refreshUi()
		if Hub.rainbowTheme then Hub.tickRainbow(true) end
	end
	Hub.ui.themeBtn.MouseButton1Click:Connect(function()
		local m = Hub.themeMode or "Rainbow"
		if m == "Rainbow" then Hub.themeMode = "Ice Glass"
		elseif m == "Ice Glass" then Hub.themeMode = "Midnight Dark"
		else Hub.themeMode = "Rainbow" end
		Hub.applyThemeMode()
	end)
	Hub.track(RunService.RenderStepped:Connect(function(dt)
		if not Hub.rainbowTheme then return end
		local rb = Hub.rainbow
		rb.hue = (rb.hue + (dt or 0.016) * 0.22) % 1
		rb.acc = (rb.acc or 0) + (dt or 0.016)
		if rb.acc < 0.05 then return end
		rb.acc = 0
		Hub.tickRainbow(false)
	end))
	Hub.applyThemeMode()
	-- Quick Pin (+) Shortcut Cloner: tap `+`, then tap any Hub button to float a draggable copy outside
	Hub.fireTargetButton = function(btn)
		if not btn or not btn.Parent then return end
		local fired = false
		if typeof(firesignal) == "function" then
			local ok1 = pcall(firesignal, btn.Activated)
			local ok2 = pcall(firesignal, btn.MouseButton1Click)
			fired = ok1 or ok2
		end
		if not fired then
			pcall(function() btn:Activate() end)
		end
	end
	Hub.isPinnableButton = function(obj)
		if not obj or not obj:IsA("TextButton") then return false end
		if obj == Hub.ui.pinBtn or obj == minBtn or obj == closeBtn then return false end
		if type(obj.Name) == "string" and obj.Name:match("^Del%d+$") then return false end
		if obj:IsDescendantOf(hdr) or obj:IsDescendantOf(tabBar) then return false end
		if Hub.ui.scaleBar and obj:IsDescendantOf(Hub.ui.scaleBar) then return false end
		if tabBtns then
			for _, tb in pairs(tabBtns) do
				if obj == tb then return false end
			end
		end
		if Hub.ui.wpScroll and obj:IsDescendantOf(Hub.ui.wpScroll) then return true end
		for _, p in pairs(pages) do
			if p and obj:IsDescendantOf(p) then return true end
		end
		return false
	end
	Hub.spawnPinnedButton = function(origBtn)
		if not Hub.isPinnableButton(origBtn) then return end
		local P = Hub.pin
		P.count = (P.count or 0) + 1
		local meta = Hub.iosToggles and Hub.iosToggles[origBtn]
		local hasToggle = (meta ~= nil)
		local wrap = Instance.new("Frame")
		wrap.Name = "UniHub_Pinned_" .. tostring(P.count)
		wrap.Size = hasToggle and UDim2.fromOffset(146, 28) or UDim2.fromOffset(122, 28)
		wrap.Position = UDim2.fromOffset(20 + ((P.count - 1) % 4) * 18, 60 + ((P.count - 1) % 6) * 34)
		wrap.BackgroundColor3 = Color3.fromRGB(18, 22, 38)
		wrap.BackgroundTransparency = 0.08
		wrap.BorderSizePixel = 0
		wrap.Active = true
		wrap.ZIndex = 45
		wrap.Parent = mf.Parent
		round(wrap, 8)
		local wst = stroke(wrap, Color3.fromRGB(108, 172, 255), 1.4, 0.1)
		local actBtn = Instance.new("TextButton")
		actBtn.Position = UDim2.fromOffset(0, 0)
		actBtn.Size = hasToggle and UDim2.new(1, -50, 1, 0) or UDim2.new(1, -22, 1, 0)
		actBtn.BackgroundTransparency = 1
		actBtn.Font = Enum.Font.GothamBold
		actBtn.TextSize = 9
		actBtn.TextXAlignment = Enum.TextXAlignment.Left
		actBtn.TextColor3 = Color3.fromRGB(240, 248, 255)
		actBtn.TextTruncate = Enum.TextTruncate.AtEnd
		local pinWpIdx = origBtn:GetAttribute("UniPinWpIdx")
		local pinAction = origBtn:GetAttribute("UniPinAction")
		local pinLabelOverride = origBtn:GetAttribute("UniPinLabel")
		local function getPinnedText()
			if type(pinLabelOverride) == "string" and pinLabelOverride ~= "" then return pinLabelOverride end
			return tostring((origBtn and origBtn.Parent and origBtn.Text ~= "" and origBtn.Text) or (origBtn and origBtn.Name) or "Shortcut")
		end
		actBtn.Text = getPinnedText()
		actBtn.ZIndex = 46
		actBtn.Parent = wrap
		local padA = Instance.new("UIPadding", actBtn); padA.PaddingLeft = UDim.new(0, 7); padA.PaddingRight = UDim.new(0, 2)
		local swTrack, swKnob, swTw = nil, nil, nil
		if hasToggle then
			swTrack = Instance.new("Frame")
			swTrack.Name = "IosSwitch"
			swTrack.AnchorPoint = Vector2.new(1, 0.5)
			swTrack.Position = UDim2.new(1, -22, 0.5, 0)
			swTrack.Size = UDim2.fromOffset(24, 13)
			swTrack.BackgroundColor3 = Color3.fromRGB(71, 85, 105)
			swTrack.BorderSizePixel = 0
			swTrack.Active = false
			swTrack.ZIndex = 46
			swTrack.Parent = wrap
			round(swTrack, 99)
			swKnob = Instance.new("Frame")
			swKnob.Name = "Knob"
			swKnob.AnchorPoint = Vector2.new(0, 0.5)
			swKnob.Position = UDim2.new(0, 2, 0.5, 0)
			swKnob.Size = UDim2.fromOffset(9, 9)
			swKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			swKnob.BorderSizePixel = 0
			swKnob.Active = false
			swKnob.ZIndex = 47
			swKnob.Parent = swTrack
			round(swKnob, 99)
			stroke(swKnob, Color3.fromRGB(15, 23, 42), 0.5, 0.85)
		end
		local rmBtn = Instance.new("TextButton")
		rmBtn.AnchorPoint = Vector2.new(1, 0.5)
		rmBtn.Position = UDim2.new(1, -3, 0.5, 0)
		rmBtn.Size = UDim2.fromOffset(16, 16)
		rmBtn.BackgroundColor3 = Color3.fromRGB(239, 68, 68)
		rmBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		rmBtn.Font = Enum.Font.GothamBold
		rmBtn.TextSize = 9
		rmBtn.Text = "×"
		rmBtn.BorderSizePixel = 0
		rmBtn.ZIndex = 47
		rmBtn.Parent = wrap
		round(rmBtn, 5)
		local lastSwState = nil
		local function syncPinnedVisual(animate)
			if not actBtn or not actBtn.Parent then return end
			actBtn.Text = getPinnedText()
			if hasToggle and swTrack and swKnob then
				local curMeta = Hub.iosToggles and Hub.iosToggles[origBtn]
				local isOn = (curMeta and curMeta.state == true) or (origBtn:GetAttribute("UniHubModeOn") == true)
				local tCol = isOn and Color3.fromRGB(52, 199, 89) or Color3.fromRGB(71, 85, 105)
				local tPos = isOn and UDim2.new(0, 13, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
				if wst then
					wst.Color = isOn and Color3.fromRGB(52, 199, 89) or Color3.fromRGB(108, 172, 255)
				end
				if animate and lastSwState ~= isOn then
					if swTw then pcall(function() swTw:Cancel() end) end
					swTw = TweenService:Create(swKnob, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = tPos })
					swTw:Play()
					TweenService:Create(swTrack, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundColor3 = tCol }):Play()
				else
					swTrack.BackgroundColor3 = tCol
					swKnob.Position = tPos
				end
				lastSwState = isOn
			end
		end
		syncPinnedVisual(false)
		local conns = {}
		table.insert(conns, origBtn:GetPropertyChangedSignal("Text"):Connect(function() syncPinnedVisual(true) end))
		table.insert(conns, origBtn:GetAttributeChangedSignal("UniHubModeOn"):Connect(function() syncPinnedVisual(true) end))
		if hasToggle and meta.track then
			table.insert(conns, meta.track:GetPropertyChangedSignal("BackgroundColor3"):Connect(function() syncPinnedVisual(true) end))
		end
		for _, c in ipairs(conns) do Hub.track(c) end
		-- Smooth PC + Mobile drag vs tap detection (works across entire pill body)
		local dragging, moved, dragStart, startPos = false, false, nil, nil
		local uis = game:GetService("UserInputService")
		local function onDragBegin(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				dragging = true; moved = false; dragStart = inp.Position; startPos = wrap.Position
			end
		end
		local function onDragEnd(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				local wasTap = dragging and not moved
				dragging = false
				if wasTap then
					if pinWpIdx ~= nil and Hub.tpWaypoint then
						pcall(Hub.tpWaypoint, pinWpIdx)
					elseif pinAction == "tpSelPlr" then
						if not (Hub.wpSelPlayer and Hub.wpSelPlayer.Parent == Players) and Hub.cycleWpPlayer then Hub.cycleWpPlayer() end
						if Hub.wpSelPlayer and Hub.wpSelPlayer.Character and Hub.tpToModel then Hub.tpToModel(Hub.wpSelPlayer.Character) end
					elseif pinAction == "tpSelNpc" then
						if not (Hub.wpSelNpc and Hub.wpSelNpc.Parent) and Hub.cycleWpNpc then Hub.cycleWpNpc() end
						if Hub.wpSelNpc and Hub.tpToModel then Hub.tpToModel(Hub.wpSelNpc) end
					else
						Hub.fireTargetButton(origBtn)
					end
					task.delay(0.05, function() syncPinnedVisual(true) end)
				elseif moved and Hub.saveUiSelections then
					Hub.saveUiSelections()
				end
			end
		end
		actBtn.InputBegan:Connect(onDragBegin)
		actBtn.InputEnded:Connect(onDragEnd)
		wrap.InputBegan:Connect(onDragBegin)
		wrap.InputEnded:Connect(onDragEnd)
		local moveConn = uis.InputChanged:Connect(function(inp)
			if dragging and wrap.Parent and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
				local delta = inp.Position - dragStart
				if math.abs(delta.X) > 6 or math.abs(delta.Y) > 6 then moved = true end
				wrap.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
			end
		end)
		Hub.track(moveConn)
		table.insert(conns, moveConn)
		local pinEntry = { wrap = wrap, st = wst, lbl = actBtn, swTrack = swTrack, swKnob = swKnob, btnName = origBtn.Name, action = pinAction, wpIdx = pinWpIdx }
		rmBtn.Activated:Connect(function()
			for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
			for idx, it in ipairs(P.items) do
				if it == pinEntry then table.remove(P.items, idx) break end
			end
			pcall(function() wrap:Destroy() end)
			if Hub.saveUiSelections then Hub.saveUiSelections() end
		end)
		table.insert(P.items, pinEntry)
		if not Hub.restoringCache and Hub.saveUiSelections then Hub.saveUiSelections() end
		return wrap
	end
	Hub.setPinMode = function(on)
		Hub.pin.mode = on and true or false
		if Hub.ui.pinBtn then
			Hub.ui.pinBtn.Text = Hub.pin.mode and "Pick..." or "Set Key"
			Hub.ui.pinBtn:SetAttribute("UniHubModeOn", Hub.pin.mode)
		end
	end
	Hub.ui.pinBtn.Activated:Connect(function()
		Hub.setPinMode(not Hub.pin.mode)
	end)
	local function attachPinHook(obj)
		local hooked = Hub.pin.hooked or {}
		Hub.pin.hooked = hooked
		if Hub.isPinnableButton(obj) and not hooked[obj] then
			hooked[obj] = true
			obj.InputBegan:Connect(function(inp)
				if (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) and Hub.isPinnableButton(obj) then
					if Hub.farm and Hub.farm.pickingStepIdx and Hub.bindStepToButton then
						if Hub.isStepSelectableButton and not Hub.isStepSelectableButton(obj) then
							return
						end
						local sIdx = Hub.farm.pickingStepIdx
						Hub.farm.pickingStepIdx = nil
						Hub.bindStepToButton(sIdx, obj)
						return
					end
					if Hub.pin and Hub.pin.mode then
						Hub.setPinMode(false)
						Hub.spawnPinnedButton(obj)
					end
				end
			end)
		end
	end
	Hub.hookPinTargets = function()
		for _, obj in ipairs(mf:GetDescendants()) do
			attachPinHook(obj)
		end
	end
	Hub.track(mf.DescendantAdded:Connect(function(obj)
		if obj:IsA("TextButton") then
			task.defer(attachPinHook, obj)
		end
	end))
	task.defer(Hub.hookPinTargets)
	closeBtn.MouseButton1Click:Connect(function()
		if Hub.env.UniV7_Cleanup then pcall(Hub.env.UniV7_Cleanup) end
	end)
	Hub.track(RunService.RenderStepped:Connect(function(dt)
		if Hub.fovLocked and camera and math.abs(camera.FieldOfView - Hub.fovVal) > 0.25 then
			camera.FieldOfView = Hub.fovVal
		end
		Hub.fpsFrames += 1
		Hub.fpsAccum += dt
		if Hub.fpsAccum >= 0.6 then
			Hub.fpsVal = math.max(1, math.floor(Hub.fpsFrames / Hub.fpsAccum + 0.5))
			Hub.fpsFrames = 0
			Hub.fpsAccum = 0
			if fpsLbl.Parent and mf.Visible then
				fpsLbl.Text = string.format("%d FPS|%dms", Hub.fpsVal, Hub.getPingMs())
			end
		end
	end))

	Hub.ui.espLineBtn.MouseButton1Click:Connect(function()
		Hub.espLineEnabled = not Hub.espLineEnabled
		if not Hub.espLineEnabled then
			for _, r in pairs(plrEspRecords) do if r.tracerLine then r.tracerLine.Visible = false end end
			for _, r in pairs(npcEspRecords) do if r.tracerLine then r.tracerLine.Visible = false end end
		end
		refreshUi()
	end)
	Hub.ui.lineOrigBtn.MouseButton1Click:Connect(function()
		Hub.lineOriginMode = (Hub.lineOriginMode % 3) + 1
		refreshUi()
	end)
	local function doCreateWp()
		if Hub.createWaypoint(Hub.ui.wpNameBox.Text) then
			Hub.ui.wpNameBox.Text = ""
			Hub.renderWaypoints()
		end
	end
	Hub.ui.wpCreateBtn.MouseButton1Click:Connect(doCreateWp)
	Hub.ui.wpNameBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then doCreateWp() end
	end)
	Hub.ui.wpCopyBtn.MouseButton1Click:Connect(function() Hub.copyWaypoints() end)
	Hub.ui.antiSitBtn.MouseButton1Click:Connect(function() Hub.antiSitEnabled = not Hub.antiSitEnabled refreshUi() end)
	Hub.ui.spinBtn.MouseButton1Click:Connect(function() spinDodgeEnabled = not spinDodgeEnabled refreshUi() end)
	Hub.ui.zoomBtn.MouseButton1Click:Connect(function() Hub.setZoomUnlock(not Hub.maxZoomUnlocked) refreshUi() end)
	Hub.ui.fovLockBtn.MouseButton1Click:Connect(function() Hub.fovLocked = not Hub.fovLocked refreshUi() end)
	Hub.ui.cam1stBtn.MouseButton1Click:Connect(function() Hub.setCamViewMode(1) refreshUi() end)
	Hub.ui.cam3rdBtn.MouseButton1Click:Connect(function() Hub.setCamViewMode(3) refreshUi() end)
	Hub.ui.camResetBtn.MouseButton1Click:Connect(function()
		Hub.setCamViewMode(0)
		Hub.fovVal = 70
		origFov = 70
		pcall(function() camera.FieldOfView = 70 end)
		refreshUi()
	end)
	Hub.ui.camZoomMinus.MouseButton1Click:Connect(function()
		Hub.applyCamZoomDist(Hub.camZoomDist - 4)
		refreshUi()
	end)
	Hub.ui.camZoomPlus.MouseButton1Click:Connect(function()
		Hub.applyCamZoomDist(Hub.camZoomDist + 4)
		refreshUi()
	end)
	Hub.ui.camZoomDef.MouseButton1Click:Connect(function()
		Hub.applyCamZoomDist(14)
		refreshUi()
	end)
	Hub.ui.camZoomBox.FocusLost:Connect(function()
		local n = tonumber(Hub.ui.camZoomBox.Text:match("%d+"))
		if n then Hub.applyCamZoomDist(n) end
		refreshUi()
	end)
	Hub.ui.camRotL.MouseButton1Click:Connect(function() Hub.rotateCamYaw(-30) end)
	Hub.ui.camRotR.MouseButton1Click:Connect(function() Hub.rotateCamYaw(30) end)
	Hub.ui.camRotC.MouseButton1Click:Connect(function()
		Hub.rotateCamYaw(-Hub.camYawOffset)
		Hub.camYawOffset = 0
	end)
	Hub.ui.coreGuiBtn.MouseButton1Click:Connect(function()
		pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.All, true) end)
	end)


	-- Right-edge vertical UI Scale slider logic (min 0.50x, max 3.00x)
	Hub.applyScaleFromScreenY = function(screenY)
		local tr = Hub.ui.scaleTrack
		if not tr or not tr.Parent then return end
		local topY = tr.AbsolutePosition.Y
		local h = math.max(1, tr.AbsoluteSize.Y)
		local ratio = math.clamp((screenY - topY) / h, 0, 1) -- 0 = top (3.00), 1 = bottom (0.50)
		local newScale = math.floor((3.00 - ratio * 2.50) * 100 + 0.5) / 100
		Hub.uiScaleVal = newScale
		Hub.ui.uiScale.Scale = newScale
		Hub.ui.scaleKnob.Position = UDim2.new(0.5, 0, ratio, 0)
		Hub.ui.scaleFill.Size = UDim2.new(1, 0, 1 - ratio, 0)
		Hub.ui.scaleTip.Text = string.format("%.2fx", newScale)
	end
	Hub.syncScaleKnob = function()
		Hub.uiScaleVal = math.clamp(Hub.uiScaleVal, 0.50, 3.00)
		local ratio = math.clamp((3.00 - Hub.uiScaleVal) / 2.50, 0, 1)
		Hub.ui.uiScale.Scale = Hub.uiScaleVal
		Hub.ui.scaleKnob.Position = UDim2.new(0.5, 0, ratio, 0)
		Hub.ui.scaleFill.Size = UDim2.new(1, 0, 1 - ratio, 0)
		Hub.ui.scaleTip.Text = string.format("%.2fx", Hub.uiScaleVal)
	end
	Hub.syncScaleKnob()

	Hub.ui.scaleBar.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			Hub.draggingScale = true
			Hub.ui.scaleTip.Visible = true
			Hub.applyScaleFromScreenY(inp.Position.Y)
		end
	end)
	Hub.track(UIS.InputChanged:Connect(function(inp)
		if not Hub.draggingScale then return end
		if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
			Hub.applyScaleFromScreenY(inp.Position.Y)
		end
	end))
	Hub.track(UIS.InputEnded:Connect(function(inp)
		if not Hub.draggingScale then return end
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			Hub.draggingScale = false
			Hub.ui.scaleTip.Visible = false
		end
	end))

	Hub.ui.tgtOpenPicker = function()
		Hub.openPicker(Hub.ui.tgtPicker, {
			searchable = true,
			current = Hub.tgt.name,
			options = function() return Hub.playerOptions("🎲 Auto (Auto mode)", "Auto") end,
			onPick = function(v)
				Hub.tgt.npcName = nil
				Hub.tgt.npcModel = nil
				Hub.tgt.name = v
				Hub.tgt.current = nil
				refreshUi()
			end,
		})
	end
	Hub.ui.tgtPicker.MouseButton1Click:Connect(Hub.ui.tgtOpenPicker)
	Hub.ui.tgtArrow.MouseButton1Click:Connect(Hub.ui.tgtOpenPicker)
	Hub.ui.tgtOpenNpcPicker = function()
		Hub.openPicker(Hub.ui.tgtNpcPicker, {
			searchable = true,
			current = Hub.tgt.npcName or "Off",
			options = function() return Hub.npcOptions("Off (Players)", "Off") end,
			onPick = function(v)
				if v == "Off" then
					Hub.tgt.npcName = nil
					Hub.tgt.npcModel = nil
				else
					Hub.tgt.npcName = v
					Hub.tgt.npcModel = nil
				end
				refreshUi()
			end,
		})
	end
	Hub.ui.tgtNpcPicker.MouseButton1Click:Connect(Hub.ui.tgtOpenNpcPicker)
	Hub.ui.tgtNpcArrow.MouseButton1Click:Connect(Hub.ui.tgtOpenNpcPicker)
	Hub.ui.tgtToggle.MouseButton1Click:Connect(function()
		local S = Hub.tgt
		Hub.tgtSetEnabled(not (S.enabled and not S.spam), false)
		refreshUi()
	end)
	Hub.ui.tgtSpamBtn.MouseButton1Click:Connect(function()
		local S = Hub.tgt
		Hub.tgtSetEnabled(not (S.enabled and S.spam), true)
		refreshUi()
	end)
	if Hub.uiSavedCfg then
		if typeof(Hub.uiSavedCfg.tgtStyle) == "string" and Hub.uiSavedCfg.tgtStyle ~= "" then Hub.tgt.style = Hub.uiSavedCfg.tgtStyle end
		if typeof(Hub.uiSavedCfg.tgtAuto) == "string" and Hub.uiSavedCfg.tgtAuto ~= "" then Hub.tgt.auto = Hub.uiSavedCfg.tgtAuto end
	end
	Hub.ui.tgtStyleBtn.MouseButton1Click:Connect(function()
		Hub.openPicker(Hub.ui.tgtStyleBtn, {
			searchable = false,
			current = Hub.tgt.style,
			options = function() return Hub.tgtStyleOptions end,
			onPick = function(v)
				Hub.tgt.style = v
				if Hub.saveUiSelections then Hub.saveUiSelections() end
				refreshUi()
			end,
		})
	end)
	Hub.ui.tgtAutoBtn.MouseButton1Click:Connect(function()
		Hub.openPicker(Hub.ui.tgtAutoBtn, {
			searchable = false,
			current = Hub.tgt.auto,
			options = function() return Hub.tgtAutoOptions end,
			onPick = function(v)
				Hub.tgt.auto = v
				Hub.tgt.current = nil
				if v ~= "Off" then Hub.tgt.name = "Auto" end
				if Hub.saveUiSelections then Hub.saveUiSelections() end
				refreshUi()
			end,
		})
	end)
	Hub.ui.tgtMoveBtn.MouseButton1Click:Connect(function()
		Hub.openPicker(Hub.ui.tgtMoveBtn, {
			searchable = false,
			current = Hub.tgt.move,
			options = function() return Hub.tgtMoveOptions end,
			onPick = function(v)
				Hub.tgt.move = v
				refreshUi()
			end,
		})
	end)
	Hub.ui.tgtDistBox.FocusLost:Connect(function()
		local v = tonumber(Hub.ui.tgtDistBox.Text)
		if v then Hub.tgt.dist = math.clamp(v, -200, 200) end
		refreshUi()
	end)
	Hub.ui.tgtHeightBox.FocusLost:Connect(function()
		local v = tonumber(Hub.ui.tgtHeightBox.Text)
		if v then Hub.tgt.height = math.clamp(v, -100, 300) end
		refreshUi()
	end)

	do
		local U = Hub.ui
		local function withShader(fn)
			local A = Hub.shaderEnsure()
			if A then fn(A) end
			Hub.shaderRefresh()
		end
		U.shMaster.MouseButton1Click:Connect(function()
			if Hub.shader then Hub.shader.cleanup() else Hub.shaderEnsure() end
			Hub.shaderRefresh()
		end)
		U.shLight.MouseButton1Click:Connect(function() withShader(function(A) A.setShader(not A.isShaderOn()) end) end)
		U.shFlow.MouseButton1Click:Connect(function() withShader(function(A) A.setFlow(not A.isFlow()) end) end)
		U.shPerf.MouseButton1Click:Connect(function() withShader(function(A) A.setPerf(not A.isPerf()) end) end)
		local function applyShaderTimeInput()
			withShader(function(A)
				local raw = U.shTimeBox.Text
				local t = tonumber(raw) or A.parseTime(raw)
				if t then A.setTime(math.clamp(t, 0, 24)) else U.shTimeBox.Text = A.formatTime(A.getClock()) end
			end)
		end
		U.shTimeBox.FocusLost:Connect(applyShaderTimeInput)
		if U.shTimeSet then U.shTimeSet.MouseButton1Click:Connect(applyShaderTimeInput) end
		for _, b in ipairs(U.shChips) do
			b.MouseButton1Click:Connect(function() withShader(function(A) A.setTime(b:GetAttribute("Hour")) end) end)
		end
		for _, b in ipairs(U.shPresets) do
			b.MouseButton1Click:Connect(function() withShader(function(A) A.preset(b:GetAttribute("Key")) end) end)
		end
		for name, b in pairs(U.shWeather) do
			b.MouseButton1Click:Connect(function() withShader(function(A) A.setWeather(name, not A.Weather[name]) end) end)
		end
		U.shClearW.MouseButton1Click:Connect(function() withShader(function(A) A.clearWeather() end) end)
		U.shColor.MouseButton1Click:Connect(function() withShader(function(A) A.setColorEnabled(not A.Color.Enabled) end) end)
		U.shRgb.MouseButton1Click:Connect(function() withShader(function(A) A.setRgb(not A.Color.RgbCycle) end) end)
		U.shHexBox.FocusLost:Connect(function()
			withShader(function(A)
				local c = A.parseHex(U.shHexBox.Text)
				if c then A.pickColor(c) else U.shHexBox.Text = A.toHex(A.Color.SelectedColor) end
			end)
		end)
		for _, p in ipairs(U.shPalette) do
			p.btn.MouseButton1Click:Connect(function() withShader(function(A) A.pickColor(p.color) end) end)
		end
		U.shCBeam.MouseButton1Click:Connect(function() withShader(function(A) A.setColorize("Beams", not A.Color.ApplyBeams) end) end)
		U.shCMote.MouseButton1Click:Connect(function() withShader(function(A) A.setColorize("Motes", not A.Color.ApplyMotes) end) end)
		U.shCAtmo.MouseButton1Click:Connect(function() withShader(function(A) A.setColorize("Atmo", not A.Color.ApplyAtmosphere) end) end)
		for _, g in ipairs(Hub.shGearDefs) do
			local box = U.shGear[g[2]]
			box.FocusLost:Connect(function()
				local v = tonumber(box.Text)
				withShader(function(A)
					if not v then return end
					if g[2] == "Flow" then A.setFlowSpeed(math.clamp(v, 0, 5)) else A.setGear(g[2], math.clamp(v, -3, 5)) end
				end)
			end)
		end
		U.shResetGear.MouseButton1Click:Connect(function() withShader(function(A) A.resetGear() end) end)
	end

	minBtn.MouseButton1Click:Connect(hidePanel)
	drag(toggleBtn, function() if mf.Visible then hidePanel() else showPanel() end refreshUi() end, isGuiLocked, function() return Hub.dragLocked == true end)

	Hub.track(UIS.InputBegan:Connect(function(inp, gp)
		if inp.UserInputType == Enum.UserInputType.Keyboard then
			if waitingForKey then
				if inp.KeyCode ~= Enum.KeyCode.Unknown then toggleKey = inp.KeyCode end
				waitingForKey = false
				refreshUi()
				return
			end
			if not gp and inp.KeyCode == toggleKey then
				if flying then stopFly() else startFly(activeMode or "CFly") end
				refreshUi()
			end
		end
	end))

	Hub.shaderRefresh = function()
		local U, A = Hub.ui, Hub.shader
		if not U.shMaster then return end
		styleTgl(U.shMaster, A ~= nil, "Shader: ON", "Shader: OFF", T.btnSky)
		styleTgl(U.shLight, A ~= nil and A.isShaderOn(), "Light FX: ON", "Light FX: OFF", T.btnIce)
		styleTgl(U.shFlow, A ~= nil and A.isFlow(), "Time Flow: ON", "Time Flow: OFF", T.btnIce)
		styleTgl(U.shPerf, A ~= nil and A.isPerf(), "Performance: ON", "Performance: OFF", T.btnIce)
		for name, b in pairs(U.shWeather) do
			local lb = Hub.shWeatherLabel[name]
			styleTgl(b, A ~= nil and A.Weather[name], "● " .. lb, lb, T.btnSky)
		end
		styleTgl(U.shColor, A ~= nil and A.Color.Enabled, "Color: ON", "Color: OFF", T.btnSky)
		styleTgl(U.shRgb, A ~= nil and A.Color.RgbCycle, "RGB Cycle: ON", "RGB Cycle: OFF", T.btnIce)
		styleTgl(U.shCBeam, A == nil or A.Color.ApplyBeams, "● Beams", "Beams", T.btnIce)
		styleTgl(U.shCMote, A == nil or A.Color.ApplyMotes, "● Particles", "Particles", T.btnIce)
		styleTgl(U.shCAtmo, A == nil or A.Color.ApplyAtmosphere, "● Atmosphere", "Atmosphere", T.btnIce)
		for _, g in ipairs(Hub.shGearDefs) do
			local box = U.shGear[g[2]]
			if box and not box:IsFocused() then
				local v = g[3]
				if A then v = (g[2] == "Flow") and A.getFlowSpeed() or A.Gear[g[2]] end
				box.Text = string.format(g[2] == "Flow" and "%.3f" or "%.2f", v)
			end
		end
	end
	Hub.refreshUi = refreshUi
	if Hub.syncMoreToggles then pcall(Hub.syncMoreToggles) end
	bindEsp(function()
		refreshUi()
		if dropMenu.Visible then rebuildAimTargetMenu() end
	end)
	bindUniversal()
	Hub.getCacheExtras = function()
		local fm = Hub.farm
		return {
			-- Movement / Player
			noclip = (noclip == true),
			boostSpeedEnabled = (boostSpeedEnabled == true),
			boostSpeedVal = tonumber(boostSpeedVal),
			cframeSpeedEnabled = (cframeSpeedEnabled == true),
			airWalkEnabled = (airWalkEnabled == true),
			jumpBoostEnabled = (jumpBoostEnabled == true),
			jumpBoostVal = tonumber(jumpBoostVal),
			cframeJumpEnabled = (cframeJumpEnabled == true),
			infJumpEnabled = (infJumpEnabled == true),
			bunnyHopEnabled = (bunnyHopEnabled == true),
			wallTpEnabled = (wallTpEnabled == true),
			anchorPlayerEnabled = (anchorPlayerEnabled == true),
			safeFallEnabled = (safeFallEnabled == true),
			spinDodge = (spinDodgeEnabled == true),
			flySpeed = tonumber(flySpeed),
			toggleKeyName = toggleKey and toggleKey.Name or nil,
			-- Combat
			aimPlayerEnabled = (aimPlayerEnabled == true),
			aimNpcEnabled = (aimNpcEnabled == true),
			aimLockEnabled = (aimLockEnabled == true),
			silentAimEnabled = (silentAimEnabled == true),
			wallCheckEnabled = (wallCheckEnabled == true),
			shiftLockEnabled = (shiftLockEnabled == true),
			crosshairEnabled = (crosshairEnabled == true),
			-- ESP / Visual
			espPlayerEnabled = (espPlayerEnabled == true),
			espNpcEnabled = (espNpcEnabled == true),
			espHighlightEnabled = (espHighlightEnabled == true),
			espNameEnabled = (espNameEnabled == true),
			espHpEnabled = (espHpEnabled == true),
			espDistEnabled = (espDistEnabled == true),
			espBoxEnabled = (espBoxEnabled == true),
			espSkeletonEnabled = (espSkeletonEnabled == true),
			xrayEnabled = (xrayEnabled == true),
			-- Defense
			antiAfkEnabled = (antiAfkEnabled == true),
			antiFlingEnabled = (antiFlingEnabled == true),
			antiVoidEnabled = (antiVoidEnabled == true),
			antiHitEnabled = (antiHitEnabled == true),
			-- UI / Theme / Farm
			darkTheme = (Hub.darkTheme == true),
			fovVal = tonumber(Hub.fovVal),
			farmMoveMode = fm and fm.moveMode or nil,
			farmCollectFilter = fm and fm.collectFilter or nil,
		}
	end

	-- Restore ALL previously enabled toggles, numeric settings, hotkey & Set Key pins
	do
		local saved = Hub.loadUiSelections and Hub.loadUiSelections() or Hub.uiSavedCfg
		if typeof(saved) == "table" and Hub.autoSaveCache ~= false then
			Hub.restoringCache = true
			pcall(function()
				-- Movement / Player
				if tonumber(saved.flySpeed) then flySpeed = math.clamp(tonumber(saved.flySpeed), 1, 500) end
				if tonumber(saved.boostSpeedVal) then boostSpeedVal = math.clamp(tonumber(saved.boostSpeedVal), 1, 500) end
				if tonumber(saved.jumpBoostVal) then jumpBoostVal = math.clamp(tonumber(saved.jumpBoostVal), 1, 500) end
				if typeof(saved.toggleKeyName) == "string" and Enum.KeyCode[saved.toggleKeyName] then
					toggleKey = Enum.KeyCode[saved.toggleKeyName]
				end
				if saved.noclip == true then setNoclip(true) end
				if saved.boostSpeedEnabled ~= nil then boostSpeedEnabled = (saved.boostSpeedEnabled == true) end
				if saved.cframeSpeedEnabled ~= nil then cframeSpeedEnabled = (saved.cframeSpeedEnabled == true) end
				if saved.airWalkEnabled ~= nil then airWalkEnabled = (saved.airWalkEnabled == true) end
				if saved.jumpBoostEnabled ~= nil then jumpBoostEnabled = (saved.jumpBoostEnabled == true) end
				if saved.cframeJumpEnabled ~= nil then cframeJumpEnabled = (saved.cframeJumpEnabled == true) end
				if saved.infJumpEnabled ~= nil then infJumpEnabled = (saved.infJumpEnabled == true) end
				if saved.bunnyHopEnabled ~= nil then bunnyHopEnabled = (saved.bunnyHopEnabled == true) end
				if saved.wallTpEnabled ~= nil then wallTpEnabled = (saved.wallTpEnabled == true) end
				if saved.anchorPlayerEnabled ~= nil then anchorPlayerEnabled = (saved.anchorPlayerEnabled == true) end
				if saved.safeFallEnabled ~= nil then safeFallEnabled = (saved.safeFallEnabled == true) end
				if saved.spinDodge ~= nil then spinDodgeEnabled = (saved.spinDodge == true) end
				if saved.antiSit ~= nil then Hub.antiSitEnabled = (saved.antiSit == true) end
				-- Combat
				if saved.aimPlayerEnabled ~= nil then aimPlayerEnabled = (saved.aimPlayerEnabled == true) end
				if saved.aimNpcEnabled ~= nil then aimNpcEnabled = (saved.aimNpcEnabled == true) end
				if saved.aimLockEnabled ~= nil then aimLockEnabled = (saved.aimLockEnabled == true) end
				if saved.silentAimEnabled ~= nil then silentAimEnabled = (saved.silentAimEnabled == true) end
				if saved.wallCheckEnabled ~= nil then wallCheckEnabled = (saved.wallCheckEnabled == true) end
				if saved.shiftLockEnabled ~= nil then shiftLockEnabled = (saved.shiftLockEnabled == true) end
				if saved.crosshairEnabled ~= nil then
					crosshairEnabled = (saved.crosshairEnabled == true)
					if crosshairGui then crosshairGui.Enabled = crosshairEnabled end
				end
				if saved.strongLock == true then Hub.strongLockEnabled = true end
				-- ESP / Visual
				if saved.espPlayerEnabled ~= nil then espPlayerEnabled = (saved.espPlayerEnabled == true) end
				if saved.espNpcEnabled ~= nil then espNpcEnabled = (saved.espNpcEnabled == true) end
				if saved.espHighlightEnabled ~= nil then espHighlightEnabled = (saved.espHighlightEnabled == true) end
				if saved.espNameEnabled ~= nil then espNameEnabled = (saved.espNameEnabled == true) end
				if saved.espHpEnabled ~= nil then espHpEnabled = (saved.espHpEnabled == true) end
				if saved.espDistEnabled ~= nil then espDistEnabled = (saved.espDistEnabled == true) end
				if saved.espBoxEnabled ~= nil then espBoxEnabled = (saved.espBoxEnabled == true) end
				if saved.espSkeletonEnabled ~= nil then espSkeletonEnabled = (saved.espSkeletonEnabled == true) end
				if saved.espLine ~= nil then Hub.espLineEnabled = (saved.espLine == true) end
				if saved.xrayEnabled == true then setXray(true) end
				if saved.fullbright == true and Hub.setFullbright then Hub.setFullbright(true) end
				if saved.noFog == true and Hub.setNoFog then Hub.setNoFog(true) end
				if saved.maxZoom == true and Hub.setZoomUnlock then Hub.setZoomUnlock(true) end
				if tonumber(saved.fovVal) then
					Hub.fovVal = math.clamp(tonumber(saved.fovVal), 30, 120)
					if camera then camera.FieldOfView = Hub.fovVal end
				end
				-- Defense
				if saved.antiAfkEnabled == true then setAntiAfk(true) end
				if saved.antiFlingEnabled == true then
					antiFlingEnabled = true
					if applyAntiFling then applyAntiFling() end
				end
				if saved.antiVoidEnabled == true then
					antiVoidEnabled = true
					if captureSpawn then captureSpawn() end
					if scanHazards then scanHazards() end
				end
				if saved.antiHitEnabled ~= nil then antiHitEnabled = (saved.antiHitEnabled == true) end
				-- Waypoints / Farm
				if saved.wpStructQuery and typeof(saved.wpStructQuery) == "string" then Hub.wpStructQuery = saved.wpStructQuery end
				if Hub.farm then
					if saved.instantPrompt ~= nil then Hub.farm.instantPromptOn = (saved.instantPrompt == true) end
					if saved.autoPrompt ~= nil then Hub.farm.autoPromptOn = (saved.autoPrompt == true) end
					if saved.promptBoost ~= nil then Hub.farm.promptBoostOn = (saved.promptBoost == true) end
					if saved.autoClickDet ~= nil then Hub.farm.autoClickDetOn = (saved.autoClickDet == true) end
					if typeof(saved.farmMoveMode) == "string" then Hub.farm.moveMode = saved.farmMoveMode end
					if typeof(saved.farmCollectFilter) == "string" then Hub.farm.collectFilter = saved.farmCollectFilter end
				end
				-- Restore saved Set Key floating shortcut pills
				if typeof(saved.pins) == "table" and Hub.spawnPinnedButton then
					local allBtns = {}
					for _, d in ipairs(mf:GetDescendants()) do
						if d:IsA("TextButton") then table.insert(allBtns, d) end
					end
					local used = {}
					for _, p in ipairs(saved.pins) do
						if typeof(p) == "table" then
							local found = nil
							for _, b in ipairs(allBtns) do
								if not used[b] then
									if p.wpIdx ~= nil and b:GetAttribute("UniPinWpIdx") == p.wpIdx then
										found = b break
									elseif p.action and p.action ~= "" and b:GetAttribute("UniPinAction") == p.action then
										found = b break
									elseif p.name and p.name ~= "" and b.Name == p.name then
										found = b break
									end
								end
							end
							if found then
								used[found] = true
								local w = Hub.spawnPinnedButton(found)
								if w and tonumber(p.x) and tonumber(p.y) then
									w.Position = UDim2.fromOffset(tonumber(p.x), tonumber(p.y))
								end
							end
						end
					end
				end
			end)
			Hub.restoringCache = false
		end

		-- Lightweight auto-save watcher: saves immediately whenever ANY toggle, setting, or Set Key pin changes
		task.spawn(function()
			local lastSnap = ""
			while not Hub.unloaded do
				task.wait(1.2)
				if Hub.autoSaveCache ~= false and not Hub.restoringCache and Hub.saveUiSelections then
					local okS, curSnap = pcall(function()
						local ex = Hub.getCacheExtras and Hub.getCacheExtras() or {}
						local pinSig = {}
						if Hub.pin and typeof(Hub.pin.items) == "table" then
							for _, it in ipairs(Hub.pin.items) do
								if it and it.wrap and it.wrap.Parent then
									table.insert(pinSig, tostring(it.btnName or "") .. "@" .. math.floor(it.wrap.Position.X.Offset) .. "," .. math.floor(it.wrap.Position.Y.Offset))
								end
							end
						end
						return Hub.HttpService:JSONEncode({
							Hub.tweenAllFeatures == true,
							Hub.wpMoveMode or "TP",
							Hub.tweenCfg and Hub.tweenCfg.mode or "Normal",
							Hub.tweenCfg and Hub.tweenCfg.speed or 80,
							Hub.fullbright == true,
							Hub.noFog == true,
							Hub.strongLockEnabled == true,
							Hub.antiSitEnabled == true,
							Hub.espLineEnabled == true,
							Hub.maxZoomUnlocked == true,
							ex,
							pinSig,
						})
					end)
					if okS and curSnap ~= lastSnap then
						lastSnap = curSnap
						Hub.saveUiSelections()
					end
				end
			end
		end)
	end
	refreshUi()
	showPanel()
end

Hub.env.UniV7_Cleanup = function()
	pcall(stopFly)
	pcall(stopSpectate)
	pcall(function() setNoclip(false) end)
	pcall(function() setXray(false) end)
	pcall(function() setAntiAfk(false) end)
	pcall(destroyAirStep)
	pcall(function() Hub.tgtSetEnabled(false) end)
	pcall(function() if Hub.farmCleanup then Hub.farmCleanup() end end)
	pcall(function() if Hub.shader then Hub.shader.cleanup() end end)
	pcall(function() Hub.setFullbright(false) Hub.setNoFog(false) Hub.setGravity(Hub.origGravity) if Hub.muteOn then Hub.setMute(false) end end)
	if universalConn then pcall(function() universalConn:Disconnect() end) universalConn = nil end
	if jumpReqConn then pcall(function() jumpReqConn:Disconnect() end) jumpReqConn = nil end
	if antiFlingConn then pcall(function() antiFlingConn:Disconnect() end) antiFlingConn = nil end
	if espRenderConn then pcall(function() espRenderConn:Disconnect() end) espRenderConn = nil end
	if combatRenderConn then pcall(function() combatRenderConn:Disconnect() end) combatRenderConn = nil end
	if animConn then pcall(function() animConn:Disconnect() end) animConn = nil end
	if stateConn then pcall(function() stateConn:Disconnect() end) stateConn = nil end
	discList(Hub.conns)
	for k in pairs(plrEspRecords) do cleanRecord(plrEspRecords, k) end
	for k in pairs(npcEspRecords) do cleanRecord(npcEspRecords, k) end
	if crosshairGui then pcall(function() crosshairGui:Destroy() end) crosshairGui = nil end
	if Hub.tracerGui then pcall(function() Hub.tracerGui:Destroy() end) Hub.tracerGui = nil end
	pcall(function() Hub.setZoomUnlock(false) end)
	local pg = getGuiParent()
	if pg then
		local old = pg:FindFirstChild("UniversalGuiV7")
		if old then pcall(function() old:Destroy() end) end
	end
end

createGui()
