export async function listIncidents(req, res) {
  const db = req.app.locals.db;
  res.json(
    await db
      .collection("incidents")
      .find(
        { owner: req.device._id },
        { projection: { _id: 0, id: 1, time: 1, lat: 1, lon: 1, kind: 1 } },
      )
      .sort({ time: -1 })
      .limit(100)
      .toArray(),
  );
}

export async function createIncident(req, res) {
  const db = req.app.locals.db;
  const owner = req.device._id;
  const { id, time, lat, lon, kind, zone } = req.validated; // Limit delayed alerts to contacts present both at check-in and at upload.
  const targets = new Set(req.validated.targets ?? req.device.contacts);
  const delivery = req.device.contacts
    .filter((device) => targets.has(device))
    .map((device) => ({
      device,
      state: "pending",
    }));
  const result = await db.collection("incidents").updateOne(
    { owner, id },
    {
      $setOnInsert: {
        owner,
        id,
        time,
        lat,
        lon,
        kind,
        delivery,
        zone,
        expires: new Date(Date.now() + 90 * 86400000),
      },
    },
    { upsert: true },
  );
  const saved = result.upsertedCount
    ? delivery
    : ((
      await db
        .collection("incidents")
        .findOne({ owner, id }, { projection: { delivery: 1 } })
    )?.delivery ?? []);
  res.status(result.upsertedCount ? 201 : 200).json({
    id,
    status: "stored",
    targets: saved.map(({ device }) => device),
  });
}
