import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
const xml = value => value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const source = `return function(vape, entitylib, runService, workspace, notif, setfflag)\n${read('src/games/universal - base/Blatant/Timer.lua')}\nend`;
const item = (cls, name, code = '', children = '') => `<Item class="${cls}"><Properties><string name="Name">${name}</string>${code ? `<ProtectedString name="Source">${xml(code)}</ProtectedString>` : ''}</Properties>${children}</Item>`;
const setup = `
local floor = Instance.new('Part')
floor.Name = 'Floor'; floor.Size = Vector3.new(2000, 1, 2000); floor.Position = Vector3.new(0, -0.5, 0); floor.Anchored = true; floor.Parent = workspace
local spawn = Instance.new('SpawnLocation')
spawn.Anchored = true; spawn.Position = Vector3.new(0, 0.5, 0); spawn.Parent = workspace
local results = Instance.new('StringValue')
results.Name = 'TimerResults'; results.Parent = game.ReplicatedStorage
game.ReplicatedStorage.TimerTelemetry.OnServerEvent:Connect(function(player, data)
    if data == 'RESPAWN' then player:LoadCharacterAsync(); return end
    results.Value ..= data .. '\\n'; print('TIMER_TEST ' .. data)
end)
`;
const place = `<roblox version="4">${item('Workspace', 'Workspace')}${item('ReplicatedStorage', 'ReplicatedStorage', '', item('RemoteEvent', 'TimerTelemetry') + item('ModuleScript', 'TimerUnderTest', source))}${item('ServerScriptService', 'ServerScriptService', '', item('Script', 'Setup', setup))}${item('StarterPlayer', 'StarterPlayer', '', item('StarterPlayerScripts', 'StarterPlayerScripts', '', item('LocalScript', 'TimerRegression', read('tests/Timer.studio.client.luau'))))}</roblox>`;
const target = path.join(root, '.git/validation/TimerRegression.rbxlx');
fs.mkdirSync(path.dirname(target), { recursive: true });
fs.writeFileSync(target, place);
console.log(target);
