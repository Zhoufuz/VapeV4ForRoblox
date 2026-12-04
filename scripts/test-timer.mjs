import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const source = fs.readFileSync(path.join(root, 'src/games/universal - base/Blatant/Timer.lua'), 'utf8');
const tests = fs.readFileSync(path.join(root, 'tests/Timer.spec.luau'), 'utf8');
const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'vape-timer-'));
const script = path.join(directory, 'test.luau');
try {
    if (source.includes(']====]')) throw new Error('Unexpected source delimiter');
    fs.writeFileSync(script, `local moduleSource = [====[${source}]====]\n${tests}`);
    const result = spawnSync(process.argv[2] || 'luau', [script], { cwd: root, stdio: 'inherit' });
    if (result.error) throw result.error;
    process.exitCode = result.status ?? 1;
} finally {
    if (fs.existsSync(script)) fs.unlinkSync(script);
    fs.rmdirSync(directory);
}
