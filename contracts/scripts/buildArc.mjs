import { execFileSync } from 'node:child_process';
import { root } from './mainnetPreflight.mjs';

// Arc's build subcommand reads network from configuration/environment;
// unlike `test`, it does not accept the --network flag.
execFileSync(process.env.ARC_FORGE || 'arc-forge', ['build'], {
  cwd: root, env: { ...process.env, FOUNDRY_NETWORK: 'arc' }, stdio: 'inherit',
});
