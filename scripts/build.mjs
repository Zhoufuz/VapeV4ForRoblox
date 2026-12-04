import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const source = path.join(root, 'src');
const output = path.join(root, 'dist');
const files = new Map();
const categories = ['Combat', 'Blatant', 'Render', 'Utility', 'World', 'Inventory', 'Legit', 'Minigames'];

function entries(directory) {
    return fs.readdirSync(directory, { withFileTypes: true }).sort((a, b) => a.name < b.name ? -1 : a.name > b.name ? 1 : 0);
}

function read(file) {
    return fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n');
}

function add(name, data) {
    if (files.has(name)) throw new Error(`Duplicate build output: ${name}`);
    files.set(name, Buffer.isBuffer(data) ? data : Buffer.from(data));
}

function indent(data, prefix) {
    return data.trimEnd().split('\n').map(line => line ? prefix + line : '').join('\n');
}

function copyDirectory(directory, destination) {
    for (const entry of entries(directory)) {
        const file = path.join(directory, entry.name);
        const name = `${destination}/${entry.name}`;
        if (entry.isDirectory()) copyDirectory(file, name);
        else add(name, entry.name.endsWith('.lua') ? read(file) : fs.readFileSync(file));
    }
}

for (const name of ['loader.lua', 'main.lua']) add(name, read(path.join(source, name)));
copyDirectory(path.join(source, 'libraries'), 'libraries');

for (const gui of entries(path.join(source, 'guis'))) {
    if (!gui.isDirectory()) continue;
    const directory = path.join(source, 'guis', gui.name);
    const componentDirectory = path.join(directory, 'components');
    const components = fs.existsSync(componentDirectory) ? entries(componentDirectory) : [];
    const body = components.filter(entry => entry.isFile() && entry.name.endsWith('.lua')).map(entry => {
        const name = path.basename(entry.name, '.lua');
        const data = indent(read(path.join(componentDirectory, entry.name)), '\t\t');
        return `\t${name} = function(optionsettings, children, api)\n${data}\n\tend,`;
    }).join('\n');
    const template = read(path.join(directory, 'gui.lua'));
    if (template.split('--Components').length !== 2) throw new Error(`Expected one component marker in ${gui.name}`);
    add(`guis/${gui.name}.lua`, template.replace('--Components', () => body));
    copyDirectory(path.join(directory, 'assets'), `assets/${gui.name}`);
}

function buildGame(directory, entry) {
    if (entry.name.includes(' - dev')) return;
    const id = entry.name.split(' - ')[0];
    if (!/^(\d+|universal)$/.test(id)) throw new Error(`Invalid game entry: ${entry.name}`);
    const file = path.join(directory, entry.name);
    if (entry.isFile()) {
        if (!entry.name.endsWith('.lua')) throw new Error(`Unexpected game file: ${file}`);
        add(`games/${id}.lua`, read(file));
        return;
    }
    let data = read(path.join(file, 'base.lua')).trimEnd();
    for (const category of entries(file).filter(item => item.isDirectory())) {
        if (!categories.includes(category.name)) throw new Error(`Unknown module category: ${category.name}`);
    }
    for (const category of categories) {
        const categoryDirectory = path.join(file, category);
        if (!fs.existsSync(categoryDirectory)) continue;
        for (const module of entries(categoryDirectory)) {
            if (!module.isFile() || !module.name.endsWith('.lua') || module.name.includes(' - dev')) continue;
            const body = read(path.join(categoryDirectory, module.name)).trimEnd();
            data += '\n\n' + (body.includes('run(') ? body : `run(function()\n${indent(body, '\t')}\nend)`);
        }
    }
    add(`games/${id}.lua`, data + '\n');
}

const gameDirectory = path.join(source, 'games');
for (const entry of entries(gameDirectory)) {
    if (entry.name.includes(' - ')) buildGame(gameDirectory, entry);
    else {
        const directory = path.join(gameDirectory, entry.name);
        for (const game of entries(directory)) buildGame(directory, game);
    }
}

// The public entry point and bundled loader must always agree.
const outputs = new Map([[path.join(root, 'NewMainScript.lua'), files.get('loader.lua')]]);
for (const [name, data] of files) outputs.set(path.join(output, name), data);

const check = process.argv.includes('--check');
if (fs.existsSync(output)) {
    for (const file of fs.readdirSync(output, { recursive: true, withFileTypes: true })) {
        if (!file.isFile()) continue;
        const absolute = path.join(file.parentPath, file.name);
        if (!outputs.has(absolute)) {
            if (check) throw new Error(`Obsolete build output: ${path.relative(root, absolute)}`);
            fs.unlinkSync(absolute);
        }
    }
}
for (const [file, data] of outputs) {
    if (check) {
        const actual = fs.existsSync(file) ? fs.readFileSync(file) : null;
        if (!actual || !actual.equals(data)) throw new Error(`Build output is missing or stale: ${path.relative(root, file)}`);
    } else {
        fs.mkdirSync(path.dirname(file), { recursive: true });
        fs.writeFileSync(file, data);
    }
}
console.log(`${check ? 'Verified' : 'Built'} ${files.size} runtime files and NewMainScript.lua.`);
