import { randomBytes, scrypt, timingSafeEqual } from "node:crypto";
import { promisify } from "node:util";
import { digest } from "../utils/digest.mjs";

const derive = promisify(scrypt);

export async function register(req, res) {
  const devices = req.app.locals.db.collection("devices");
  const { email, password, name } = req.validated;
  const token = randomBytes(32).toString("hex");
  const salt = randomBytes(16).toString("hex");
  const hash = (await derive(password, salt, 64)).toString("hex");
  try {
    await devices.insertOne({
      _id: randomBytes(32).toString("hex"),
      email,
      name,
      salt,
      hash,
      session: digest(token),
      contacts: [],
    });
  } catch (e) {
    if (e.code === 11000)
      return res
        .status(409)
        .json({ error: "Registration unavailable for this email" });
    throw e;
  }
  res.status(201).json({ token });
}

export async function login(req, res) {
  const devices = req.app.locals.db.collection("devices");
  const { email, password } = req.validated;
  const token = randomBytes(32).toString("hex");
  const user = await devices.findOne({ email });
  const candidate = await derive(password, user?.salt ?? "unregistered", 64);
  if (!user || !timingSafeEqual(candidate, Buffer.from(user.hash, "hex")))
    return res.status(401).json({ error: "Invalid credentials" });
  await devices.updateOne(
    { _id: user._id },
    { $set: { session: digest(token) }, $unset: { pushToken: "" } },
  );
  res.status(200).json({ token });
}
