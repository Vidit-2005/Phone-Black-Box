import { Router } from "express";
import { validateIncident } from "../validators/incidents.mjs";
import { listIncidents, createIncident } from "../controllers/incidents.mjs";
export const incidentRoutes = Router();
incidentRoutes.get("/incidents", listIncidents);
incidentRoutes.post("/incidents", validateIncident, createIncident);
