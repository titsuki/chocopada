let player, clip, slow = false, looping = false;
let cueing = false, requested = false, started = false;
let timeout;
let reportTime = false, ticker;
function stopClock() {
  if (ticker !== undefined) clearInterval(ticker);
  ticker = undefined;
}
function startClock() {
  if (!reportTime || ticker !== undefined) return;
  // Follow the actual player on slow playback, seeks and rebuffering.
  const sample = () => {
    const time = player.getCurrentTime();
    if (Number.isFinite(time)) notify({...clip, time});
  };
  sample();
  ticker = setInterval(sample, 50);
}
function waitForPlayer() {
  clearTimeout(timeout);
  timeout = setTimeout(() => fail("offline"), 15000);
}
waitForPlayer();

function fail(reason) {
  stopClock();
  clearTimeout(timeout);
  cueing = false;
  requested = false;
  started = false;
  looping = false;
  notify(reason);
}
function prepare(videoId, startSeconds, endSeconds, playNow = false, atSlowSpeed = false, showFocus = false) {
  stopClock();
  reportTime = showFocus;
  requested = false;
  started = false;
  looping = false;
  slow = false;
  clip = {videoId, startSeconds, endSeconds};
  // A pending cue can override a load issued immediately afterwards.
  cueing = !playNow;
  if (playNow) replay(atSlowSpeed);
  else {
    if (reportTime) notify("reset");
    player.cueVideoById(clip);
  }
}
function replay(atSlowSpeed) {
  stopClock();
  if (reportTime) notify("reset");
  started = false;
  requested = true;
  slow = atSlowSpeed;
  if (!cueing) player.loadVideoById(clip);
}
function pause() {
  stopClock();
  requested = false;
  started = false;
  looping = false;
  if (player && player.pauseVideo) player.pauseVideo();
}
function onYouTubeIframeAPIReady() {
  waitForPlayer();
  player = new YT.Player("player", {
    width: "100%", height: "100%",
    // Use ChocoPada's playback buttons to keep the video's captions visible.
    playerVars: {playsinline: 1, controls: 0, origin: new URL(document.baseURI).origin},
    events: {
      onReady() {
        clearTimeout(timeout);
        notify("ready");
      },
      onStateChange(event) {
        if (event.data !== YT.PlayerState.PLAYING) stopClock();
        // A user may tap play before an asynchronous cue has completed.
        if (event.data === YT.PlayerState.CUED) {
          cueing = false;
          if (requested) player.playVideo();
        }
        if (event.data === YT.PlayerState.PLAYING) {
          cueing = false;
          started = true;
          notify("playing");
          startClock();
          // Some players retain the previous clip's rate, others reset it.
          if (slow) {
            const rates = player.getAvailablePlaybackRates();
            const rate = rates.includes(0.75) ? 0.75 : rates.filter(r => r < 1).pop();
            if (rate) player.setPlaybackRate(rate);
            else notify("normal");
          } else if (requested && player.getPlaybackRate() !== 1) {
            player.setPlaybackRate(1);
          }
          requested = false;
          slow = false;
        }
        // Cueing the next question may emit ENDED for the preceding clip.
        if (event.data === YT.PlayerState.ENDED && started) {
          started = false;
          if (looping) replay(player.getPlaybackRate() < 1);
          else notify("ended");
        }
      },
      onAutoplayBlocked() { fail("blocked"); },
      onError(event) { fail(String(event.data)); }
    }
  });
}
