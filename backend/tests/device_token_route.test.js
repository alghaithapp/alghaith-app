const test = require('node:test');
const assert = require('node:assert');
const express = require('express');

// مستودع وهمي — لا اتصال بقاعدة البيانات.
let saveImpl;
const repoPath = require.resolve('../supabase_repo');
require.cache[repoPath] = {
  id: repoPath,
  filename: repoPath,
  loaded: true,
  exports: { saveDeviceToken: (...args) => saveImpl(...args) },
};

const usersRouter = require('../routes/users');
const { recordDbFailure, clearDbCircuit } = require('../lib/db_circuit');

async function putToken() {
  const app = express();
  app.use(express.json());
  app.use((req, _res, next) => {
    req.authPhone = '9647700000000';
    next();
  });
  app.use('/db', usersRouter);
  const server = app.listen(0);
  try {
    const response = await fetch(`http://127.0.0.1:${server.address().port}/db/device-token`, {
      method: 'PUT',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ phone: '9647700000000', token: 't', platform: 'android' }),
    });
    return { status: response.status, body: await response.json() };
  } finally {
    server.close();
  }
}

test('confirmed save returns the stored row', async () => {
  saveImpl = async () => ({ token: 't' });
  assert.deepStrictEqual(await putToken(), { status: 200, body: { token: 't' } });
});

test('transient database error is reported as not saved, still 200 for installed apps', async () => {
  saveImpl = async () => {
    throw new Error('fetch failed');
  };
  assert.deepStrictEqual(await putToken(), {
    status: 200,
    body: { success: false, deferred: true },
  });
});

test('open circuit is reported as not saved', async () => {
  let called = false;
  saveImpl = async () => {
    called = true;
  };
  for (let i = 0; i < 8; i += 1) recordDbFailure(new Error('timeout'));
  try {
    assert.deepStrictEqual(await putToken(), {
      status: 200,
      body: { success: false, deferred: true },
    });
    assert.strictEqual(called, false);
  } finally {
    clearDbCircuit();
  }
});
