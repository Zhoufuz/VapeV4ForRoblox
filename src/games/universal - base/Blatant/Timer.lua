local Timer
local Value
local slowed
local flagsSet = false

local function getRoot()
	local root = entitylib.isAlive and entitylib.character.RootPart
	return root and root.Parent and not root.Anchored and root or nil
end

local function restoreCharacter()
	local state = slowed
	slowed = nil
	if not state then return end
	state.Force:Destroy()
	state.Attachment:Destroy()
	local root, hum = state.RootPart, state.Humanoid
	if hum.Parent then
		for property, saved in state.Properties do
			-- Keep changes made by the game or another module.
			if hum[property] == saved.Applied then hum[property] = saved.Original end
		end
	end
	if root.Parent and not root.Anchored and hum.Parent and hum.Health > 0 and hum.EvaluateStateMachine and not hum.SeatPart then
		root.AssemblyLinearVelocity /= state.Rate
	end
end

local function scaleProperty(state, property, multiplier)
	local hum = state.Humanoid
	local current = hum[property]
	local saved = state.Properties[property]
	if not saved then
		saved = {Original = current}
		state.Properties[property] = saved
	elseif current ~= saved.Applied then
		saved.Original = current
	end
	hum[property] = saved.Original * multiplier
	-- Roblox stores these properties as floats; compare against its rounded value.
	saved.Applied = hum[property]
end

local function slowCharacter()
	local root = getRoot()
	local hum = root and entitylib.character.Humanoid
	local rate = Value.Value
	if not Timer.Enabled or rate >= 1 or not hum or not hum.Parent or hum.Health <= 0
		or not hum.EvaluateStateMachine or hum.SeatPart or root.AssemblyMass == math.huge then
		restoreCharacter()
		return
	end
	if slowed and (slowed.RootPart ~= root or slowed.Humanoid ~= hum) then restoreCharacter() end
	if not slowed then
		local attachment = Instance.new('Attachment')
		attachment.Name = 'VapeTimerAttachment'
		attachment.Parent = root
		local force = Instance.new('VectorForce')
		force.Name = 'VapeTimerGravity'
		force.Attachment0 = attachment
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.ApplyAtCenterOfMass = true
		force.Parent = root
		slowed = {RootPart = root, Humanoid = hum, Attachment = attachment, Force = force, Rate = 1, Properties = {}}
	end
	local state = slowed
	-- Change the time scale once, never damp the jump impulse every frame.
	if rate ~= state.Rate then
		root.AssemblyLinearVelocity *= rate / state.Rate
		state.Rate = rate
	end
	scaleProperty(state, 'WalkSpeed', rate)
	scaleProperty(state, 'JumpPower', rate)
	scaleProperty(state, 'JumpHeight', rate * rate)
	-- v' = r*v and g' = r^2*g keep the ballistic height while stretching time.
	-- Apply only to the character; workspace.Gravity and other assemblies stay intact.
	state.Force.Force = Vector3.new(0, root.AssemblyMass * workspace.Gravity * (1 - rate * rate), 0)
	local movement = hum:GetState()
	state.Force.Enabled = hum.FloorMaterial == Enum.Material.Air or hum.Jump
		or movement == Enum.HumanoidStateType.Jumping or movement == Enum.HumanoidStateType.Freefall
end

Timer = vape.Categories.Blatant:CreateModule({
	Name = 'Timer',
	Function = function(callback)
		if callback ~= Timer.Enabled then return end
		if callback then
			Timer:Clean(restoreCharacter)
			Timer:Clean(entitylib.Events.LocalAdded:Connect(restoreCharacter))
			Timer:Clean(entitylib.Events.LocalRemoved:Connect(restoreCharacter))
			Timer:Clean(runService.PreSimulation:Connect(slowCharacter))
			Timer:Clean(runService.PostSimulation:Connect(function()
				local state = slowed
				if not state or not Timer.Enabled or getRoot() ~= state.RootPart then return end
				local hum, root = state.Humanoid, state.RootPart
				if hum:GetState() ~= Enum.HumanoidStateType.Jumping then return end
				-- Ground support can add lift on takeoff when gravity is compensated.
				-- Limit only that native takeoff phase, never blend away the jump impulse.
				local speed = hum.UseJumpPower and hum.JumpPower or math.sqrt(2 * workspace.Gravity * hum.JumpHeight)
				local velocity = root.AssemblyLinearVelocity
				if velocity.Y > speed then
					root.AssemblyLinearVelocity = Vector3.new(velocity.X, speed, velocity.Z)
				end
			end))
			slowCharacter()

			Timer:Clean(runService.RenderStepped:Connect(function(dt)
				if not Timer.Enabled or Value.Value <= 1 or dt <= 0 or dt ~= dt or dt == math.huge then return end
				local root = getRoot()
				if not root then return end
				local paused = false
				local suc, err = pcall(function()
					if not flagsSet then
						if setfflag then
							pcall(setfflag, 'SimEnableStepPhysics', 'True')
							pcall(setfflag, 'SimEnableStepPhysicsSelective', 'True')
						end
						flagsSet = true
					end
					runService:Pause()
					paused = true
					workspace:StepPhysics(dt * (Value.Value - 1), {root})
				end)
				if paused then
					local resumed, resumeError = pcall(function() runService:Run() end)
					if not resumed then suc, err = false, resumeError end
				end
				if not suc and Timer.Enabled then
					Timer:Toggle()
					notif('Timer', 'Unable to step character physics: '..tostring(err), 5, 'warning')
				end
			end))
		else
			restoreCharacter()
		end
	end,
	Tooltip = 'Below 1 slows local walking, jumping and falling with character gravity compensation. 1 is normal; above 1 adds physics steps.'
})
Value = Timer:CreateSlider({
	Name = 'Value',
	Min = 0.1,
	Max = 3,
	Default = 1,
	Decimal = 10,
	Suffix = 'x',
	Function = function(val)
		local clamped = val == val and math.clamp(val, 0.1, 3) or 1
		if Value and val ~= clamped then
			Value:SetValue(clamped)
			return
		end
		if Value and Timer.Enabled then slowCharacter() end
	end
})
