const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../mac/extension/yt-page.js'), 'utf8');
const video = { getBoundingClientRect: () => ({left: 0, top: 0, right: 100, bottom: 100}), closest: () => player };
const player = { querySelector: () => video };
const reel = { querySelector: () => player };
const doc = {
  querySelectorAll: () => [video],
  getElementById: () => player,
  querySelector: () => reel,
};
const context = vm.createContext({ URL, innerWidth: 1000, innerHeight: 1000, document: doc, location: { href: 'https://www.youtube.com/watch?v=abc' } });
vm.runInContext(source, context);
assert.equal(context.LiveDubPage.videoId(), 'abc');
assert.equal(context.LiveDubPage.isShort(), false);
assert.equal(context.LiveDubPage.video(), video);
context.location.href = 'https://www.youtube.com/shorts/xyz?feature=share';
assert.equal(context.LiveDubPage.videoId(), 'xyz');
assert.equal(context.LiveDubPage.isShort(), true);
assert.equal(context.LiveDubPage.player(), player);
assert.equal(context.LiveDubPage.video(), video);
context.location.href = 'https://www.youtube.com/shorts/next';
assert.equal(context.LiveDubPage.videoId(), 'next');
doc.querySelector = () => null;
doc.querySelectorAll = () => [];
assert.equal(context.LiveDubPage.video(), null);
context.location.href = 'https://www.youtube.com/feed/subscriptions';
assert.equal(context.LiveDubPage.videoId(), '');
console.log('YouTube page selection tests passed');
