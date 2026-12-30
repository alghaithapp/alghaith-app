const test = require('node:test');
const assert = require('node:assert/strict');
const common = require('../supabase_repo/common');
let rows = [{ key: 'taxi_config', value: { searchTimeoutSeconds: 300 } }];
let reads = 0;
let pauseNextRead;
let fail = false;
common.assertSupabaseAdmin = () => ({ from: () => ({
  select: async () => {
    reads++;
    const snapshot = structuredClone(rows);
    if (pauseNextRead) {
      const pause = pauseNextRead;
      pauseNextRead = null;
      await pause;
    }
    if (fail) return { error: { message: 'offline' } };
    return { data: snapshot };
  },
  upsert: async ({ key, value }) => { rows = [{ key, value }]; return {}; },
}) });
const configs = require('../services/app_config_service');

test('500 simultaneous config reads use one query, updates invalidate, failures retry', async () => {
  const result = await Promise.all(Array.from({length: 500}, () => configs.getTaxiConfig()));
  assert.equal(reads, 1);
  assert.ok(result.every(row => row.searchTimeoutSeconds === 300));
  await configs.updateConfig('taxi_config', {searchTimeoutSeconds: 400});
  assert.equal((await configs.getTaxiConfig()).searchTimeoutSeconds, 400);
  assert.equal(reads, 2);
  await configs.updateConfig('taxi_config', {searchTimeoutSeconds: 500});
  fail = true;
  await assert.rejects(configs.getTaxiConfig(), /offline/);
  fail = false;
  assert.equal((await configs.getTaxiConfig()).searchTimeoutSeconds, 500);
  assert.equal(reads, 4);
});

test('a configuration update during an outstanding read cannot restore an outdated cache', async () => {
  await configs.updateConfig('taxi_config', { searchTimeoutSeconds: 600 });
  let resume;
  pauseNextRead = new Promise(resolve => { resume = resolve; });
  const oldRead = configs.getTaxiConfig();
  const follower = configs.getTaxiConfig();
  await configs.updateConfig('taxi_config', { searchTimeoutSeconds: 700 });
  resume();
  assert.equal((await oldRead).searchTimeoutSeconds, 700);
  assert.equal((await follower).searchTimeoutSeconds, 700);
  assert.equal((await configs.getTaxiConfig()).searchTimeoutSeconds, 700);
});
