import { initializeApp, applicationDefault } from "firebase-admin/app";
import { getMessaging } from "firebase-admin/messaging";
const push = process.env.GOOGLE_APPLICATION_CREDENTIALS
  ? getMessaging(initializeApp({ projectId: "phone-black-box-eed88", credential: applicationDefault() }))
  : null;

export const pushEnabled = Boolean(push);
let busy = false;
export async function dispatch(db, sender = push) {
  if (!sender || busy) return;
  busy = true;
  try {
    const incidents = db.collection("incidents"),
      devices = db.collection("devices");
    for await (const event of incidents.find({ "delivery.state": "pending" })) {
      const owner = await devices.findOne({ _id: event.owner });
      for (const recipient of event.delivery.filter(
        (d) => d.state === "pending" && owner?.contacts.includes(d.device),
      )) {
        const target = await devices.findOne({ _id: recipient.device });
        if (!target?.pushToken) continue;
        try {
          await sender.send({
            token: target.pushToken,
            ...(event.kind === "zone_exit" ? { data: { kind: "zone_exit" } } : {}),
            android: {
              priority: "high",
              notification: { channelId: "shared_events", tag: String(event._id) },
            },
            notification: {
              title: "Phone Black Box",
              body: event.kind === "zone_exit"
                ? "A linked contact left their safe zone. Open Inbox for details."
                : "A trusted contact has shared an event. Open Inbox for details.",
            },
          });
          await incidents.updateOne(
            { _id: event._id, "delivery.device": recipient.device },
            { $set: { "delivery.$.state": "provider_accepted" } },
          );
        } catch (e) {
          if (["messaging/registration-token-not-registered", "messaging/invalid-registration-token"].includes(e.code))
            await devices.updateOne(
              { _id: target._id, pushToken: target.pushToken },
              { $unset: { pushToken: "" } },
            );
        }
      }
    }
  } finally {
    busy = false;
  }
}
