export function validateIncident(req, res, next) {
  const { id, time, lat, lon, kind = "crash" } = req.body || {};
  if (
    typeof id !== "string" ||
    !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(id) ||
    !Number.isSafeInteger(time) ||
    time <= 0 ||
    !(
      (lat == null && lon == null) ||
      (Number.isFinite(lat) &&
        Math.abs(lat) <= 90 &&
        Number.isFinite(lon) &&
        Math.abs(lon) <= 180)
    ) ||
    !["crash", "fall", "zone_entry", "zone_exit"].includes(kind) ||
    (req.body.targets !== undefined &&
      (!Array.isArray(req.body.targets) ||
        req.body.targets.some(
          (device) =>
            typeof device !== "string" || !/^[a-f0-9]{64}$/.test(device),
        )))
  ) {
    return res.status(400).json({ error: "Invalid incident" });
  }
  let zone = null;
  if (kind.startsWith("zone_") && req.body.zone != null) {
    try {
      if (typeof req.body.zone !== "string")
        return res.status(400).json({ error: "Invalid zone" });
      const area = JSON.parse(req.body.zone);
      if (
        typeof area.name !== "string" ||
        !area.name.trim() ||
        area.name.length > 120 ||
        !Number.isFinite(area.lat) ||
        Math.abs(area.lat) > 90 ||
        !Number.isFinite(area.lon) ||
        Math.abs(area.lon) > 180 ||
        !Number.isFinite(area.radius) ||
        area.radius < 100 ||
        area.radius > 100000
      )
        return res.status(400).json({ error: "Invalid zone" });
      const { name, lat, lon, radius } = area;
      zone = JSON.stringify({ name, lat, lon, radius });
    } catch {
      return res.status(400).json({ error: "Invalid zone" });
    }
  }
  req.validated = { id, time, lat, lon, kind, zone, targets: req.body.targets };
  next();
}

const classes = new Set([
  "crash", "near_miss", "normal_driving", "braking", "hard_braking",
  "turn", "sharp_turn", "bump", "pothole",
]);

export function validateHistory(req, res, next) {
  const { state, vote } = req.body;
  const { kind } = req.validated;
  const cancelled = state === "cancelled" && ["crash", "fall"].includes(kind);
  const privateZone = state === "local" && kind.startsWith("zone_");
  if ((!cancelled && !privateZone) ||
      (vote != null && (!cancelled || !classes.has(vote)))) {
    return res.status(400).json({ error: "Invalid history entry or vote" });
  }
  Object.assign(req.validated, { state, vote });
  next();
}
