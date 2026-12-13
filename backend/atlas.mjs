import { readFileSync } from "node:fs";
import { parseEnv } from "node:util";

export function atlasUri() {
  const uri = process.env.MONGODB_URI ??
    parseEnv(readFileSync(new URL("./.env", import.meta.url), "utf8")).MONGODB_URI;
  const url = URL.parse(uri);
  if (url?.protocol !== "mongodb+srv:" || !url.hostname.endsWith(".mongodb.net")) {
    throw new Error("Set a MongoDB Atlas MONGODB_URI in backend/.env or the environment");
  }
  if (!url.pathname || url.pathname === "/") url.pathname = "/phone_black_box";
  return url;
}
