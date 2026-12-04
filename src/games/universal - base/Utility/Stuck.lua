local Stuck
local Mode = {Value = 'Anchored'}
local frozen

local function restorePart(part, saved)
	if part.Parent then
		part.AssemblyLinearVelocity = Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
		part.Anchored = saved.Anchored
	end
end

local function restoreCharacter()
	local state = frozen
	frozen = nil
	if not state then return end

	for _, connection in state.Connections do
		connection:Disconnect()
	end
	for _, object in state.Objects do
		object:Destroy()
	end
	for part, saved in state.Parts do
		restorePart(part, saved)
	end
	if state.Humanoid.Parent then
		state.Humanoid.AutoRotate = state.AutoRotate
		state.Humanoid.EvaluateStateMachine = state.EvaluateStateMachine
	end
	restorePart(state.RootPart, state)
end

local function holdPart(part, cf)
	part.Anchored = true
	part.CFrame = cf
	part.AssemblyLinearVelocity = Vector3.zero
	part.AssemblyAngularVelocity = Vector3.zero
end

local function trackPart(state, part)
	if frozen ~= state or not Stuck.Enabled or not part:IsA('BasePart') or state.Parts[part] then return end
	state.Parts[part] = {Anchored = part.Anchored, CFrame = part.CFrame}
	holdPart(part, part.CFrame)
end

local function createConstraints(state)
	local attachment = Instance.new('Attachment')
	table.insert(state.Objects, attachment)
	attachment.Name = 'VapeStuckAttachment'
	attachment.Parent = state.RootPart

	local position = Instance.new('AlignPosition')
	table.insert(state.Objects, position)
	position.Name = 'VapeStuckPosition'
	position.Mode = Enum.PositionAlignmentMode.OneAttachment
	position.Attachment0 = attachment
	position.Position = state.CFrame.Position
	position.ApplyAtCenterOfMass = true
	position.RigidityEnabled = true
	position.Parent = state.RootPart

	local orientation = Instance.new('AlignOrientation')
	table.insert(state.Objects, orientation)
	orientation.Name = 'VapeStuckOrientation'
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.AlignType = Enum.AlignType.AllAxes
	orientation.Attachment0 = attachment
	orientation.CFrame = state.CFrame
	orientation.RigidityEnabled = true
	orientation.Parent = state.RootPart
end

local function trackCharacter(state, char)
	if char.Character then
		table.insert(state.Connections, char.Character.DescendantAdded:Connect(function(part)
			trackPart(state, part)
		end))
		table.insert(state.Connections, char.Character.DescendantRemoving:Connect(function(part)
			local saved = state.Parts[part]
			if saved and frozen == state then
				state.Parts[part] = nil
				restorePart(part, saved)
			end
		end))
		for _, part in char.Character:GetDescendants() do
			trackPart(state, part)
		end
	end
	trackPart(state, state.RootPart)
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
	if state.Mode == 'AllParts' then
		for part, saved in state.Parts do
			if part.Parent then
				holdPart(part, saved.CFrame)
			end
		end
	elseif state.Mode == 'Anchored' then
		holdPart(state.RootPart, state.CFrame)
	elseif state.Mode == 'CFrame' then
		state.RootPart.Anchored = state.Anchored
		state.RootPart.CFrame = state.CFrame
		state.RootPart.AssemblyLinearVelocity = Vector3.zero
		state.RootPart.AssemblyAngularVelocity = Vector3.zero
	end
end

local function freezeCharacter(char, cf)
	if not Stuck.Enabled or not entitylib.isAlive or char ~= entitylib.character then return end
	if frozen and frozen.RootPart == char.RootPart and frozen.Humanoid == char.Humanoid and frozen.Mode == Mode.Value then return end
	restoreCharacter()
	local root, hum = char.RootPart, char.Humanoid
	if not root or not hum or not root.Parent or not hum.Parent then return end

	frozen = {
		Mode = Mode.Value,
		RootPart = root,
		Humanoid = hum,
		CFrame = cf or root.CFrame,
		Anchored = root.Anchored,
		AutoRotate = hum.AutoRotate,
		EvaluateStateMachine = hum.EvaluateStateMachine,
		Parts = {},
		Connections = {},
		Objects = {}
	}
	root.CFrame = frozen.CFrame
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	if frozen.Mode == 'AllParts' then
		trackCharacter(frozen, char)
	elseif frozen.Mode == 'Constraints' then
		createConstraints(frozen)
	end
	holdCharacter()
end

local function step()
	if not Stuck.Enabled then return end
	if not entitylib.isAlive then
		restoreCharacter()
		return
	end
	freezeCharacter(entitylib.character)
	holdCharacter()
end

Stuck = vape.Categories.Utility:CreateModule({
	Name = 'Stuck',
	Function = function(callback)
		if callback ~= Stuck.Enabled then return end
		if callback then
			Stuck:Clean(restoreCharacter)
			Stuck:Clean(entitylib.Events.LocalAdded:Connect(function(char)
				freezeCharacter(char)
			end))
			Stuck:Clean(entitylib.Events.LocalRemoved:Connect(function(char)
				if frozen and frozen.RootPart == char.RootPart then
					restoreCharacter()
				end
			end))
			Stuck:Clean(runService.PreSimulation:Connect(step))
			Stuck:Clean(runService.PostSimulation:Connect(step))
			if entitylib.isAlive then
				freezeCharacter(entitylib.character)
			end
		else
			restoreCharacter()
		end
	end,
	ExtraText = function()
		return Mode.Value
	end,
	Tooltip = 'Holds your character in place using the selected method.'
})
Mode = Stuck:CreateDropdown({
	Name = 'Mode',
	List = {'Anchored', 'AllParts', 'CFrame', 'Constraints'},
	Function = function()
		if Stuck.Enabled then
			local cf = frozen and frozen.RootPart == entitylib.character.RootPart and frozen.CFrame
			restoreCharacter()
			if entitylib.isAlive then
				freezeCharacter(entitylib.character, cf)
			end
		end
	end,
	Tooltip = 'Anchored - Anchors the root assembly, stopping its physics\nAllParts - Anchors every character part, including added accessories\nCFrame - Restores position and rotation before and after physics; simulation still runs\nConstraints - Uses alignment forces to hold position and rotation; simulation still runs'
})
