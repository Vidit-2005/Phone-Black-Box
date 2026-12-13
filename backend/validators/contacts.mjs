function validateField(field, valid, error) {
  return (req, res, next) => {
    const value = req.body?.[field];
    if (typeof value !== "string" || !valid(value))
      return res.status(400).json({ error });
    req.validated = { [field]: value };
    next();
  };
}
export const validateInvite = validateField(
  "code",
  (code) => /^[a-f0-9]{24}$/.test(code),
  "Invalid or expired invite",
);
export const validateDevice = validateField(
  "device",
  (device) => /^[a-f0-9]{64}$/.test(device),
  "Invalid device",
);
export const validatePush = validateField(
  "token",
  (token) => token.trim().length >= 16 && token.length <= 2048,
  "Invalid push token",
);
