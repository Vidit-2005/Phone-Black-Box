import { digest } from "../utils/digest.mjs";
import { randomBytes } from "node:crypto";
import { pushEnabled } from "../services/push.mjs";

const names = async (devices, query) => {
  const rows = await devices.find(query, { projection: { name: 1 } }).toArray();
  return rows.map(({ _id, name }) => ({
    device: _id,
    name: name || "Contact " + _id.slice(0, 6),
  }));
};

export async function createInvite(req, res) {
  const invites = req.app.locals.db.collection("invites");
  const code = randomBytes(12).toString("hex");
  await invites.replaceOne(
    { _id: req.device._id },
    { code: digest(code), expires: new Date(Date.now() + 600000) },
    { upsert: true },
  );
  res.status(201).json({ code });
}

export async function acceptInvite(req, res) {
  const invites = req.app.locals.db.collection("invites");
  const devices = req.app.locals.db.collection("devices");
  const invite = await invites.findOneAndDelete({
    code: digest(req.validated.code),
    expires: { $gt: new Date() },
    _id: { $ne: req.device._id },
  });
  if (!invite)
    return res.status(400).json({ error: "Invalid or expired invite" });
  await devices.updateOne(
    { _id: invite._id },
    { $addToSet: { contacts: req.device._id } },
  );
  res.json({ ok: true });
}

export async function listContacts(req, res) {
  const devices = req.app.locals.db.collection("devices");
  res.json(await names(devices, { _id: { $in: req.device.contacts } }));
}

export async function listCare(req, res) {
  const devices = req.app.locals.db.collection("devices");
  res.json(await names(devices, { contacts: req.device._id }));
}

export async function removeContact(req, res) {
  const devices = req.app.locals.db.collection("devices");
  const incidents = req.app.locals.db.collection("incidents");
  const device = req.validated.device;
  await devices.updateOne(
    { _id: req.device._id },
    { $pull: { contacts: device } },
  );
  await req.app.locals.db.collection("liveLocations").deleteOne({ _id: req.device._id, device });
  await incidents.updateMany(
    { owner: req.device._id },
    { $pull: { delivery: { device } } },
  );
  res.json({ ok: true });
}

export async function savePushToken(req, res) {
  const devices = req.app.locals.db.collection("devices");
  const { token } = req.validated;
  // A phone that switches accounts should only receive the current account's alerts.
  await devices.updateMany(
    { _id: { $ne: req.device._id }, pushToken: token },
    { $unset: { pushToken: "" } },
  );
  await devices.updateOne(
    { _id: req.device._id, session: req.device.session },
    { $set: { pushToken: token } },
  );
  res.json({ enabled: pushEnabled });
}

export async function inbox(req, res) {
  const devices = req.app.locals.db.collection("devices");
  const incidents = req.app.locals.db.collection("incidents");
  const owners = await devices.distinct("_id", { contacts: req.device._id });
  res.json(
    await incidents
      .find(
        { owner: { $in: owners }, "delivery.device": req.device._id },
        {
          projection: {
            _id: 0,
            id: 1,
            time: 1,
            lat: 1,
            lon: 1,
            kind: 1,
            owner: 1,
            zone: 1,
          },
        },
      )
      .sort({ time: -1 })
      .limit(100)
      .toArray(),
  );
}

// One short-lived fix per sender, addressed to a single accepted contact.
export async function shareLocation(req, res) {
  const fixes = req.app.locals.db.collection("liveLocations");
  const _id = req.device._id;
  if (req.body?.stop === true) {
    await fixes.deleteOne({ _id });
    return res.json({ ok: true });
  }
  const { device, lat, lon, time, accuracy } = req.body ?? {};
  if (!Number.isFinite(lat) || Math.abs(lat) > 90 ||
      !Number.isFinite(lon) || Math.abs(lon) > 180 ||
      !Number.isFinite(accuracy) || accuracy < 0 ||
      !Number.isSafeInteger(time) || Math.abs(Date.now() - time) > 20000)
    return res.status(400).json({ error: "A recent location is required" });
  if (!req.device.contacts.includes(device))
    return res.status(403).json({ error: "Contact is no longer linked" });
  const expires = new Date(Math.min(time, Date.now()) + 30000);
  const fix = { device, lat, lon, time, accuracy, expires };
  const zone = req.body.zone;
  if (zone?.share === true) {
    if (!Number.isFinite(zone.lat) || Math.abs(zone.lat) > 90 ||
        !Number.isFinite(zone.lon) || Math.abs(zone.lon) > 180 ||
        !Number.isFinite(zone.radius) || zone.radius < 100 || zone.radius > 100000 ||
        typeof zone.name !== "string")
      return res.status(400).json({ error: "Invalid safe zone" });
    fix.zone = { lat: zone.lat, lon: zone.lon, radius: zone.radius, name: zone.name };
  }
  await fixes.replaceOne({ _id }, fix, { upsert: true });
  res.json({ ok: true });
}

export async function readLocation(req, res) {
  const db = req.app.locals.db;
  const _id = req.validated.device;
  const device = req.device._id;
  const owner = await db.collection("devices").findOne(
    { _id, contacts: device }, { projection: { _id: 1 } },
  );
  if (!owner) return res.status(403).json({ error: "Connection unavailable" });
  const fix = await db.collection("liveLocations").findOne(
    { _id, device, expires: { $gt: new Date() } },
    { projection: { _id: 0, device: 0, expires: 0 } },
  );
  res.json({ fix });
}
