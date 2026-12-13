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
  await incidents.updateMany(
    { owner: req.device._id },
    { $pull: { delivery: { device } } },
  );
  res.json({ ok: true });
}

export async function savePushToken(req, res) {
  const devices = req.app.locals.db.collection("devices");
  const { token } = req.validated;
  await devices.updateOne(
    { _id: req.device._id },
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
