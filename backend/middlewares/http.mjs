import express from "express";
import { rateLimit } from "express-rate-limit";

export function configureHttp(app) {
  app.disable("x-powered-by");
  app.use(
    rateLimit({
      windowMs: 60000,
      limit: 120,
      standardHeaders: "draft-7",
      legacyHeaders: false,
    }),
  );

  app.use(express.json({ limit: "4kb" }));
  app.use((req, res, next) => {
    res.set("Cache-Control", "no-store");
    res.on("finish", () =>
      console.log(
        JSON.stringify({
          method: req.method,
          status: res.statusCode,
          route: req.route?.path ?? "other",
        }),
      ),
    );
    next();
  });
}

export const authLimit = rateLimit({
  windowMs: 600000,
  limit: 15,
  legacyHeaders: false,
  standardHeaders: "draft-7",
});

export const handleError = (err, req, res, next) => {
  const code = err.status || 500;
  res
    .status(code)
    .json({ error: code < 500 ? "Invalid request" : "Server unavailable" });
};
