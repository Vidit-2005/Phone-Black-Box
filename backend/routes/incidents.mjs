import { Router } from "express";
import { validateIncident, validateHistory } from "../validators/incidents.mjs";
import { listIncidents, createIncident, saveHistory } from "../controllers/incidents.mjs";
export const incidentRoutes = Router();
incidentRoutes.get("/incidents", listIncidents);
incidentRoutes.post("/incidents", validateIncident, createIncident);
incidentRoutes.post("/incidents/history", validateIncident, validateHistory, saveHistory);
