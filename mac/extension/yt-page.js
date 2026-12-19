// Shared DOM selection for the page hook and the isolated content script.
globalThis.LiveDubPage = (() => {
  const url = () => new URL(location.href);
  const isShort = () => /^\/shorts\/[^/]+/.test(url().pathname);
  function videoId() {
    const u = url();
    if (isShort()) return u.pathname.split('/')[2] || '';
    return u.pathname === '/watch' ? u.searchParams.get('v') || '' : '';
  }
  function shortVideo() {
    let best = null, area = 0;
    for (const video of document.querySelectorAll('video')) {
      const r = video.getBoundingClientRect();
      const width = Math.max(0, Math.min(r.right, innerWidth) - Math.max(r.left, 0));
      const height = Math.max(0, Math.min(r.bottom, innerHeight) - Math.max(r.top, 0));
      if (width * height > area) { best = video; area = width * height; }
    }
    return best;
  }
  function reel() {
    return document.querySelector('ytd-reel-video-renderer[is-active], ytd-reel-video-renderer[active]') ||
      shortVideo()?.closest('ytd-reel-video-renderer, ytd-shorts') || null;
  }
  function player() {
    if (!isShort()) return document.getElementById('movie_player');
    const video = shortVideo();
    return video?.closest('.html5-video-player, #movie_player, #shorts-player') || reel();
  }
  function video() {
    if (isShort()) return shortVideo();
    return player()?.querySelector('video.html5-main-video, video') || null;
  }
  return { isShort, videoId, reel, player, video };
})();
