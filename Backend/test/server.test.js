import test from "node:test";
import assert from "node:assert/strict";
import WebSocket from "ws";
import { createLudoServer } from "../src/server.js";

test("Ludo Royale Backend REST + 7-Digit Rooms + Ludo Twist + WebSocket Roll Sync", async () => {
  const { server } = createLudoServer({ testMode: true });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const port = server.address().port;
  const base = `http://127.0.0.1:${port}`;

  try {
    // 1. Health endpoint
    const health = await fetch(`${base}/healthz`).then((r) => r.json());
    assert.equal(health.ok, true);
    assert.equal(health.v1Policies.freePreviewIAP, true);
    assert.equal(health.v1Policies.zeroBans, true);

    // 2. Auth gate rejects missing token
    const unauth = await fetch(`${base}/api/v1/rooms/private`, { method: "POST" });
    assert.equal(unauth.status, 401);

    // 3. Create 7-digit private room & join from 2nd player
    const createRes = await fetch(`${base}/api/v1/rooms/private`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: "Bearer test-uid:zayn" },
      body: JSON.stringify({ variant: "blitz", playerCount: 2, stakeTier: "gold" })
    });
    assert.equal(createRes.status, 201);
    const room = await createRes.json();
    assert.match(room.roomCode, /^\d{7}$/);

    const joinRes = await fetch(`${base}/api/v1/rooms/join`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: "Bearer test-uid:ally" },
      body: JSON.stringify({ roomCode: room.roomCode })
    });
    assert.equal(joinRes.status, 200);
    const joined = await joinRes.json();
    assert.equal(joined.memberIds.length, 2);
    assert.equal(joined.status, "active");

    // 4. Ludo Twist spectator vote
    const voteRes = await fetch(`${base}/api/v1/clubs/club_imperial/twist-vote`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: "Bearer test-uid:zayn" },
      body: JSON.stringify({ face: 6 })
    });
    assert.equal(voteRes.status, 200);
    const tallies = await voteRes.json();
    assert.equal(tallies["6"], 15);

    // 5. Real-time WebSocket auth + room roll broadcast
    const ws = new WebSocket(`ws://127.0.0.1:${port}/ws`);
    const received = [];
    await new Promise((resolve, reject) => {
      ws.on("error", reject);
      ws.on("open", () => {
        ws.send(JSON.stringify({ type: "auth", idToken: "test-uid:zayn" }));
      });
      ws.on("message", (raw) => {
        const msg = JSON.parse(String(raw));
        received.push(msg);
        if (msg.type === "auth.ack") {
          assert.equal(msg.authenticated, true);
          ws.send(JSON.stringify({ type: "room.subscribe", roomId: room.roomId }));
        } else if (msg.type === "room.subscribed") {
          ws.send(JSON.stringify({ type: "match.roll", roomId: room.roomId, preferredFace: 6 }));
        } else if (msg.type === "match.rolled") {
          assert.equal(msg.face, 6);
          ws.close();
          resolve();
        }
      });
    });
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});
