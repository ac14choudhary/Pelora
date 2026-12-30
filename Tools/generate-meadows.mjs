// Run from Pelora with Node 22.6+ and a checkout of ac14choudhary/Profile at 6f23a21.
// node --experimental-strip-types Tools/generate-meadows.mjs /path/to/Profile
// Keep the Lab's seeded geometry. Only the brushwork and wind are evaluated per frame.
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { writeFileSync } from 'node:fs';

if (!process.argv[2]) throw Error('Pass the path to the Profile checkout');
const source = pathToFileURL(resolve(process.argv[2], 'lib/meadow') + '/');
const { buildScene, STRIDE, LAYERS } = await import(new URL('scene.ts', source));
const { PRESETS } = await import(new URL('settings.ts', source));
if (STRIDE !== 28 || LAYERS.join() !== 'wash,far,ground,mid,near') throw Error('Unexpected brush layout');

for (const name of ['daisies', 'poppies', 'night']) {
  for (const [orientation, aspect] of [['wide', 16/9], ['square', 1], ['tall', 4/5]]) {
    const settings = { ...PRESETS[name].settings, layout: 'frame', count: aspect > 1 ? 16 : 11 };
    const scene = buildScene(settings, aspect);
    const header = Buffer.alloc(36);
    [...scene.primer, aspect].forEach((v, i) => header.writeFloatLE(v, i * 4));
    LAYERS.forEach((layer, i) => header.writeUInt32LE(scene.layers[layer].count, 16 + i * 4));
    const strokes = Buffer.from(scene.data.buffer, scene.data.byteOffset, scene.data.byteLength);
    writeFileSync('App/Pelora/Labs/' + name + '-' + orientation + '.brushes', Buffer.concat([header, strokes]));
  }
}
