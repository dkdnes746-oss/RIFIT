export function mountRolePreview() {
  const preview = document.querySelector('[data-role-preview]');
  const header = document.querySelector('.site-header');
  const stage = preview.querySelector('#role-demo-window');
  const demo = stage.querySelector('.role-demo');
  const open = preview.querySelector('[data-demo-open]');
  const close = demo.querySelector('[data-demo-close]');
  const videos = new Map(Array.from(preview.querySelectorAll('[data-demo-video]'), (video) => [video.dataset.demoVideo, video]));
  const label = demo.querySelector('#role-demo-label');
  const toggle = preview.querySelector('[data-demo-toggle]');
  const replay = preview.querySelector('[data-demo-replay]');
  const mobileMedia = matchMedia('(max-width: 680px)');
  let visibleRole = 'buyer';
  let demoVisible = false;
  let resumeOnReveal = true;
  let touchStart;
  let touchHandled = false;

  function activeVideo() {
    return videos.get(visibleRole);
  }

  function updateControls() {
    const video = activeVideo();
    toggle.textContent = video.paused || video.ended ? '재생' : '일시정지';
  }

  function play(video) {
    video.play().catch(updateControls);
  }

  function showRole(role) {
    if (visibleRole === role) return;
    const previous = activeVideo();
    previous.pause();
    visibleRole = role;
    const next = activeVideo();
    for (const [key, video] of videos) {
      video.classList.toggle('is-visible', role === key);
      video.setAttribute('aria-hidden', String(role !== key));
    }
    label.textContent = role === 'buyer' ? '사용기업 시연' : '공급기업 시연';
    resumeOnReveal = true;
    if (next.src) next.currentTime = 0;
    if (demoVisible) play(next);
    updateControls();
  }

  function loadSources() {
    const active = activeVideo();
    const resume = demoVisible && !active.paused && !active.ended;
    const time = active.currentTime;
    for (const video of videos.values()) {
      const source = mobileMedia.matches ? video.dataset.mobile : video.dataset.desktop;
      const version = video.dataset.demoVideo === 'buyer' ? 'centered-table' : 'smooth-pointer';
      video.pause();
      video.muted = true;
      video.poster = `./assets/onboarding-tour/${source}.webp?v=${version}`;
      video.src = `./assets/onboarding-tour/${source}.mp4?v=${version}`;
    }
    active.currentTime = time;
    if (resume) play(active);
    updateControls();
  }

  function revealDemo() {
    if (demoVisible) return;
    demoVisible = true;
    document.documentElement.classList.add('role-demo-scroll-locked');
    stage.classList.add('is-open');
    demo.classList.remove('is-waiting');
    demo.inert = false;
    open.setAttribute('aria-expanded', 'true');
    preview.dispatchEvent(new CustomEvent('refit-demo-visibility', { detail: true }));
    if (!activeVideo().src) loadSources();
    if (resumeOnReveal) play(activeVideo());
  }

  function hideDemo() {
    if (!demoVisible) return;
    demoVisible = false;
    const video = activeVideo();
    resumeOnReveal = !video.paused && !video.ended;
    video.pause();
    if (demo.contains(document.activeElement)) open.focus({ preventScroll: true });
    document.documentElement.classList.remove('role-demo-scroll-locked');
    stage.classList.remove('is-open');
    demo.classList.add('is-waiting');
    demo.inert = true;
    open.setAttribute('aria-expanded', 'false');
    preview.dispatchEvent(new CustomEvent('refit-demo-visibility', { detail: false }));
  }

  function handleScrollIntent(event, delta) {
    if (!demoVisible || event.defaultPrevented || !event.cancelable || !delta) return false;
    event.preventDefault();
    if (delta < 0) hideDemo();
    return true;
  }

  function measureHeader() {
    preview.style.setProperty('--role-header-height', `${header.offsetHeight}px`);
  }

  open.addEventListener('click', () => {
    revealDemo();
    close.focus({ preventScroll: true });
  });
  close.addEventListener('click', hideDemo);
  window.addEventListener('wheel', event => {
    if (!event.ctrlKey && Math.abs(event.deltaY) > Math.abs(event.deltaX)) handleScrollIntent(event, event.deltaY);
  }, { passive: false });
  window.addEventListener('touchstart', event => {
    touchStart = event.touches.length === 1 ? event.touches[0] : undefined;
    touchHandled = false;
  }, { passive: true });
  window.addEventListener('touchmove', event => {
    if (!touchStart || event.touches.length !== 1 || !event.cancelable) return;
    if (touchHandled) {
      event.preventDefault();
      return;
    }
    const touch = event.touches[0];
    const delta = touchStart.clientY - touch.clientY;
    if (Math.abs(delta) >= 3 && Math.abs(delta) > Math.abs(touchStart.clientX - touch.clientX)) {
      touchHandled = handleScrollIntent(event, delta);
    }
  }, { passive: false });
  window.addEventListener('keydown', event => {
    if (event.key === 'Escape' && demoVisible) {
      hideDemo();
      return;
    }
    const focused = document.activeElement;
    if (event.ctrlKey || event.metaKey || event.altKey || focused?.closest('input, textarea, select, [contenteditable]')) return;
    if (event.key === ' ' && !focused?.closest('button, a')) handleScrollIntent(event, event.shiftKey ? -1 : 1);
    if (['ArrowDown', 'PageDown'].includes(event.key)) handleScrollIntent(event, 1);
    if (['ArrowUp', 'PageUp', 'Home'].includes(event.key)) handleScrollIntent(event, -1);
  });
  document.addEventListener('click', event => {
    const anchor = event.target.closest('a[href^="#"]');
    if (!anchor) return;
    hideDemo();
  });
  for (const video of videos.values()) {
    for (const event of ['play', 'pause', 'ended']) video.addEventListener(event, updateControls);
  }
  toggle.addEventListener('click', () => {
    const video = activeVideo();
    if (video.paused || video.ended) {
      if (video.ended) video.currentTime = 0;
      play(video);
    } else {
      video.pause();
    }
  });
  replay.addEventListener('click', () => {
    const video = activeVideo();
    video.currentTime = 0;
    play(video);
  });
  mobileMedia.addEventListener('change', () => {
    if (activeVideo().src) loadSources();
  });
  new ResizeObserver(measureHeader).observe(header);
  measureHeader();
  if (location.hash === '#role-demo-window') revealDemo();
  return showRole;
}
