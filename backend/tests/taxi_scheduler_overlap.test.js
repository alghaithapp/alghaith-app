/**
 * مُجدول التكسي: دورة أطول من 15 ثانية لا تتداخل مع التالية.
 */
const test = require('node:test');
const assert = require('node:assert/strict');

function stub(relPath, exports) {
  const file = require.resolve(relPath);
  require.cache[file] = { id: file, filename: file, loaded: true, exports };
}

let waveRuns = 0;
let gate = Promise.resolve();

stub('../supabase_repo/taxi', { expireStalePendingTaxiRequests: async () => 0 });
stub('../domains/taxi/repository/taxi', {
  maybeExpireDueBazaarReturnTrips: async () => {},
  remindDriversToCompleteTrips: async () => 0,
  runExpandingSearchWaves: async () => {
    waveRuns += 1;
    await gate;
    return 0;
  },
});
stub('../domains/taxi/repository/driver_locations', {
  expireStaleOnlineDrivers: async () => {},
});
stub('../supabase_repo/orders', { runDeliveryExpandingSearchWaves: async () => 0 });

const { runTaxiSchedulerTick } = require('../services/taxi_scheduler');

test('دورة ثانية أثناء عمل الأولى لا تفعل شيئاً، وبعد انتهائها تعمل', async () => {
  let release;
  gate = new Promise((resolve) => { release = resolve; });

  const first = runTaxiSchedulerTick();
  await new Promise((resolve) => setImmediate(resolve));
  await runTaxiSchedulerTick();
  assert.equal(waveRuns, 1);

  release();
  await first;
  await runTaxiSchedulerTick();
  assert.equal(waveRuns, 2);
});
