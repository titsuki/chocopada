// Exercise the actual embedded page without contacting YouTube.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const script = fs.readFileSync("ChocoPada.swiftpm/Resources/YouTubePlayer.js", "utf8");
const messages = [], loads = [], ticks = new Set();
let seconds = 0;
let events, rate, cued, paused, starts = 0;
const context = vm.createContext({
    URL, document: {baseURI: "https://app.chocopada.pencil.local/"},
    notify: value => messages.push(value),
    setTimeout, clearTimeout,
    setInterval(fn) { ticks.add(fn); return fn; },
    clearInterval(fn) { ticks.delete(fn); },
    YT: {
        PlayerState: {PLAYING: 1, ENDED: 0, CUED: 5},
        Player: class {
            constructor(id, options) {
                assert.equal(options.playerVars.controls, 0);
                assert.equal(options.playerVars.playsinline, 1);
                events = options.events;
            }
            cueVideoById(clip) { cued = clip; }
            loadVideoById(clip) { loads.push(clip); rate = 1; }
            playVideo() { starts++; }
            pauseVideo() { paused = true; }
            getAvailablePlaybackRates() { return [0.5, 0.75, 1]; }
            setPlaybackRate(value) { rate = value; }
            getPlaybackRate() { return rate; }
            getCurrentTime() { return seconds; }
        }
    }
});
const run = code => vm.runInContext(code, context);
run(script);
run("onYouTubeIframeAPIReady()");
events.onReady();
assert.equal(messages.pop(), "ready");
run("prepare('Abc_123-XyZ', 12.25, 15.8)");
assert.deepEqual({...cued}, {videoId: "Abc_123-XyZ", startSeconds: 12.25, endSeconds: 15.8});
assert.equal(loads.length, 0);
events.onStateChange({data: 5});
assert.equal(starts, 0);
run("looping = true; replay(true)");
events.onStateChange({data: 1});
assert.equal(rate, 0.75);
events.onStateChange({data: 0});
events.onStateChange({data: 1});
assert.equal(rate, 0.75);
assert.deepEqual(loads, [cued, cued]);
run("pause()");
events.onStateChange({data: 0});
assert.ok(paused);
assert.equal(loads.length, 2);
run("prepare('XyZ_123-Abc', 0, 2); looping = true; replay(true)");
rate = 1;
events.onStateChange({data: 0}); // Stale ENDED during the new cue.
assert.equal(loads.length, 2);
events.onStateChange({data: 5});
assert.equal(starts, 1);
events.onStateChange({data: 1});
assert.equal(rate, 0.75);
run("replay(false)");
rate = 0.75; // The player can retain the previous speed across loads.
events.onStateChange({data: 1});
assert.equal(rate, 1);
assert.equal(loads.at(-1).videoId, "XyZ_123-Abc");
run("looping = true");
events.onError({data: 150});
assert.equal(messages.pop(), "150");
assert.equal(run("looping"), false);
events.onAutoplayBlocked();
assert.equal(messages.pop(), "blocked");
const previousCue = cued;
run("prepare('Abc_123-XyZ', 3.35, 6.35, true, true)");
assert.equal(cued, previousCue);
assert.equal(loads.at(-1).startSeconds, 3.35);
events.onStateChange({data: 1});
assert.equal(rate, 0.75);
console.log("OK: YouTube cue, replay, slow loop, pause, clip change and errors");
assert.equal(ticks.size, 0);
run("prepare('Abc_123-XyZ', 12.25, 15.8, true, true, true)");
seconds = 12.25;
events.onStateChange({data: 1});
assert.equal(rate, 0.75);
assert.equal(ticks.size, 1);
seconds = 13.375;
for (const tick of ticks) tick();
assert.deepEqual({...messages.at(-1)}, {videoId: "Abc_123-XyZ", startSeconds: 12.25, endSeconds: 15.8, time: seconds});
events.onStateChange({data: 3}); // buffering
assert.equal(ticks.size, 0);
events.onStateChange({data: 1});
run("looping = true");
events.onStateChange({data: 0});
assert.equal(ticks.size, 0);
assert.equal(messages.at(-1), "reset");
seconds = 12.25;
events.onStateChange({data: 1});
assert.equal(messages.at(-1).time, 12.25);
run("pause()");
assert.equal(ticks.size, 0);
run("replay(false)");
events.onStateChange({data: 1});
assert.equal(ticks.size, 1);
run("prepare('XyZ_123-Abc', 1, 3)");
assert.equal(ticks.size, 0);
console.log("OK: playback clock follows media time and stops on buffering, pause and clip changes");
