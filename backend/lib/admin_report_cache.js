const FULL_REPORT_CACHE_KEY = 'admin:reports:full:v2';
const LAST_GOOD_TTL = 30 * 24 * 60 * 60 * 1000;

function validReport(value) {
  return value?.reportMode === 'full' && value.degraded !== true &&
    Number.isFinite(value.totalOrders) && Number.isFinite(value.taxiTripsTotal) &&
    Number.isFinite(value.totalProducts) && Number.isFinite(value.totalUsers) &&
    Boolean(value.asOf);
}

// A single refresh is shared across simultaneous dashboard requests. Never cache a failed report.
function createAdminReportReader({ load, cache, ttlMs, onError = () => {} }) {
  let pending;
  function refresh(phone) {
    if (!pending) {
      pending = Promise.resolve().then(() => load(phone)).then(async value => {
        if (!value || value.degraded === true || value.reportMode === 'lite') throw new Error('Incomplete admin report');
        const report = { ...value, reportMode: 'full', degraded: false, stale: false, asOf: new Date().toISOString() };
        if (!validReport(report)) throw new Error('Invalid full admin report');
        await cache.setCachedWithLastGood(FULL_REPORT_CACHE_KEY, report, ttlMs, LAST_GOOD_TTL);
        return report;
      }).finally(() => { pending = null; });
    }
    return pending;
  }
  return async function read(phone) {
    const fresh = await cache.getCached(FULL_REPORT_CACHE_KEY);
    if (validReport(fresh?.value)) return { ...fresh.value, cacheHit: true };
    const last = await cache.getLastGood(FULL_REPORT_CACHE_KEY);
    if (validReport(last?.value)) {
      void refresh(phone).catch(onError);
      return { ...last.value, cacheHit: true, stale: true };
    }
    try {
      return await refresh(phone);
    } catch (error) {
      onError(error);
      const unavailable = new Error('تعذر تحديث الإحصائيات مؤقتاً. حاول مرة أخرى.');
      unavailable.status = 503;
      throw unavailable;
    }
  };
}

module.exports = { createAdminReportReader };
