import test from "node:test";
import assert from "node:assert/strict";
import { dispatch } from "./services/push.mjs";

function fixture() {
  const writes = [];
  const event = {
    _id: "incident", owner: "owner", lat: 21, lon: 72,
    delivery: [
      { device: "linked", state: "pending" },
      { device: "removed", state: "pending" },
      { device: "sent", state: "provider_accepted" },
    ],
  };
  const db = {
    collection: name => ({
      find: () => [event],
      findOne: ({ _id }) => _id === "owner"
        ? { contacts: ["linked", "sent"] }
        : { _id, pushToken: _id },
      updateOne: (query, update) => writes.push({ name, query, update }),
    }),
  };
  return { db, writes, event };
}

test("only pending linked recipients get a generic notification", async () => {
  const { db, writes } = fixture();
  const sent = [];
  await dispatch(db, { send: message => sent.push(message) });
  assert.deepEqual(sent.map(m => m.token), ["linked"]);
  assert.equal(sent[0].android.notification.channelId, "shared_events");
  assert.equal(sent[0].data, undefined);
  assert.equal(writes[0].update.$set["delivery.$.state"], "provider_accepted");
});

test("transient failures stay pending and invalid tokens are removed conditionally", async () => {
  const { db, writes } = fixture();
  for (const code of ["messaging/server-unavailable", "messaging/registration-token-not-registered"]) {
    await dispatch(db, { send() { throw Object.assign(new Error(), { code }); } });
  }
  assert.deepEqual(writes, [{
    name: "devices", query: { _id: "linked", pushToken: "linked" },
    update: { $unset: { pushToken: "" } },
  }]);
});

test("exit alerts reach all current linked recipients without location data", async () => {
  const { db, event, writes } = fixture();
  event.kind = "zone_exit";
  event.zone = "Private address";
  event.delivery[2].state = "pending";
  const sent = [];
  await dispatch(db, { send: message => sent.push(message) });
  assert.deepEqual(sent.map(m => m.token), ["linked", "sent"]);
  for (const message of sent) {
    assert.deepEqual(message.data, { kind: "zone_exit" });
    assert.match(message.notification.body, /left their safe zone/);
    assert.ok(!JSON.stringify(message).includes(event.zone));
  }
  assert.equal(writes.length, 2);
});
