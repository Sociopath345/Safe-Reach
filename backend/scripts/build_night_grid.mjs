import { readFile, writeFile } from 'node:fs/promises';

const inputPath = process.argv[2];
const outputPath = new URL('../data/yangon_night_grid.json', import.meta.url);
if (!inputPath) {
  console.error('Usage: npm run build:night-grid -- path/to/yangon-grid.json');
  process.exit(1);
}
const input = JSON.parse(await readFile(inputPath, 'utf8'));
if (!input.observedAt || !Array.isArray(input.cells)) {
  throw new Error('Input must contain observedAt and cells[]');
}
await writeFile(outputPath, JSON.stringify({
  source: input.source || 'NASA VIIRS / Black Marble',
  observedAt: input.observedAt,
  cells: input.cells,
}, null, 2));
console.log(`Wrote ${input.cells.length} Yangon lighting cells`);
