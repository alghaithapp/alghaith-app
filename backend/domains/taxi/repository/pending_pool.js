const { selectMany } = require('../../../supabase_repo/common');

// Share only outstanding reads. Each completed read is discarded so newly
// created or reassigned trips are visible on the very next request.
const pendingReads = new Map();

async function readPendingTaxiPool(taxiType) {
  const pending = pendingReads.get(taxiType);
  if (pending) return pending;
  const load = selectMany('taxi_requests', [
    { method: 'eq', column: 'status_key', value: 'pending' },
    { method: 'eq', column: 'taxi_type', value: taxiType },
  ], { column: 'created_at', ascending: false }, 100);
  pendingReads.set(taxiType, load);
  try {
    return await load;
  } finally {
    if (pendingReads.get(taxiType) === load) pendingReads.delete(taxiType);
  }
}

module.exports = { readPendingTaxiPool };
