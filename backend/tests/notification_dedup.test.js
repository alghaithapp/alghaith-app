/**
 * Regression test: duplicate notifications.
 *
 * Problem
 * -------
 * Taxi expanding-search waves re-notify the same request to the same driver
 * every 15s (up to 10 waves). `insertUserNotificationsBulk` was a plain INSERT
 * with no dedup, so every wave added a NEW row carrying the SAME event_key
 * (`taxi:pool_new:<requestId>`) — drivers saw up to ~10 identical inbox entries
 * for a single request.
 *
 * Fix: collapse on (phone, event_key) before inserting, and treat a
 * unique-violation (23505) from the DB index as a no-op.
 *
 * This test drives `filterAlreadyNotifiedRows` with a stub Supabase client and
 * asserts the dedup contract that the fix relies on.
 */

// Minimal stub matching the subset of the supabase-js query builder we use.
function createStubSupabase({ existingPairs = new Set() } = {}) {
  const inserted = [];
  const from = (table) => ({
    select: () => ({
      in: () => ({
        in: () => ({
          limit: async () => ({
            data: [...existingPairs].map((pair) => {
              const [phone, event_key] = pair.split('|');
              return { phone, event_key };
            }),
            error: null,
          }),
        }),
      }),
    }),
    insert: async (rows) => {
      for (const row of rows) inserted.push(row);
      return { data: rows, error: null };
    },
  });
  return { from, inserted, existingPairs };
}

// Load the module under test with a stubbed assertSupabaseAdmin so no real DB
// connection is required.
function loadWithStub(stub) {
  jest.resetModules();
  const common = require('../supabase_repo/common');
  jest.spyOn(common, 'assertSupabaseAdmin').mockReturnValue(stub);
  const mod = require('../supabase_repo/user_notifications');
  return { mod, common };
}

describe('insertUserNotificationsBulk dedup', () => {
  afterEach(() => {
    jest.restoreAllMocks();
  });

  test('inserts the first notification for a (phone, event_key) pair', async () => {
    const stub = createStubSupabase();
    const { mod } = loadWithStub(stub);

    const inserted = await mod.insertUserNotificationsBulk([
      { phone: '+9647700000001', title: 'طلب تكسي', event_key: 'taxi:pool_new:req-1' },
    ]);

    expect(inserted).toBe(1);
    expect(stub.inserted).toHaveLength(1);
  });

  test('skips a repeated wave that already exists in the DB', async () => {
    // Simulate the row created by wave 1 already being persisted.
    const stub = createStubSupabase({
      existingPairs: new Set(['+9647700000001|taxi:pool_new:req-1']),
    });
    const { mod } = loadWithStub(stub);

    const inserted = await mod.insertUserNotificationsBulk([
      { phone: '+9647700000001', title: 'طلب تكسي', event_key: 'taxi:pool_new:req-1' },
    ]);

    expect(inserted).toBe(0);
    expect(stub.inserted).toHaveLength(0);
  });

  test('collapses duplicates inside a single batch', async () => {
    const stub = createStubSupabase();
    const { mod } = loadWithStub(stub);

    const inserted = await mod.insertUserNotificationsBulk([
      { phone: '+9647700000002', title: 'طلب', event_key: 'taxi:pool_new:req-2' },
      { phone: '+9647700000002', title: 'طلب', event_key: 'taxi:pool_new:req-2' },
    ]);

    expect(inserted).toBe(1);
    expect(stub.inserted).toHaveLength(1);
  });

  test('does not suppress a different driver receiving the same request', async () => {
    const stub = createStubSupabase({
      existingPairs: new Set(['+9647700000001|taxi:pool_new:req-2']),
    });
    const { mod } = loadWithStub(stub);

    const inserted = await mod.insertUserNotificationsBulk([
      { phone: '+9647700000003', title: 'طلب', event_key: 'taxi:pool_new:req-2' },
    ]);

    expect(inserted).toBe(1);
    expect(stub.inserted).toHaveLength(1);
  });

  test('a new request for the same driver is still delivered', async () => {
    const stub = createStubSupabase({
      existingPairs: new Set(['+9647700000001|taxi:pool_new:req-1']),
    });
    const { mod } = loadWithStub(stub);

    const inserted = await mod.insertUserNotificationsBulk([
      { phone: '+9647700000001', title: 'طلب تكسي', event_key: 'taxi:pool_new:req-9' },
    ]);

    expect(inserted).toBe(1);
    expect(stub.inserted).toHaveLength(1);
  });

  test('rows without an event_key bypass the dedup lookup', async () => {
    const stub = createStubSupabase();
    const { mod } = loadWithStub(stub);

    const inserted = await mod.insertUserNotificationsBulk([
      { phone: '+9647700000004', title: 'إشعار عام' },
      { phone: '+9647700000004', title: 'إشعار عام' },
    ]);

    // No event_key → the DB has no uniqueness for these, so both are kept.
    expect(inserted).toBe(2);
  });
});

