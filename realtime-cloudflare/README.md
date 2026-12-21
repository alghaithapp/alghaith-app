# Alghaith realtime service

The Cloudflare Worker provides a Socket.IO v4-compatible WebSocket transport backed by a hibernating Durable Object. Authentication and room authorization use the existing Railway API. The database and business APIs remain on their current services.

## Deployment

Run `wrangler deploy --config realtime-cloudflare/wrangler.toml` from the project root. Configure a strong independent `BROADCAST_KEY` with `wrangler secret put BROADCAST_KEY --config realtime-cloudflare/wrangler.toml`. Set the matching `SOCKET_CLOUDFLARE_KEY` and `SOCKET_CLOUDFLARE_URL` on Railway, then deploy the backend.

The existing VPS receives the same broadcasts during the transition. Pilot mobile builds can use `--dart-define=VPS_SOCKET_URL=https://alghaith-realtime.alghaithapp.workers.dev`, and desktop/admin builds can set `VITE_SOCKET_URL` to the same HTTPS address. Keep both targets active while validating real accounts and releasing client updates. LiveKit voice traffic uses its existing service.

## Verification

The Worker health endpoint is `/health`. Run the integration test with a local Wrangler development server and the mock authorization API that the test starts. See `test/integration.mjs` for ports and test credentials. It covers handshake, room permissions, private chat filtering, broadcast authorization, driver actions, leave and heartbeat. The backend authorization tests are in `backend/tests/realtime_authorization.test.js`.
