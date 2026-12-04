local Stuck
local frozen

local function restoreCharacter()
	local state = frozen
	frozen = nil
	if not state then return end

	if state.Humanoid.Parent then
		state.Humanoid.AutoRotate = state.AutoRotate
		state.Humanoid.EvaluateStateMachine = state.EvaluateStateMachine
	end
	if state.RootPart.Parent then
		state.RootPart.AssemblyLinearVelocity = Vector3.zero
		state.RootPart.AssemblyAngularVelocity = Vector3.zero
		state.RootPart.Anchored = state.Anchored
	end
end

local function holdCharacter()
	local state = frozen
	if not state then return end
	if not state.RootPart.Parent or not state.Humanoid.Parent then
		restoreCharacter()
		return
	end

	state.Humanoid.EvaluateStateMachine = false
	state.Humanoid.AutoRotate = false
	state.Humanoid.Jump = false
	state.Humanoid:Move(Vector3.zero)
	state.RootPart.Anchored = true
	state.RootPart.CFrame = state.CFrame
	state.RootPart.AssemblyLinearVelocity = Vector3.zero
	state.RootPart.AssemblyAngularVelocity = Vector3.zero
end

local function freezeCharacter(char)
	if not Stuck.Enabled or not entitylib.isAlive or char ~= entitylib.character then return end
	if frozen and frozen.RootPart == char.RootPart and frozen.Humanoid == char.Humanoid then return end
	restoreCharacter()
	local root, hum = char.RootPart, char.Humanoid
	if not root or not hum or not root.Parent or not hum.Parent then return end

	frozen = {
		RootPart = root,
		Humanoid = hum,
		CFrame = root.CFrame,
		Anchored = root.Anchored,
		AutoRotate = hum.AutoRotate,
		EvaluateStateMachine = hum.EvaluateStateMachine
	}
	holdCharacter()
end

Stuck = vape.Categories.Utility:CreateModule({
	Name = 'Stuck',
	Function = function(callback)
		if callback ~= Stuck.Enabled then return end
		if callback then
			Stuck:Clean(restoreCharacter)
			Stuck:Clean(entitylib.Events.LocalAdded:Connect(freezeCharacter))
			Stuck:Clean(entitylib.Events.LocalRemoved:Connect(function(char)
				if frozen and frozen.RootPart == char.RootPart then
					restoreCharacter()
				end
			end))
			Stuck:Clean(runService.PreSimulation:Connect(function()
				if not Stuck.Enabled then return end
				if not entitylib.isAlive then
					restoreCharacter()
					return
				end
				freezeCharacter(entitylib.character)
				holdCharacter()
			end))
			if entitylib.isAlive then
				freezeCharacter(entitylib.character)
			end
		else
			restoreCharacter()
		end
	end,
	Tooltip = 'Freezes your character in place and pauses local character physics until disabled.'
})
