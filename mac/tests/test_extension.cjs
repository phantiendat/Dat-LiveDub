// Mock Chromium service worker contract; does not launch a real browser.
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");
const dir = path.resolve(__dirname, "../extension");
const manifest = JSON.parse(fs.readFileSync(path.join(dir, "manifest.json"), "utf8"));
assert.equal(manifest.name, "Dat-LiveDub Companion");
assert.equal(manifest.manifest_version, 3);
assert.deepEqual(manifest.host_permissions, ["http://127.0.0.1/*"]);
let app = "TA-LiveDub";
let paired = false;
let token = "";
let called = [];
const ctx = vm.createContext({
  chrome: {
    storage: {local: {get: async () => ({token}), set: async (v) => {token = v.token;}}},
    runtime: {id: "a".repeat(32), onConnect: {addListener() {}}, onMessage: {addListener() {}}}
  },
  fetch: async (url, req) => {
    called.push({url, req});
    assert.ok(url.startsWith("http://127.0.0.1:38601/"));
    if (url.endsWith("/v1/hello")) return {status: 200, json: async () => ({app, paired})};
    if (url.endsWith("/v1/pair")) {
      assert.equal(JSON.parse(req.body).extId, "a".repeat(32));
      paired = true;
      return {status: 200, json: async () => ({token: "local-pair-token"})};
    }
    throw Error(url);
  },
  setTimeout, clearTimeout,
});
vm.runInContext(fs.readFileSync(path.join(dir, "background.js"), "utf8"), ctx);
(async () => {
  assert.equal((await ctx.liveDub.hello()).online, false, "original app not accepted");
  assert.equal((await ctx.liveDub.pair()).ok, false, "refuse pairing with wrong product");
  assert.equal(called.filter(x => x.url.endsWith("/v1/pair")).length, 0);
  app = "Dat-LiveDub";
  assert.equal((await ctx.liveDub.hello()).online, true);
  assert.equal((await ctx.liveDub.pair()).ok, true);
  assert.equal(token, "local-pair-token");
  assert.equal((await ctx.liveDub.hello()).paired, true);
  assert.equal(called.at(-1).req.headers["X-Dub-Token"], token);
  console.log("PASS: extension port, identity check, pairing, token");
})().catch(err => { console.error(err); process.exitCode = 1; });
