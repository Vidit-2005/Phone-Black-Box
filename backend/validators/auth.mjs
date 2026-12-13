export function validateCredentials(req, res, next) {
  const { email: input, password, name } = req.body ?? {};
  const email = typeof input === "string" ? input.trim().toLowerCase() : "";
  if (
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
    (name != null && typeof name !== "string") ||
    email.length > 254 ||
    typeof password !== "string" ||
    password.length < 12 ||
    password.length > 256
  ) {
    return res.status(400).json({
      error: "Enter an email and a password of 12–256 characters",
    });
  }
  req.validated = { email, password, name: name?.trim().slice(0, 80) ?? "" };
  next();
}
