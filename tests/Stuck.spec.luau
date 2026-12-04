local zero = {}

local function frame(name)
	return {Name = name, Position = name..' position'}
end

local function object(class)
	return {
		ClassName = class,
		IsA = function(self, name)
			return name == self.ClassName or name == 'BasePart' and self.ClassName == 'Part'
		end,
		Destroy = function(self)
			self.Parent = nil
			self.Destroyed = true
		end
	}
end

local function signal()
	local callbacks = {}
	return {
		Callbacks = callbacks,
		Connect = function(_, callback)
			local connection = {}
			callbacks[connection] = callback
			function connection:Disconnect()
				callbacks[self] = nil
			end
			return connection
		end,
		Fire = function(_, ...)
			for _, callback in table.clone(callbacks) do
				callback(...)
			end
		end
	}
end

local function character(name)
	local root = object('Part')
	root.Parent = true
	root.CFrame = frame(name)
	root.Anchored = false
	root.AssemblyLinearVelocity = 'moving'
	root.AssemblyAngularVelocity = 'spinning'
	local model = {
		Parts = {root},
		DescendantAdded = signal(),
		DescendantRemoving = signal(),
		GetDescendants = function(self) return self.Parts end
	}
	return {
		Character = model,
		RootPart = root,
		Humanoid = {
			Parent = true,
			AutoRotate = true,
			EvaluateStateMachine = true,
			Jump = true,
			Move = function(self, direction)
				self.MoveDirection = direction
			end
		}
	}
end

local function setup(char, mode)
	local events = {LocalAdded = signal(), LocalRemoved = signal()}
	local simulation = signal()
	local postSimulation = signal()
	local created = {}
	local entities = {isAlive = char ~= nil, character = char or {}, Events = events}
	local module = {Enabled = false, Connections = {}}
	local settings
	function module:Clean(item)
		table.insert(self.Connections, type(item) == 'function' and {Disconnect = item} or item)
	end
	function module:Toggle()
		self.Enabled = not self.Enabled
		if not self.Enabled then
			for _, connection in self.Connections do connection:Disconnect() end
			table.clear(self.Connections)
		end
		settings.Function(self.Enabled)
	end
	function module:CreateDropdown(options)
		local dropdown = {Value = options.List[1], List = options.List}
		assert(options.Name == 'Mode' and #options.List == 4)
		function dropdown:SetValue(value)
			assert(table.find(self.List, value))
			self.Value = value
			options.Function(value)
		end
		self.Mode = dropdown
		return dropdown
	end
	local env = setmetatable({
		Vector3 = {zero = zero},
		Instance = {new = function(class)
			local inst = object(class)
			table.insert(created, inst)
			return inst
		end},
		Enum = {
			PositionAlignmentMode = {OneAttachment = 'PositionOneAttachment'},
			OrientationAlignmentMode = {OneAttachment = 'OrientationOneAttachment'},
			AlignType = {AllAxes = 'AllAxes'}
		},
		entitylib = entities,
		runService = {PreSimulation = simulation, PostSimulation = postSimulation},
		vape = {Categories = {Utility = {CreateModule = function(_, options)
			settings = options
			assert(options.Name == 'Stuck')
			return module
		end}}}
	}, {__index = getfenv()})
	local chunk = assert(loadstring(moduleSource, 'Stuck'))
	setfenv(chunk, env)
	chunk()
	module.PostSimulation = postSimulation
	module.Created = created
	if mode then module.Mode:SetValue(mode) end
	return module, entities, simulation
end

local function assertFrozen(char, position)
	assert(char.RootPart.Anchored and char.RootPart.CFrame.Name == position)
	assert(char.RootPart.AssemblyLinearVelocity == zero and char.RootPart.AssemblyAngularVelocity == zero)
	assert(not char.Humanoid.EvaluateStateMachine and not char.Humanoid.AutoRotate)
	assert(not char.Humanoid.Jump and char.Humanoid.MoveDirection == zero)
end

local first = character('first position')
local module, entities, simulation = setup(first)
module:Toggle()
assertFrozen(first, 'first position')
first.RootPart.CFrame = 'external movement'
first.RootPart.Anchored = false
first.RootPart.AssemblyLinearVelocity = 'impulse'
first.RootPart.AssemblyAngularVelocity = 'spin'
first.Humanoid.EvaluateStateMachine = true
first.Humanoid.AutoRotate = true
first.Humanoid.Jump = true
simulation:Fire()
assertFrozen(first, 'first position')
print('PASS enabling and simulation updates hold position and stop motion')

-- Duplicate spawn notifications must not overwrite the saved original state.
entities.Events.LocalAdded:Fire(first)
module:Toggle()
assert(not first.RootPart.Anchored)
assert(first.Humanoid.AutoRotate and first.Humanoid.EvaluateStateMachine)
assert(first.RootPart.AssemblyLinearVelocity == zero)
assert(next(simulation.Callbacks) == nil and next(entities.Events.LocalAdded.Callbacks) == nil)
print('PASS disable restores state and removes connections after duplicate notifications')

first.RootPart.Anchored = true
first.Humanoid.AutoRotate = false
first.Humanoid.EvaluateStateMachine = false
module:Toggle()
module:Toggle()
assert(first.RootPart.Anchored and not first.Humanoid.AutoRotate and not first.Humanoid.EvaluateStateMachine)
print('PASS pre-existing anchored and disabled states are preserved')

first = character('old spawn')
module, entities, simulation = setup(first)
module:Toggle()
local queuedAdded = select(2, next(entities.Events.LocalAdded.Callbacks))
local second = character('new spawn')
entities.character = second
entities.Events.LocalAdded:Fire(second)
assert(not first.RootPart.Anchored and first.Humanoid.EvaluateStateMachine)
assertFrozen(second, 'new spawn')
entities.Events.LocalRemoved:Fire(first)
entities.Events.LocalAdded:Fire(first)
assertFrozen(second, 'new spawn')
module:Toggle()
queuedAdded(second)
assert(not second.RootPart.Anchored and second.Humanoid.EvaluateStateMachine)
print('PASS respawn restores old character and ignores stale queued events')

module, entities, simulation = setup()
module:Toggle()
simulation:Fire()
local late = character('late spawn')
entities.character, entities.isAlive = late, true
simulation:Fire()
assertFrozen(late, 'late spawn')
entities.isAlive = false
simulation:Fire()
assert(not late.RootPart.Anchored and late.Humanoid.EvaluateStateMachine)
module:Toggle()
print('PASS enabling before spawn and removal without a spawn event are safe')

first = character('removed spawn')
module, entities, simulation = setup(first)
module:Toggle()
entities.isAlive = false
entities.Events.LocalRemoved:Fire(first)
assert(not first.RootPart.Anchored and first.Humanoid.EvaluateStateMachine)
module:Toggle()
print('PASS LocalRemoved restores the departing character')

first = character('original root')
module, entities, simulation = setup(first)
module:Toggle()
local oldroot = first.RootPart
first.RootPart = character('replacement root').RootPart
simulation:Fire()
assert(not oldroot.Anchored)
assertFrozen(first, 'replacement root')
module:Toggle()
assert(first.Humanoid.AutoRotate and first.Humanoid.EvaluateStateMachine)
print('PASS root replacement retains the original Humanoid settings')

first = character('destroyed spawn')
module, entities, simulation = setup(first)
module:Toggle()
first.RootPart.Parent, first.Humanoid.Parent = nil, nil
simulation:Fire()
module:Toggle()
print('PASS destroyed instances can be cleaned up safely')

first = character('unload spawn')
module, entities, simulation = setup(first)
module:Toggle()
-- Uninject uses the same connection cleanup before clearing the module table.
for _, connection in module.Connections do connection:Disconnect() end
table.clear(module)
assert(not first.RootPart.Anchored and first.Humanoid.EvaluateStateMachine)
assert(next(simulation.Callbacks) == nil and next(entities.Events.LocalRemoved.Callbacks) == nil)
print('PASS unload cleanup restores the character without waiting for callbacks')

local modes = {'Anchored', 'AllParts', 'CFrame', 'Constraints'}

local function liveObjects(module)
	local result = {}
	for _, inst in module.Created do
		if not inst.Destroyed then table.insert(result, inst) end
	end
	return result
end

for _, mode in modes do
	local char = character('mode target')
	local mod, ent, before = setup(char, mode)
	local target = char.RootPart.CFrame
	mod:Toggle()
	assert(not char.Humanoid.EvaluateStateMachine)
	assert(char.RootPart.Anchored == (mode == 'Anchored' or mode == 'AllParts'))
	local disturbed = frame('external disturbance')
	char.RootPart.CFrame = disturbed
	before:Fire()
	mod.PostSimulation:Fire()
	if mode == 'Constraints' then
		local objects = liveObjects(mod)
		assert(#objects == 3)
		local attachment, position, orientation = objects[1], objects[2], objects[3]
		assert(attachment.ClassName == 'Attachment' and attachment.Parent == char.RootPart)
		assert(position.Mode == 'PositionOneAttachment' and position.Attachment0 == attachment)
		assert(position.Position == target.Position and position.ApplyAtCenterOfMass and position.RigidityEnabled)
		assert(orientation.Mode == 'OrientationOneAttachment' and orientation.Attachment0 == attachment)
		assert(orientation.CFrame == target and orientation.AlignType == 'AllAxes' and orientation.RigidityEnabled)
		assert(char.RootPart.CFrame == disturbed, 'Constraints must use the solver, not a CFrame overwrite')
	else
		assert(char.RootPart.CFrame == target)
		char.RootPart.CFrame = disturbed
		mod.PostSimulation:Fire()
		assert(char.RootPart.CFrame == target, 'Must also hold after the physics step')
	end
	mod:Toggle()
	assert(not char.RootPart.Anchored and char.Humanoid.AutoRotate and char.Humanoid.EvaluateStateMachine)
	assert(#liveObjects(mod) == 0 and next(before.Callbacks) == nil and next(mod.PostSimulation.Callbacks) == nil)
	assert(next(char.Character.DescendantAdded.Callbacks) == nil)
	assert(next(char.Character.DescendantRemoving.Callbacks) == nil)
	print('PASS '..mode..' behavior and cleanup')
end

for _, from in modes do
	for _, to in modes do
		local char = character('switch target')
		local mod, ent, before = setup(char, from)
		local target = char.RootPart.CFrame
		mod:Toggle()
		local oldObjects = liveObjects(mod)
		char.RootPart.CFrame = frame('drift before switch')
		mod.Mode:SetValue(to)
		assert(mod.Enabled and #mod.Connections == 5)
		assert(char.RootPart.CFrame == target, 'Switching must preserve the original freeze position')
		assert(char.RootPart.Anchored == (to == 'Anchored' or to == 'AllParts'))
		for _, inst in oldObjects do assert(inst.Destroyed) end
		assert(#liveObjects(mod) == (to == 'Constraints' and 3 or 0))
		mod:Toggle()
		assert(not char.RootPart.Anchored and char.Humanoid.AutoRotate and char.Humanoid.EvaluateStateMachine)
		assert(#liveObjects(mod) == 0 and next(char.Character.DescendantAdded.Callbacks) == nil)
	end
end
print('PASS all 16 live mode transitions preserve position and original state without leaks')

local all = character('all parts target')
local limb = character('detached limb').RootPart
local preanchored = character('anchored limb').RootPart
preanchored.Anchored = true
table.insert(all.Character.Parts, limb)
table.insert(all.Character.Parts, preanchored)
module, entities, simulation = setup(all, 'AllParts')
module:Toggle()
assert(limb.Anchored and preanchored.Anchored)
local accessory = character('late accessory').RootPart
all.Character.DescendantAdded:Fire(accessory)
assert(accessory.Anchored)
limb.CFrame = frame('limb moved')
module.PostSimulation:Fire()
assert(limb.CFrame.Name == 'detached limb')
all.Character.DescendantRemoving:Fire(accessory)
assert(not accessory.Anchored)
simulation:Fire()
assert(not accessory.Anchored, 'Dropped parts must no longer be held')
local latePartCallback = select(2, next(all.Character.DescendantAdded.Callbacks))
module.Mode:SetValue('CFrame')
latePartCallback(accessory)
assert(not limb.Anchored and preanchored.Anchored and not accessory.Anchored)
assert(next(all.Character.DescendantAdded.Callbacks) == nil)
module:Toggle()
print('PASS AllParts tracks new parts, releases removed parts and preserves per-part state')

for _, mode in modes do
	local oldchar = character('previous spawn')
	local mod, ent, before = setup(oldchar, mode)
	mod:Toggle()
	local oldObjects = liveObjects(mod)
	local newchar = character('respawn target')
	ent.character = newchar
	ent.Events.LocalAdded:Fire(newchar)
	assert(not oldchar.RootPart.Anchored and oldchar.Humanoid.EvaluateStateMachine)
	assert(newchar.RootPart.Anchored == (mode == 'Anchored' or mode == 'AllParts'))
	assert(not newchar.Humanoid.EvaluateStateMachine)
	for _, inst in oldObjects do assert(inst.Destroyed) end
	ent.Events.LocalRemoved:Fire(oldchar)
	assert(not newchar.Humanoid.EvaluateStateMachine)
	local after = mod.PostSimulation
	local objects = liveObjects(mod)
	for _, connection in mod.Connections do connection:Disconnect() end
	table.clear(mod)
	assert(not newchar.RootPart.Anchored and newchar.Humanoid.EvaluateStateMachine)
	for _, inst in objects do assert(inst.Destroyed) end
	assert(next(before.Callbacks) == nil and next(after.Callbacks) == nil)
	assert(next(newchar.Character.DescendantAdded.Callbacks) == nil)
	print('PASS '..mode..' respawn and unload restore state and remove mode resources')
end
