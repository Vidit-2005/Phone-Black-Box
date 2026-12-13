import { Router } from "express";
import * as contacts from "../controllers/contacts.mjs";
import {
  validateInvite,
  validateDevice,
  validatePush,
} from "../validators/contacts.mjs";
export const contactRoutes = Router();
contactRoutes.post("/invites", contacts.createInvite);
contactRoutes.post("/contacts/accept", validateInvite, contacts.acceptInvite);
contactRoutes.get("/contacts", contacts.listContacts);
contactRoutes.get("/care", contacts.listCare);
contactRoutes.post("/contacts/remove", validateDevice, contacts.removeContact);
contactRoutes.post("/push", validatePush, contacts.savePushToken);
contactRoutes.get("/inbox", contacts.inbox);
contactRoutes.post("/location/share", contacts.shareLocation);
contactRoutes.post("/location/view", validateDevice, contacts.readLocation);
