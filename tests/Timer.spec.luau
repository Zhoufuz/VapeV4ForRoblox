-- Lifecycle/formula checks; real Humanoid regression is Timer.studio.client.luau.
local vector
vector = function(x, y, z)
	return setmetatable({X = x, Y = y or 0, Z = z or 0}, {
		__mul = function(a, b) return vector(a.X * b, a.Y * b, a.Z * b) end,
		__div = function(a, b) return vector(a.X / b, a.Y / b, a.Z / b) end
	})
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
	return {Parent = true, Anchored = false, AssemblyMass = 10, CFrame = 'unchanged', AssemblyLinearVelocity = vector(16), AssemblyAngularVelocity = vector(0)}
end
local function humanoid()
	local properties = {Parent = true, Health = 100, EvaluateStateMachine = true, WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2, UseJumpPower = true, FloorMaterial = 'Air', State = 'Freefall'}
	local floats = {WalkSpeed = true, JumpPower = true, JumpHeight = true}
	local bytes = buffer.create(4)
	return setmetatable({GetState = function() return properties.State end}, {
		__index = properties,
		__newindex = function(_, key, value)
			if floats[key] then buffer.writef32(bytes, 0, value); value = buffer.readf32(bytes, 0) end
			properties[key] = value
		end
	})
end
local function setup(rate)
	local root, hum = newRoot(), humanoid()
	local stats = {Steps = {}, Objects = {}, Flags = 0, Pauses = 0, Resumes = 0, Notifications = 0}
	local run = {PreSimulation = signal(), PostSimulation = signal(), RenderStepped = signal()}
	function run:Pause()
		if stats.PauseError then error('pause unavailable') end
		stats.Pauses += 1; stats.Paused = true
	end
	function run:Run() stats.Resumes += 1; stats.Paused = false end
	local entities = {isAlive = true, character = {RootPart = root, Humanoid = hum}, Events = {LocalAdded = signal(), LocalRemoved = signal()}}
	local module, settings = {Enabled = false, Connections = {}}, nil
	function module:Clean(item)
		table.insert(self.Connections, type(item) == 'function' and {Disconnect = item} or item)
	end
	function module:Toggle()
		self.Enabled = not self.Enabled
		if not self.Enabled then
			for _, item in self.Connections do item:Disconnect() end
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
	local world = {Gravity = 196.2, StepPhysics = function(_, dt, parts)
		assert(dt > 0 and dt < math.huge and #parts == 1 and parts[1] == entities.character.RootPart and stats.Paused)
		table.insert(stats.Steps, dt)
		if stats.StepError then error('step unavailable') end
	end}
	local env = setmetatable({
		entitylib = entities, runService = run, workspace = world,
		Vector3 = {new = vector},
		Enum = {ActuatorRelativeTo = {World = 'World'}, Material = {Air = 'Air'}, HumanoidStateType = {Jumping = 'Jumping', Freefall = 'Freefall'}},
		Instance = {new = function(class)
			local object = {ClassName = class}
			function object:Destroy() self.Parent = nil; self.Destroyed = true end
			table.insert(stats.Objects, object)
			return object
		end},
		setfflag = function() stats.Flags += 1; if stats.FlagError then error('flag unavailable') end end,
		notif = function() stats.Notifications += 1 end,
		vape = {Categories = {Blatant = {CreateModule = function(_, options) settings = options; return module end}}}
	}, {__index = getfenv()})
	local chunk = assert(loadstring(moduleSource, 'Timer'))
	setfenv(chunk, env); chunk()
	module.Value:SetValue(rate or 1)
	return module, root, hum, run, stats, entities, world
end
local function close(actual, expected)
	assert(math.abs(actual - expected) < 0.0001, tostring(actual)..' ~= '..tostring(expected))
end
local function cleaned(stats)
	for _, object in stats.Objects do assert(object.Destroyed, 'leaked '..object.ClassName) end
end

for _, rate in {0.1, 0.5, 0.9, 1} do
	local module, root, hum, run, stats, _, world = setup(rate)
	module:Toggle()
	for _ = 1, 600 do run.PreSimulation:Fire(1 / 60); run.PostSimulation:Fire() end
	close(hum.WalkSpeed, 16 * rate); close(hum.JumpPower, 50 * rate); close(hum.JumpHeight, 7.2 * rate * rate)
	close(root.AssemblyLinearVelocity.X, 16 * rate); close(world.Gravity, 196.2)
	assert(root.CFrame == 'unchanged' and not root.Anchored and hum.EvaluateStateMachine)
	if rate < 1 then
		local force = stats.Objects[2]
		close(force.Force.Y / root.AssemblyMass, world.Gravity * (1 - rate * rate))
		local gravity = world.Gravity - force.Force.Y / root.AssemblyMass
		close(hum.JumpPower ^ 2 / (2 * gravity), 50 ^ 2 / (2 * world.Gravity))
		close(2 * hum.JumpPower / gravity, (100 / world.Gravity) / rate)
	end
	assert(#stats.Steps == 0 and stats.Flags == 0)
	module:Toggle(); cleaned(stats)
	close(hum.WalkSpeed, 16); close(hum.JumpPower, 50); close(hum.JumpHeight, 7.2)
	close(root.AssemblyLinearVelocity.X, 16)
end
print('PASS rates, ballistic height/time formulas, float property rounding, and restoration')

local module, root, hum, run, stats, entities, world = setup(0.1)
module:Toggle()
hum.State = 'Jumping'; root.AssemblyLinearVelocity = vector(2, 6, 3)
run.PostSimulation:Fire(); close(root.AssemblyLinearVelocity.Y, 5)
hum.State = 'Freefall'; root.AssemblyLinearVelocity = vector(2, 4, 3)
run.PreSimulation:Fire(); run.PostSimulation:Fire(); close(root.AssemblyLinearVelocity.Y, 4)
hum.State, hum.UseJumpPower = 'Jumping', false
root.AssemblyLinearVelocity = vector(2, 6, 3)
run.PostSimulation:Fire()
close(root.AssemblyLinearVelocity.Y, math.sqrt(2 * world.Gravity * hum.JumpHeight))
print('PASS native takeoff in both jump modes; freefall velocity is never damped')

module, root, hum, run, stats, entities, world = setup(0.5)
module:Toggle(); root.AssemblyLinearVelocity = vector(8, -10)
module.Value:SetValue(0.1); close(root.AssemblyLinearVelocity.Y, -2)
module.Value:SetValue(1); close(root.AssemblyLinearVelocity.Y, -20); cleaned(stats)
module.Value:SetValue(0.5)
root.AssemblyMass, world.Gravity = 20, 100
run.PreSimulation:Fire(); close(stats.Objects[#stats.Objects].Force.Y, 1500)
root.CFrame = 'teleported'
run.PreSimulation:Fire(); run.PostSimulation:Fire(); assert(root.CFrame == 'teleported')
hum.WalkSpeed = 30; run.PreSimulation:Fire(); close(hum.WalkSpeed, 15)
hum.JumpHeight = 12; module:Toggle()
close(hum.WalkSpeed, 30); close(hum.JumpHeight, 12)
module.Value:SetValue(-4); close(module.Value.Value, 0.1)
module.Value:SetValue(9); close(module.Value.Value, 3)
module.Value:SetValue(0 / 0); close(module.Value.Value, 1)
print('PASS midair rates, gravity/mass updates, teleports and external property edits')

for _, reason in {'anchored', 'dead', 'stuck', 'seated', 'absent'} do
	module, root, hum, run, stats, entities = setup(0.5)
	module:Toggle()
	if reason == 'anchored' then root.Anchored = true
	elseif reason == 'dead' then hum.Health = 0
	elseif reason == 'stuck' then hum.EvaluateStateMachine = false
	elseif reason == 'seated' then hum.SeatPart = true
	else entities.isAlive = false end
	run.PreSimulation:Fire(); cleaned(stats); close(hum.JumpPower, 50)
	if reason == 'anchored' then assert(root.Anchored) end
	if reason == 'stuck' then assert(not hum.EvaluateStateMachine) end
	module:Toggle()
end
print('PASS death, anchoring, Stuck, seats and absent characters remove compensation')

module, root, hum, run, stats, entities = setup(0.5)
module:Toggle()
local replacement, replacementHum = newRoot(), humanoid()
entities.character = {RootPart = replacement, Humanoid = replacementHum}
run.PreSimulation:Fire()
close(hum.WalkSpeed, 16); close(replacementHum.WalkSpeed, 8)
assert(stats.Objects[1].Destroyed and stats.Objects[2].Destroyed)
entities.isAlive = false; entities.Events.LocalRemoved:Fire()
cleaned(stats); close(replacementHum.JumpPower, 50)
entities.isAlive = true; entities.Events.LocalAdded:Fire(); run.PreSimulation:Fire()
close(replacementHum.JumpPower, 25)
for _, item in module.Connections do item:Disconnect() end
table.clear(module); cleaned(stats); close(replacementHum.WalkSpeed, 16)
assert(next(run.PreSimulation.Callbacks) == nil and next(run.PostSimulation.Callbacks) == nil and next(run.RenderStepped.Callbacks) == nil)
print('PASS root replacement, respawn and unload cleanup')

for _, rate in {1.5, 2, 3} do
	module, root, hum, run, stats = setup(rate)
	stats.FlagError = true
	module:Toggle(); run.RenderStepped:Fire(0.05)
	close(stats.Steps[1], 0.05 * (rate - 1))
	assert(stats.Pauses == 1 and stats.Resumes == 1 and not stats.Paused and module.Enabled and #stats.Objects == 0)
end
for _, failure in {'StepError', 'PauseError'} do
	module, root, hum, run, stats = setup(2)
	stats[failure] = true
	module:Toggle(); run.RenderStepped:Fire(0.1)
	assert(not module.Enabled and not stats.Paused and stats.Notifications == 1 and next(run.RenderStepped.Callbacks) == nil)
	assert(stats.Resumes == (failure == 'StepError' and 1 or 0))
end
print('PASS existing acceleration and failure recovery')
