import test from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import Database from "better-sqlite3";
import request from "supertest";
import { createApp } from "../server/app.js";

test("story token can only create or reuse a fixed story mapping", async (t) => {
  const db = new Database(":memory:");
  t.after(() => db.close());
  db.exec("CREATE TABLE mappings (code TEXT UNIQUE COLLATE NOCASE, target_url TEXT, enabled INTEGER DEFAULT 1)");
  const token = crypto.randomBytes(32).toString("hex");
  const api = request(createApp({
    db, sessionSecret: "test", publicBaseUrl: "https://l.cnhalo.com",
    susuTokenHash: crypto.createHash("sha256").update(token).digest("hex"),
  }));
  const path = "/api/integrations/susu/stories";
  const storyId = "c" + "a".repeat(24);
  const auth = { Authorization: "Bearer " + token };
  await api.post(path).send({ storyId }).expect(401);
  await api.post(path).set("Authorization", "Bearer " + "0".repeat(64)).send({ storyId }).expect(401);
  await api.post(path).set(auth).send({ storyId, targetUrl: "https://example.org" }).expect(400);
  await api.post(path).set(auth).send({ storyId: "../" }).expect(400);
  await api.get("/api/mappings").set(auth).expect(401);
  await api.delete("/api/mappings/1").set(auth).expect(401);
  const first = await api.post(path).set(auth).send({ storyId }).expect(201);
  assert.match(first.body.shortUrl, /^https:\/\/l\.cnhalo\.com\/r\/susu-[0-9a-f]{12}$/);
  await api.post(path).set(auth).send({ storyId }).expect(200, first.body);
  assert.equal(db.prepare("SELECT target_url FROM mappings").get().target_url,
    "https://susu-time-machine.cnhalo.com/stories/" + storyId);
  db.exec("UPDATE mappings SET enabled=0");
  await api.post(path).set(auth).send({ storyId }).expect(409);
  db.exec("UPDATE mappings SET enabled=1,target_url='https://example.org'");
  await api.post(path).set(auth).send({ storyId }).expect(409);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM mappings").get().n, 1);
});
