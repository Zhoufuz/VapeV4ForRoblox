local Timer
local Value
local snapshot
local flagsSet = false

local function getRoot()
	local root = entitylib.isAlive and entitylib.character.RootPart
	return root and root.Parent and not root.Anchored and root or nil
end

local function clearSnapshot()
	snapshot = nil
end

Timer = vape.Categories.Blatant:CreateModule({
	Name = 'Timer',
	Function = function(callback)
		if callback ~= Timer.Enabled then return end
		if callback then
			Timer:Clean(clearSnapshot)
			Timer:Clean(entitylib.Events.LocalAdded:Connect(clearSnapshot))
			Timer:Clean(entitylib.Events.LocalRemoved:Connect(clearSnapshot))
			Timer:Clean(runService.PreSimulation:Connect(function(dt)
				clearSnapshot()
				if not Timer.Enabled or Value.Value >= 1 or dt <= 0 or dt ~= dt or dt == math.huge then return end
				local root = getRoot()
				if not root then return end
				snapshot = {
					RootPart = root,
					CFrame = root.CFrame,
					LinearVelocity = root.AssemblyLinearVelocity,
					AngularVelocity = root.AssemblyAngularVelocity,
					DeltaTime = dt,
					Rate = Value.Value
				}
			end))

			Timer:Clean(runService.PostSimulation:Connect(function()
				local state = snapshot
				clearSnapshot()
				if not state or not Timer.Enabled or Value.Value ~= state.Rate then return end
				local root = getRoot()
				if root ~= state.RootPart then return end
				local velocity = root.AssemblyLinearVelocity
				local distance = (root.Position - state.CFrame.Position).Magnitude
				local expected = (state.LinearVelocity.Magnitude + velocity.Magnitude) * state.DeltaTime
				-- Leave teleports and large position corrections intact.
				if distance > math.max(5, expected * 2) then return end
				root.CFrame = state.CFrame:Lerp(root.CFrame, state.Rate)
				root.AssemblyLinearVelocity = state.LinearVelocity:Lerp(velocity, state.Rate)
				root.AssemblyAngularVelocity = state.AngularVelocity:Lerp(root.AssemblyAngularVelocity, state.Rate)
			end))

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
			clearSnapshot()
		end
	end,
	Tooltip = 'Scales local character movement. Below 1 slows movement, 1 is normal, and above 1 adds physics steps.'
})
Value = Timer:CreateSlider({
	Name = 'Value',
	Min = 0.1,
	Max = 3,
	Default = 1,
	Decimal = 10,
	Suffix = 'x',
	Function = function(val)
		clearSnapshot()
		local clamped = math.clamp(val, 0.1, 3)
		if Value and val ~= clamped then
			Value:SetValue(clamped)
		end
	end
})
