import { atlasUri } from "./atlas.mjs";
import test from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { MongoClient } from "mongodb";

test("Pairing, duplicate retries, scoped inbox, revocation and missing GPS", async (t) => {
  const uri = atlasUri();
  uri.pathname = "/test_" + randomUUID().replaceAll("-", "");
  const env = {
    ...process.env,
    MONGODB_URI: uri.href,
    PORT: "18743",
    GOOGLE_APPLICATION_CREDENTIALS: "",
  };
  const server = spawn(process.execPath, ["server.mjs"], {
    env,
    stdio: ["ignore", "ignore", "inherit"],
  });
  t.after(async () => {
    if (server.exitCode === null && server.signalCode === null) {
      const closed = once(server, "exit");
      server.kill();
      await closed;
    }
    const client = await MongoClient.connect(uri.href);
    try {
      await client.db().dropDatabase();
    } finally {
      await client.close();
    }
  });
  const base = "http://127.0.0.1:18743";
  for (let i = 0; i < 120; i++) {
    assert.equal(server.exitCode, null, "API exited during startup");
    try {
      if ((await fetch(base + "/health")).ok) break;
    } catch {}
    await new Promise((r) => setTimeout(r, 100));
  }
  async function authenticate(action, email, password) {
    return fetch(base + "/auth/" + action, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email, password }),
    });
  }
  const password = randomUUID();
  async function register(email) {
    const res = await authenticate("register", email, password);
    assert.equal(res.status, 201);
    return (await res.json()).token;
  }
  const ownerEmail = "driver@example.test";
  const oldToken = await register(ownerEmail);
  const contact = await register("companion@example.test");
  const stranger = await register("stranger@example.test");
  assert.equal(
    (await authenticate("login", ownerEmail, randomUUID())).status,
    401,
  );
  const owner = (
    await (await authenticate("login", ownerEmail, password)).json()
  ).token;
  const api = (key, path, body) =>
    fetch(base + "/v1/" + path, {
      method: body ? "POST" : "GET",
      headers: {
        authorization: "Bearer " + key,
        "content-type": "application/json",
      },
      body: body ? JSON.stringify(body) : undefined,
    });
  assert.equal((await api("invalid", "contacts")).status, 401);
  assert.equal((await api(oldToken, "contacts")).status, 401);
  assert.equal(
    (await authenticate("register", [ownerEmail], password)).status,
    400,
  );
  for (const [path, body] of [
    ["contacts/accept", { code: ["invalid"] }],
    ["contacts/remove", { device: {} }],
    ["push", { token: "short" }],
    ["incidents", { id: randomUUID(), time: Date.now(), targets: ["bad"] }],
    [
      "incidents",
      { id: randomUUID(), time: Date.now(), kind: "zone_exit", zone: "{}" },
    ],
  ]) {
    assert.equal((await api(owner, path, body)).status, 400, path);
  }
  const { code } = await (await api(owner, "invites", {})).json();
  assert.equal((await api(contact, "contacts/accept", { code })).status, 200);
  assert.equal((await api(stranger, "contacts/accept", { code })).status, 400);
  const event = {
    id: randomUUID(),
    time: Date.now(),
    lat: null,
    lon: null,
    kind: "crash",
  };
  assert.equal((await api(owner, "incidents", event)).status, 201);
  assert.equal((await api(owner, "incidents", event)).status, 200);
  assert.equal((await (await api(contact, "inbox")).json()).length, 1);
  assert.equal((await (await api(stranger, "inbox")).json()).length, 0);
  const [partner] = await (await api(contact, "care")).json();
  assert.ok(partner.device);
  assert.equal((await (await api(stranger, "care")).json()).length, 0);
  const zone = JSON.stringify({ name: "Home", lat: 25, lon: 80, radius: 300 });
  const exit = {
    ...event,
    id: randomUUID(),
    time: event.time + 1,
    kind: "zone_exit",
    zone,
  };
  assert.equal((await api(owner, "incidents", exit)).status, 201);
  const [update] = await (await api(contact, "inbox")).json();
  assert.equal(update.owner, partner.device);
  assert.deepEqual(JSON.parse(update.zone), JSON.parse(zone));
  const [linked] = await (await api(owner, "contacts")).json();
  const fall = {
    ...event,
    id: randomUUID(),
    kind: "fall",
    targets: [linked.device],
  };
  const response = await api(owner, "incidents", fall);
  assert.equal(response.status, 201);
  assert.deepEqual((await response.json()).targets, [linked.device]);
  const retry = await api(owner, "incidents", { ...fall, targets: [] });
  assert.deepEqual((await retry.json()).targets, [linked.device]);
  const privateEvent = { ...fall, id: randomUUID(), targets: [] };
  assert.deepEqual(
    (await (await api(owner, "incidents", privateEvent)).json()).targets,
    [],
  );
  const inbox = await (await api(contact, "inbox")).json();
  assert.equal(inbox.filter((item) => item.kind === "fall").length, 1);
  assert.equal(inbox.find((item) => item.kind === "fall").id, fall.id);
  const log = (entry) => api(owner, "incidents/history", entry);
  const cancelled = { ...event, id: randomUUID(), state: "cancelled", lat: 21, lon: 70 };
  assert.equal((await api(owner, "incidents", cancelled)).status, 400);
  assert.equal((await log(cancelled)).status, 201);
  assert.equal((await log({ ...cancelled, vote: "pocket" })).status, 400);
  assert.equal((await log({ ...cancelled, vote: "normal_driving" })).status, 200);
  assert.equal((await log(cancelled)).status, 200);
  assert.equal((await log({ ...cancelled, id: event.id })).status, 409);
  assert.equal((await log({ ...fall, id: randomUUID(), state: "cancelled", vote: "bump" })).status, 201);
  const local = { ...exit, state: "local", id: randomUUID() };
  assert.equal((await log({ ...local, vote: "turn" })).status, 400);
  assert.equal((await log(local)).status, 201);
  const history = await (await api(owner, "incidents")).json();
  const feedback = history.filter(row => row.id === cancelled.id);
  assert.equal(feedback.length, 1);
  assert.equal(feedback[0].vote, "normal_driving");
  assert.equal(feedback[0].state, "cancelled");
  assert.equal(feedback[0].lat, undefined);
  assert.ok(history.some(row => row.id === local.id && row.state === "local"));
  assert.equal((await (await api(contact, "inbox")).json()).length, inbox.length);
  assert.equal((await (await api(stranger, "incidents")).json()).length, 0);
  const view = (who) => api(who, "location/view", partner);
  const share = (data) => api(owner, "location/share", data);
  const fix = { lat: 25, lon: 80, time: Date.now(), accuracy: 8 };
  assert.equal((await share({ ...linked, ...fix, lat: 91 })).status, 400);
  assert.equal((await share({ ...linked, ...fix, time: 1 })).status, 400);
  assert.equal((await share({ ...linked, ...fix })).status, 200);
  assert.deepEqual((await (await view(contact)).json()).fix, fix);
  assert.equal((await view(stranger)).status, 403);
  const boundary = JSON.parse(zone);
  await share({ ...linked, ...fix, zone: { ...boundary, share: true } });
  assert.deepEqual((await (await view(contact)).json()).fix.zone, boundary);
  await share({ ...linked, ...fix, zone: { ...boundary, share: false } });
  assert.deepEqual((await (await view(contact)).json()).fix, fix);
  await share({ stop: true });
  assert.equal((await (await view(contact)).json()).fix, null);
  await share({ ...linked, ...fix });
  await api(owner, "contacts/remove", linked);
  assert.equal((await view(contact)).status, 403);
  assert.equal((await (await api(contact, "inbox")).json()).length, 0);
});
