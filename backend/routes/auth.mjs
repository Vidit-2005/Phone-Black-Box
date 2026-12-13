import { Router } from "express";
import { authLimit } from "../middlewares/http.mjs";
import { validateCredentials } from "../validators/auth.mjs";
import { register, login } from "../controllers/auth.mjs";
export const authRoutes = Router();
authRoutes.use(authLimit);
authRoutes.post("/register", validateCredentials, register);
authRoutes.post("/login", validateCredentials, login);
