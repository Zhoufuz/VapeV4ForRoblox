local vector
local vectorMethods = {}
function vectorMethods:Lerp(other, alpha)
	assert(alpha > 0 and alpha < 1)
	return vector(self.X + (other.X - self.X) * alpha, self.Y + (other.Y - self.Y) * alpha)
end
vector = function(x, y)
	return setmetatable({X = x, Y = y or 0}, {
		__index = function(self, key)
			if key == 'Magnitude' then return math.sqrt(self.X * self.X + self.Y * self.Y) end
			return vectorMethods[key]
		end,
		__sub = function(a, b) return vector(a.X - b.X, a.Y - b.Y) end
	})
end

local frame
frame = function(x, y, angle)
	return {
		Position = vector(x, y), Angle = angle or 0,
		Lerp = function(self, other, alpha)
			local pos = self.Position:Lerp(other.Position, alpha)
			return frame(pos.X, pos.Y, self.Angle + (other.Angle - self.Angle) * alpha)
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
			function connection:Disconnect() callbacks[self] = nil end
			return connection
		end,
		Fire = function(_, ...)
			for _, callback in table.clone(callbacks) do callback(...) end
		end
	}
end

local function newRoot()
	return setmetatable({
		Parent = true, Anchored = false, CFrame = frame(0),
		AssemblyLinearVelocity = vector(16), AssemblyAngularVelocity = vector(0)
	}, {__index = function(self, key)
		if key == 'Position' then return self.CFrame.Position end
	end})
end

local function setup(rate)
	local root = newRoot()
	local stats = {Steps = {}, Flags = 0, Pauses = 0, Resumes = 0, Notifications = 0}
	local run = {PreSimulation = signal(), PostSimulation = signal(), RenderStepped = signal()}
	function run:Pause()
		if stats.PauseError then error('pause unavailable') end
		stats.Pauses += 1
		stats.Paused = true
	end
	function run:Run() stats.Resumes += 1; stats.Paused = false end
	local entities = {isAlive = true, character = {RootPart = root}, Events = {LocalAdded = signal(), LocalRemoved = signal()}}
	local module, settings = {Enabled = false, Connections = {}}, nil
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
	function module:CreateSlider(options)
		assert(options.Min == 0.1 and options.Max == 3 and options.Default == 1 and options.Decimal == 10)
		local slider = {Value = options.Default}
		function slider:SetValue(value) self.Value = value; options.Function(value) end
		self.Value = slider
		return slider
	end
	local env = setmetatable({
		entitylib = entities, runService = run,
		setfflag = function()
			stats.Flags += 1
			if stats.FlagError then error('flag unavailable') end
		end,
		notif = function() stats.Notifications += 1 end,
		workspace = {StepPhysics = function(_, dt, parts)
			assert(dt > 0 and dt < math.huge and #parts == 1 and parts[1] == entities.character.RootPart)
			assert(stats.Paused)
			table.insert(stats.Steps, dt)
			if stats.StepError then error('step unavailable') end
		end},
		vape = {Categories = {Blatant = {CreateModule = function(_, options)
			assert(options.Name == 'Timer')
			settings = options
			return module
		end}}}
	}, {__index = getfenv()})
	local chunk = assert(loadstring(moduleSource, 'Timer'))
	setfenv(chunk, env)
	chunk()
	if rate then module.Value:SetValue(rate) end
	return module, root, run, stats, entities
end

local function close(actual, expected)
	assert(math.abs(actual - expected) < 0.000001, tostring(actual)..' ~= '..tostring(expected))
end

for _, rate in {0.1, 0.5, 0.9, 1} do
	local module, root, run, stats = setup(rate)
	module:Toggle()
	for _ = 1, 60 do
		run.PreSimulation:Fire(1 / 60)
		root.CFrame = frame(root.Position.X + 16 / 60)
		run.PostSimulation:Fire(1 / 60)
		run.RenderStepped:Fire(1 / 60)
	end
	close(root.Position.X, 16 * rate)
	assert(#stats.Steps == 0 and stats.Pauses == 0 and stats.Flags == 0)
	print('PASS '..rate..'x scales one second of movement without manual physics stepping')
end

local module, root, run, stats, entities = setup(0.5)
module:Toggle()
run.PreSimulation:Fire(0.1)
root.CFrame = frame(1, -1, 0.4)
root.AssemblyLinearVelocity = vector(16, -10)
root.AssemblyAngularVelocity = vector(4)
run.PostSimulation:Fire()
close(root.Position.X, 0.5)
close(root.Position.Y, -0.5)
close(root.CFrame.Angle, 0.2)
close(root.AssemblyLinearVelocity.Y, -5)
close(root.AssemblyAngularVelocity.X, 2)
print('PASS slow motion scales position, rotation and velocity changes')

for _, rate in {1.5, 2, 3} do
	module, root, run, stats = setup(rate)
	stats.FlagError = true
	module:Toggle()
	run.RenderStepped:Fire(0.05)
	close(stats.Steps[1], 0.05 * (rate - 1))
	assert(stats.Pauses == 1 and stats.Resumes == 1 and not stats.Paused and module.Enabled)
end
print('PASS existing acceleration uses positive extra steps and always resumes')

module, root, run, stats = setup(0.5)
module:Toggle()
run.PreSimulation:Fire(0.1)
root.CFrame = frame(1)
module.Value:SetValue(1)
run.PostSimulation:Fire()
close(root.Position.X, 1)
module.Value:SetValue(0.5)
run.PreSimulation:Fire(0.1)
root.CFrame = frame(2)
module:Toggle()
run.PostSimulation:Fire()
close(root.Position.X, 2)
assert(next(run.PreSimulation.Callbacks) == nil and next(run.PostSimulation.Callbacks) == nil and next(run.RenderStepped.Callbacks) == nil)
module.Value:SetValue(-4)
close(module.Value.Value, 0.1)
module.Value:SetValue(9)
close(module.Value.Value, 3)
print('PASS normal speed, disable and typed-value bounds clear pending slowdown')

module, root, run, stats, entities = setup(0.5)
module:Toggle()
run.PreSimulation:Fire(0.1)
root.CFrame = frame(1000)
run.PostSimulation:Fire()
close(root.Position.X, 1000)
run.PreSimulation:Fire(0.1)
local replacement = newRoot()
replacement.CFrame = frame(200)
entities.character.RootPart = replacement
run.PostSimulation:Fire()
close(replacement.Position.X, 200)
run.PreSimulation:Fire(0.1)
entities.Events.LocalRemoved:Fire()
replacement.CFrame = frame(201)
run.PostSimulation:Fire()
close(replacement.Position.X, 201)
print('PASS teleports, root replacement and respawn do not use stale positions')

for _, rate in {0.5, 2} do
	module, root, run, stats, entities = setup(rate)
	module:Toggle()
	root.Anchored = true
	run.PreSimulation:Fire(0.1)
	root.CFrame = frame(1)
	run.PostSimulation:Fire()
	run.RenderStepped:Fire(0.1)
	close(root.Position.X, 1)
	assert(#stats.Steps == 0 and root.Anchored)
	root.Anchored = false
	entities.isAlive = false
	run.PreSimulation:Fire(0.1)
	run.PostSimulation:Fire()
	run.RenderStepped:Fire(0.1)
	assert(#stats.Steps == 0)
end
print('PASS anchored or absent characters are left untouched')

module, root, run, stats = setup(2)
module:Toggle()
stats.StepError = true
run.RenderStepped:Fire(0.1)
assert(not module.Enabled and not stats.Paused and stats.Resumes == 1 and stats.Notifications == 1)
assert(next(run.RenderStepped.Callbacks) == nil)
print('PASS a failed acceleration step resumes simulation and disables the module')

module, root, run, stats = setup(2)
module:Toggle()
stats.PauseError = true
run.RenderStepped:Fire(0.1)
assert(not module.Enabled and stats.Resumes == 0 and #stats.Steps == 0 and stats.Notifications == 1)
print('PASS unavailable pause support reports failure without stepping')

module, root, run, stats = setup(0.5)
module:Toggle()
run.PreSimulation:Fire(0.1)
root.CFrame = frame(1)
for _, connection in module.Connections do connection:Disconnect() end
table.clear(module)
run.PostSimulation:Fire()
close(root.Position.X, 1)
assert(next(run.RenderStepped.Callbacks) == nil)
print('PASS unload removes all pending effects')
