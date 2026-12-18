import { initializeApp } from "https://www.gstatic.com/firebasejs/11.1.0/firebase-app.js";
import {
  getAuth,
  GoogleAuthProvider,
  signInWithPopup,
  signOut,
  onAuthStateChanged
} from "https://www.gstatic.com/firebasejs/11.1.0/firebase-auth.js";

const statusEl = document.getElementById("status");
const userPill = document.getElementById("userPill");
const signInBtn = document.getElementById("signInBtn");
const signOutBtn = document.getElementById("signOutBtn");
const createRoomBtn = document.getElementById("createRoomBtn");
const joinRoomBtn = document.getElementById("joinRoomBtn");
const joinCodeInput = document.getElementById("joinCodeInput");
const roomDisplay = document.getElementById("roomDisplay");
const twistSummary = document.getElementById("twistSummary");
const leaderboardList = document.getElementById("leaderboardList");

let auth = null;
let currentUser = null;

function setStatus(msg) {
  statusEl.textContent = msg;
}

async function authHeaders() {
  if (!currentUser) throw new Error("Please sign in with Google first.");
  const token = await currentUser.getIdToken();
  return {
    "Content-Type": "application/json",
    Authorization: `Bearer ${token}`
  };
}

async function loadPublicPanels() {
  try {
    const [lbRes, clubsRes] = await Promise.all([
      fetch("/api/v1/leaderboards/global"),
      fetch("/api/v1/clubs")
    ]);
    const lb = await lbRes.json();
    leaderboardList.innerHTML = lb
      .map(
        (e) =>
          `<div class="item"><span><strong>#${e.rank} ${e.displayName}</strong> (${e.countryCode})</span><span style="color:#ffd433;font-weight:800">🏆 ${e.trophies}</span></div>`
      )
      .join("");

    const clubs = await clubsRes.json();
    if (clubs[0]?.activeTwistVotes) {
      const v = clubs[0].activeTwistVotes;
      twistSummary.textContent = `Imperial Crown [ROY] Twist Tallies — 4: ${v["4"] || 0} • 5: ${v["5"] || 0} • 6: ${v["6"] || 0}`;
    }
  } catch (err) {
    setStatus(`Unable to refresh live feed: ${err.message}`);
  }
}

async function bootFirebase() {
  try {
    const res = await fetch("/firebase-applet-config.json");
    if (!res.ok) {
      setStatus("Firebase config pending provisioning — public leaderboards & clubs active.");
      return;
    }
    const config = await res.json();
    const app = initializeApp(config);
    auth = getAuth(app);
    const provider = new GoogleAuthProvider();

    onAuthStateChanged(auth, async (user) => {
      currentUser = user;
      if (user) {
        userPill.textContent = `Signed in: ${user.displayName || user.email}`;
        signInBtn.style.display = "none";
        signOutBtn.style.display = "inline-block";
        try {
          await fetch("/api/v1/profile/sync", {
            method: "POST",
            headers: await authHeaders(),
            body: JSON.stringify({ displayName: user.displayName || "Royal Player" })
          });
          loadPublicPanels();
        } catch {
          // Ignore transient sync error
        }
      } else {
        userPill.textContent = "Offline Guest Viewer";
        signInBtn.style.display = "inline-block";
        signOutBtn.style.display = "none";
      }
    });

    signInBtn.addEventListener("click", async () => {
      try {
        await signInWithPopup(auth, provider);
        setStatus("Google Sign-In successful! You can now create rooms & vote in Ludo Twist.");
      } catch (err) {
        setStatus(`Sign-in error: ${err.message}`);
      }
    });

    signOutBtn.addEventListener("click", async () => {
      await signOut(auth);
      setStatus("Signed out.");
    });
  } catch (err) {
    setStatus(`Init notice: ${err.message}`);
  }
}

createRoomBtn.addEventListener("click", async () => {
  try {
    const res = await fetch("/api/v1/rooms/private", {
      method: "POST",
      headers: await authHeaders(),
      body: JSON.stringify({ variant: "classic", playerCount: 4, stakeTier: "gold" })
    });
    const room = await res.json();
    if (!res.ok) throw new Error(room.error || "Could not create room");
    roomDisplay.textContent = `Live 7-Digit Room Code: ${room.roomCode} (${room.memberNames.join(", ")})`;
    setStatus("Private room live! Enter this 7-digit code inside the iOS Ludo Royale app.");
  } catch (err) {
    setStatus(err.message);
  }
});

joinRoomBtn.addEventListener("click", async () => {
  try {
    const res = await fetch("/api/v1/rooms/join", {
      method: "POST",
      headers: await authHeaders(),
      body: JSON.stringify({ roomCode: joinCodeInput.value })
    });
    const room = await res.json();
    if (!res.ok) throw new Error(room.error || "Could not join room");
    roomDisplay.textContent = `Joined Room ${room.roomCode} • Players: ${room.memberNames.join(", ")}`;
    setStatus("Joined room successfully!");
  } catch (err) {
    setStatus(err.message);
  }
});

document.querySelectorAll("#twistVotesRow button").forEach((btn) => {
  btn.addEventListener("click", async () => {
    try {
      const face = Number(btn.dataset.face);
      const res = await fetch("/api/v1/clubs/club_imperial/twist-vote", {
        method: "POST",
        headers: await authHeaders(),
        body: JSON.stringify({ face })
      });
      const totals = await res.json();
      if (!res.ok) throw new Error(totals.error || "Vote failed");
      twistSummary.textContent = `Imperial Crown [ROY] Twist Tallies — 4: ${totals["4"] || 0} • 5: ${totals["5"] || 0} • 6: ${totals["6"] || 0}`;
      setStatus(`Voted SEND ${face} in Club Ludo Twist!`);
    } catch (err) {
      setStatus(err.message);
    }
  });
});

loadPublicPanels();
bootFirebase();
