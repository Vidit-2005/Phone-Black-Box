import { digest } from "../utils/digest.mjs";
export async function authenticate(req, res, next) {
  const db = req.app.locals.db;
  const token = /^Bearer ([a-f0-9]{64})$/.exec(req.get("authorization") || "");
  req.device =
    token &&
    (await db.collection("devices").findOne({
      session: digest(token[1]),
    }));
  if (!req.device)
    return res.status(401).json({ error: "Pair this device first" });
  next();
}
