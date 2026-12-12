import fs from 'node:fs';
import path from 'node:path';
import { root } from './mainnetPreflight.mjs';

fs.mkdirSync(path.join(root, 'abi'), { recursive: true });
for (const name of ['PulsMarketFactory', 'PulsMarket']) {
  const artifact = JSON.parse(fs.readFileSync(path.join(root, `out/${name}.sol/${name}.json`), 'utf8'));
  fs.writeFileSync(path.join(root, `abi/${name}.json`), JSON.stringify(artifact.abi, null, 2) + '\n');
}
