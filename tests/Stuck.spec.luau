local zero = {}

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
	return {
		RootPart = {
			Parent = true,
			CFrame = name,
			Anchored = false,
			AssemblyLinearVelocity = 'moving',
			AssemblyAngularVelocity = 'spinning'
		},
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

local function setup(char)
	local events = {LocalAdded = signal(), LocalRemoved = signal()}
	local simulation = signal()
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
	local env = setmetatable({
		Vector3 = {zero = zero},
		entitylib = entities,
		runService = {PreSimulation = simulation},
		vape = {Categories = {Utility = {CreateModule = function(_, options)
			settings = options
			assert(options.Name == 'Stuck')
			return module
		end}}}
	}, {__index = getfenv()})
	local chunk = assert(loadstring(moduleSource, 'Stuck'))
	setfenv(chunk, env)
	chunk()
	return module, entities, simulation
end

local function assertFrozen(char, position)
	assert(char.RootPart.Anchored and char.RootPart.CFrame == position)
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
