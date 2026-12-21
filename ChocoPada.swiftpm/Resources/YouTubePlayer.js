let player, clip, slow = false, looping = false;
let cueing = false, requested = false, started = false;
let timeout;
function waitForPlayer() {
  clearTimeout(timeout);
  timeout = setTimeout(() => fail("offline"), 15000);
}
waitForPlayer();

function fail(reason) {
  clearTimeout(timeout);
  cueing = false;
  requested = false;
  started = false;
  looping = false;
  notify(reason);
}
function prepare(videoId, startSeconds, endSeconds, playNow = false, atSlowSpeed = false) {
  requested = false;
  started = false;
  looping = false;
  slow = false;
  clip = {videoId, startSeconds, endSeconds};
  // A pending cue can override a load issued immediately afterwards.
  cueing = !playNow;
  if (playNow) replay(atSlowSpeed);
  else player.cueVideoById(clip);
}
function replay(atSlowSpeed) {
  started = false;
  requested = true;
  slow = atSlowSpeed;
  if (!cueing) player.loadVideoById(clip);
}
function pause() {
  requested = false;
  started = false;
  looping = false;
  if (player && player.pauseVideo) player.pauseVideo();
}
function onYouTubeIframeAPIReady() {
  waitForPlayer();
  player = new YT.Player("player", {
    width: "100%", height: "100%",
    playerVars: {playsinline: 1, origin: new URL(document.baseURI).origin},
    events: {
      onReady() {
        clearTimeout(timeout);
        notify("ready");
      },
      onStateChange(event) {
        // A user may tap play before an asynchronous cue has completed.
        if (event.data === YT.PlayerState.CUED) {
          cueing = false;
          if (requested) player.playVideo();
        }
        if (event.data === YT.PlayerState.PLAYING) {
          cueing = false;
          started = true;
          notify("playing");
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
