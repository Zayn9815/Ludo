import http from "node:http";
import path from "node:path";
import fs from "node:fs";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import express from "express";
import { WebSocketServer } from "ws";
import admin from "firebase-admin";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT_DIR = path.resolve(__dirname, "..");
const PUBLIC_DIR = path.join(ROOT_DIR, "public");
const FIREBASE_CFG_PATH = path.join(ROOT_DIR, "firebase-applet-config.json");

function loadFirebaseConfig() {
  try {
    if (fs.existsSync(FIREBASE_CFG_PATH)) {
      return JSON.parse(fs.readFileSync(FIREBASE_CFG_PATH, "utf8"));
    }
  } catch {
    // Fallback to environment variables
  }
  return {};
}

const firebaseCfg = loadFirebaseConfig();
const firestoreDatabaseId = process.env.FIRESTORE_DATABASE_ID || firebaseCfg.firestoreDatabaseId || "ludo-royale-db";

let adminReady = false;
let firestoreDb = null;

function initFirebaseAdminIfAvailable() {
  if (process.env.LUDO_TEST_MODE === "1") return;
  try {
    if (!admin.apps.length) {
      const projectId = process.env.GOOGLE_CLOUD_PROJECT || firebaseCfg.projectId;
      admin.initializeApp(projectId ? { projectId } : {});
    }
    firestoreDb = admin.firestore();
    if (firestoreDatabaseId && typeof firestoreDb.settings === "function") {
      try {
        firestoreDb.settings({ databaseId: firestoreDatabaseId, ignoreUndefinedProperties: true });
      } catch {
        // Ignore if already configured
      }
    }
    adminReady = true;
  } catch {
    adminReady = false;
  }
}

initFirebaseAdminIfAvailable();

/**
 * In-memory live room + club coordinator backed by Firestore persistence when configured.
 * Zero bans, zero kicks, gentle non-kicking Auto-Play & duplicate-tap guard in v1.
 */
export function createLudoServer({ testMode = false } = {}) {
  const app = express();
  app.use(express.json({ limit: "256kb" }));
  app.use(express.static(PUBLIC_DIR));

  // In-memory live state for instant low-latency WebSocket broadcast
  const roomsByCode = new Map();
  const clubsById = new Map([
    [
      "club_imperial",
      {
        id: "club_imperial",
        name: "Imperial Crown Club",
        tag: "ROY",
        memberCount: 28,
        dragonBossHP: 720,
        dragonBossMaxHP: 1000,
        activeTwistVotes: { "4": 5, "5": 8, "6": 14 },
        messages: [
          {
            id: "msg_welcome",
            senderName: "RoyalLeader",
            text: "Welcome to Imperial Crown Club! Vote in Ludo Twist or strike the Dragon Boss!",
            giftKind: null,
            createdAtISO: new Date().toISOString()
          }
        ]
      }
    ]
  ]);

  const leaderboardEntries = new Map([
    ["seed_1", { rank: 1, uid: "seed_1", displayName: "SultanZayn", trophies: 5840, wins: 214, countryCode: "PK" }],
    ["seed_2", { rank: 2, uid: "seed_2", displayName: "CrownQueen", trophies: 5410, wins: 198, countryCode: "AE" }],
    ["seed_3", { rank: 3, uid: "seed_3", displayName: "BlitzMaster", trophies: 4920, wins: 173, countryCode: "US" }],
    ["seed_4", { rank: 4, uid: "seed_4", displayName: "DiceTitan", trophies: 4390, wins: 149, countryCode: "GB" }]
  ]);

  async function verifyBearerToken(authHeader) {
    if (!authHeader || !authHeader.startsWith("Bearer ")) return null;
    const token = authHeader.slice(7).trim();
    if (!token) return null;

    if (testMode || process.env.LUDO_TEST_MODE === "1") {
      if (token.startsWith("test-uid:")) {
        const uid = token.slice("test-uid:".length);
        return { uid, name: uid, email: `${uid}@example.com` };
      }
      return null;
    }

    if (!adminReady) return null;
    try {
      const decoded = await admin.auth().verifyIdToken(token);
      return {
        uid: decoded.uid,
        name: decoded.name || decoded.email?.split("@")[0] || "Royal Player",
        email: decoded.email || null
      };
    } catch {
      return null;
    }
  }

  async function requireAuth(req, res, next) {
    const user = await verifyBearerToken(req.headers.authorization);
    if (!user) {
      return res.status(401).json({ error: "Firebase ID token required (Google Sign-In)." });
    }
    req.user = user;
    return next();
  }

  function generateSevenDigitCode() {
    for (let attempt = 0; attempt < 25; attempt++) {
      const code = String(crypto.randomInt(1000000, 10000000));
      if (!roomsByCode.has(code)) return code;
    }
    return String(crypto.randomInt(1000000, 10000000));
  }

  // Health & Firebase Web SDK config for Companion Portal
  app.get("/healthz", (_req, res) => {
    res.json({
      ok: true,
      service: "ludo-royale-server",
      firestoreDatabaseId,
      adminReady,
      activeRooms: roomsByCode.size,
      v1Policies: { freePreviewIAP: true, zeroBans: true }
    });
  });

  app.get("/firebase-applet-config.json", (_req, res) => {
    if (fs.existsSync(FIREBASE_CFG_PATH)) {
      return res.sendFile(FIREBASE_CFG_PATH);
    }
    return res.status(404).json({ error: "Firebase Web App config not provisioned yet." });
  });

  // Public Leaderboards (read-only)
  app.get("/api/v1/leaderboards/:scope", (req, res) => {
    const scope = String(req.params.scope || "global");
    const list = Array.from(leaderboardEntries.values())
      .filter((e) => scope === "global" || e.countryCode.toUpperCase() === scope.toUpperCase())
      .sort((a, b) => b.trophies - a.trophies)
      .map((entry, idx) => ({ ...entry, rank: idx + 1 }));
    res.json(list);
  });

  // Clubs summary (read-only)
  app.get("/api/v1/clubs", (_req, res) => {
    res.json(
      Array.from(clubsById.values()).map(({ messages: _m, ...summary }) => summary)
    );
  });

  // Authenticated Profile Sync (server-authoritative wallet/trophies; safe displayName/countryCode updates)
  app.post("/api/v1/profile/sync", requireAuth, async (req, res) => {
    const { displayName, countryCode } = req.body || {};
    const cleanName = String(displayName || req.user.name).trim().slice(0, 32) || "Royal Player";
    const cleanCountry = String(countryCode || "PK").slice(0, 4).toUpperCase();

    let serverCoins = 25_000;
    let serverGems = 250;
    let serverTrophies = 0;
    let serverWins = 0;

    if (adminReady && firestoreDb) {
      try {
        const now = admin.firestore.FieldValue.serverTimestamp();
        const userRef = firestoreDb.collection("users").doc(req.user.uid);
        const privateRef = firestoreDb.collection("users_private").doc(req.user.uid);
        const [userSnap, privateSnap] = await Promise.all([userRef.get(), privateRef.get()]);

        if (userSnap.exists) {
          const existing = userSnap.data() || {};
          serverTrophies = typeof existing.trophies === "number" ? existing.trophies : 0;
          serverWins = typeof existing.wins === "number" ? existing.wins : 0;
          const patch = { displayName: cleanName, countryCode: cleanCountry, updatedAt: now };
          if (!existing.createdAt) {
            patch.createdAt = now;
          }
          await userRef.set(patch, { merge: true });
        } else {
          await userRef.set({
            uid: req.user.uid,
            displayName: cleanName,
            trophies: 0,
            wins: 0,
            countryCode: cleanCountry,
            createdAt: now,
            updatedAt: now
          });
        }

        if (privateSnap.exists) {
          const existingPriv = privateSnap.data() || {};
          serverCoins = typeof existingPriv.coins === "number" ? existingPriv.coins : 25_000;
          serverGems = typeof existingPriv.gems === "number" ? existingPriv.gems : 250;
          await privateRef.set({ updatedAt: now }, { merge: true });
        } else {
          await privateRef.set({
            uid: req.user.uid,
            coins: serverCoins,
            gems: serverGems,
            fusionShards: 0,
            ownedPassIds: [],
            ownedCosmeticIds: [],
            updatedAt: now
          });
        }
      } catch {
        // Keep API responsive even if Firestore quota hits
      }
    }

    const existingLeaderboard = leaderboardEntries.get(req.user.uid);
    if (existingLeaderboard) {
      serverTrophies = existingLeaderboard.trophies;
      serverWins = existingLeaderboard.wins;
    }

    const profile = {
      uid: req.user.uid,
      displayName: cleanName,
      coins: serverCoins,
      gems: serverGems,
      trophies: serverTrophies,
      countryCode: cleanCountry
    };

    leaderboardEntries.set(req.user.uid, {
      rank: 0,
      uid: req.user.uid,
      displayName: cleanName,
      trophies: serverTrophies,
      wins: serverWins,
      countryCode: cleanCountry
    });

    res.json(profile);
  });

  // Create 7-Digit Private Room
  app.post("/api/v1/rooms/private", requireAuth, (req, res) => {
    const variant = String(req.body?.variant || "classic").slice(0, 24);
    const playerCount = Math.max(2, Math.min(4, Number(req.body?.playerCount) || 4));
    const stakeTier = String(req.body?.stakeTier || "gold").slice(0, 24);
    const roomCode = generateSevenDigitCode();
    const roomId = `room_${roomCode}`;

    const room = {
      roomId,
      roomCode,
      hostUid: req.user.uid,
      variant,
      playerCount,
      stakeTier,
      status: "waiting",
      memberIds: [req.user.uid],
      memberNames: [req.user.name],
      createdAt: new Date().toISOString()
    };
    roomsByCode.set(roomCode, room);
    res.status(201).json(room);
  });

  // Join 7-Digit Private Room
  app.post("/api/v1/rooms/join", requireAuth, (req, res) => {
    const roomCode = String(req.body?.roomCode || "").replace(/\D/g, "");
    if (roomCode.length !== 7) {
      return res.status(400).json({ error: "Room code must be exactly 7 digits." });
    }
    const room = roomsByCode.get(roomCode);
    if (!room) {
      return res.status(404).json({ error: "Private room not found." });
    }
    if (!room.memberIds.includes(req.user.uid)) {
      if (room.memberIds.length >= room.playerCount) {
        return res.status(409).json({ error: "Private room is full." });
      }
      room.memberIds.push(req.user.uid);
      room.memberNames.push(req.user.name);
      if (room.memberIds.length >= room.playerCount) {
        room.status = "active";
      }
    }
    res.json(room);
  });

  // Club Chat & Gift Message
  app.post("/api/v1/clubs/:clubId/messages", requireAuth, (req, res) => {
    const club = clubsById.get(req.params.clubId);
    if (!club) return res.status(404).json({ error: "Club not found." });
    const text = String(req.body?.text || "").trim().slice(0, 300);
    if (!text) return res.status(400).json({ error: "Message text cannot be empty." });
    const msg = {
      id: `msg_${crypto.randomUUID().slice(0, 8)}`,
      senderName: req.user.name,
      text,
      giftKind: req.body?.giftKind ? String(req.body.giftKind).slice(0, 40) : null,
      createdAtISO: new Date().toISOString()
    };
    club.messages.push(msg);
    if (club.messages.length > 50) club.messages.shift();
    broadcastJSON({ type: "club.message", clubId: club.id, message: msg });
    res.status(201).json(msg);
  });

  // Ludo Twist Spectator Dice-Gift Vote ("Send 4 / 5 / 6")
  app.post("/api/v1/clubs/:clubId/twist-vote", requireAuth, (req, res) => {
    const club = clubsById.get(req.params.clubId);
    if (!club) return res.status(404).json({ error: "Club not found." });
    const face = Number(req.body?.face);
    if (![4, 5, 6].includes(face)) {
      return res.status(400).json({ error: "Ludo Twist vote face must be 4, 5, or 6." });
    }
    const key = String(face);
    club.activeTwistVotes[key] = (club.activeTwistVotes[key] || 0) + 1;
    broadcastJSON({
      type: "twist.vote",
      clubId: club.id,
      face,
      voterName: req.user.name,
      totals: club.activeTwistVotes
    });
    res.json(club.activeTwistVotes);
  });

  // HTTP + WebSocket Server
  const server = http.createServer(app);
  const wss = new WebSocketServer({ server, path: "/ws" });
  const socketsByRoom = new Map();

  function broadcastJSON(payload, roomId = null) {
    const raw = JSON.stringify(payload);
    const targets = roomId ? socketsByRoom.get(roomId) || [] : wss.clients;
    for (const client of targets) {
      if (client.readyState === 1) {
        client.send(raw);
      }
    }
  }

  wss.on("connection", (ws) => {
    let authedUser = null;
    let joinedRoomId = null;

    ws.on("message", async (buf) => {
      let msg;
      try {
        msg = JSON.parse(String(buf));
      } catch {
        return;
      }

      if (msg.type === "auth" && typeof msg.idToken === "string") {
        authedUser = await verifyBearerToken(`Bearer ${msg.idToken}`);
        ws.send(JSON.stringify({ type: "auth.ack", authenticated: Boolean(authedUser), uid: authedUser?.uid || null }));
        return;
      }

      if (!authedUser) {
        ws.send(JSON.stringify({ type: "error", message: "Authenticate first with Firebase ID token." }));
        return;
      }

      if (msg.type === "room.subscribe" && typeof msg.roomId === "string") {
        joinedRoomId = msg.roomId;
        if (!socketsByRoom.has(joinedRoomId)) socketsByRoom.set(joinedRoomId, new Set());
        socketsByRoom.get(joinedRoomId).add(ws);
        ws.send(JSON.stringify({ type: "room.subscribed", roomId: joinedRoomId }));
      } else if (msg.type === "match.roll") {
        const roomId = msg.roomId || joinedRoomId;
        const preferred = Number(msg.preferredFace);
        const face = preferred >= 1 && preferred <= 6 ? preferred : crypto.randomInt(1, 7);
        broadcastJSON({
          type: "match.rolled",
          roomId,
          uid: authedUser.uid,
          face,
          serverTimestampMs: Date.now()
        }, roomId);
      } else if (msg.type === "match.move") {
        const roomId = msg.roomId || joinedRoomId;
        broadcastJSON({
          type: "match.moved",
          roomId,
          uid: authedUser.uid,
          pawnId: msg.pawnId,
          roll: msg.roll,
          serverTimestampMs: Date.now()
        }, roomId);
      } else if (msg.type === "match.emote") {
        const roomId = msg.roomId || joinedRoomId;
        broadcastJSON({
          type: "match.emote",
          roomId,
          uid: authedUser.uid,
          emoteId: msg.emoteId,
          isSuperReaction: Boolean(msg.isSuperReaction)
        }, roomId);
      }
    });

    ws.on("close", () => {
      if (joinedRoomId && socketsByRoom.has(joinedRoomId)) {
        socketsByRoom.get(joinedRoomId).delete(ws);
      }
    });
  });

  return { app, server, wss };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const port = Number(process.env.PORT || 8080);
  const { server } = createLudoServer();
  server.listen(port, "0.0.0.0", () => {
    console.log(`Ludo Royale Cloud Run server listening on :${port}`);
  });
}
