import { atlasUri } from "./atlas.mjs";
import express from "express";
import { MongoClient } from "mongodb";
import { dispatch } from "./services/push.mjs";
import { configureHttp, handleError } from "./middlewares/http.mjs";
import { authenticate } from "./middlewares/auth.mjs";
import { authRoutes } from "./routes/auth.mjs";
import { contactRoutes } from "./routes/contacts.mjs";
import { incidentRoutes } from "./routes/incidents.mjs";

const client = new MongoClient(atlasUri().href, {
  serverSelectionTimeoutMS: 5000,
});

await client.connect();
const db = client.db();
const devices = db.collection("devices");
await devices.createIndex({ email: 1 }, { unique: true, sparse: true });
await devices.createIndex({ session: 1 }, { unique: true, sparse: true });
await db
  .collection("incidents")
  .createIndex({ owner: 1, id: 1 }, { unique: true });
await db
  .collection("incidents")
  .createIndex({ expires: 1 }, { expireAfterSeconds: 0 });
await db
  .collection("invites")
  .createIndex({ expires: 1 }, { expireAfterSeconds: 0 });
await db.collection("liveLocations").createIndex({ expires: 1 }, { expireAfterSeconds: 0 });
const app = express();
app.locals.db = db;
configureHttp(app);
app.get("/health", (_, res) => res.json({ ok: true }));
app.use("/auth", authRoutes);
app.use("/v1", authenticate, contactRoutes, incidentRoutes);
app.use(handleError);
const timer = setInterval(
  () => dispatch(db).catch(() => console.error("Push dispatch unavailable")),
  10000,
);
const server = app.listen(
  Number(process.env.PORT || 8080),
  process.env.HOST || "127.0.0.1",
);
for (const sig of ["SIGINT", "SIGTERM"])
  process.once(sig, () => {
    clearInterval(timer);
    server.close(() => client.close());
  });
