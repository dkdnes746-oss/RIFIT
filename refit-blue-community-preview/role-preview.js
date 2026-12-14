export function mountRolePreview() {
  const preview = document.querySelector('[data-role-preview]');
  const header = document.querySelector('.site-header');
  const opening = preview.querySelector('.role-opening');
  const stage = preview.querySelector('#role-demo-window');
  const demo = stage.querySelector('.role-demo');
  const open = preview.querySelector('[data-demo-open]');
  const close = demo.querySelector('[data-demo-close]');
  const choices = Array.from(preview.querySelectorAll('[data-demo-choice]'));
  const videos = new Map(Array.from(preview.querySelectorAll('[data-demo-video]'), (video) => [video.dataset.demoVideo, video]));
  const rail = preview.querySelector('[data-demo-rail]');
  const railSvg = rail.querySelector('svg');
  const track = rail.querySelector('.role-rail-track');
  const trail = rail.querySelector('.role-rail-trail');
  const point = rail.querySelector('.role-rail-point');
  const label = demo.querySelector('#role-demo-label');
  const toggle = preview.querySelector('[data-demo-toggle]');
  const replay = preview.querySelector('[data-demo-replay]');
  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  const mobileMedia = matchMedia('(max-width: 680px)');
  let selected = 'buyer';
  let visibleRole = 'buyer';
  let demoVisible = false;
  let resumeOnReveal = true;
  let previousScrollY = Math.max(0, window.scrollY);
  let scrollRun = 0;
  let autoRevealBlocked = false;
  const roleTravelDuration = 1180;
  const loopTravelDuration = 2450;
  let travelFrame = 0;
  let travelPosition = 0;
  let trackLength = 0;
  let railInView = false;

  function drawTravel() {
    const position = track.getPointAtLength(trackLength * travelPosition);
    point.setAttribute('transform', `translate(${position.x} ${position.y})`);
    const trailDistance = Math.min(24 / trackLength, 0.23);
    const trailEnd = selected === 'buyer'
      ? Math.max(0, travelPosition - trailDistance)
      : Math.min(1, travelPosition + trailDistance);
    trail.style.strokeDasharray = `${Math.abs(travelPosition - trailEnd)} 1`;
    trail.style.strokeDashoffset = -Math.min(travelPosition, trailEnd);
  }

  function placeRail() {
    const { width, height } = rail.getBoundingClientRect();
    if (width === 0 || height === 0) return;
    const centerY = height / 2;
    const halfStep = Math.min(14, width / 8);
    const upperY = centerY - halfStep;
    const lowerY = centerY + halfStep;
    const upperX = width / 2 - halfStep;
    const lowerX = width / 2 + halfStep;
    const corner = Math.min(12, halfStep * 0.9);
    const diagonal = corner / Math.SQRT2;
    const path = [
      `M 0 ${upperY}`,
      `L ${upperX - corner} ${upperY}`,
      `Q ${upperX} ${upperY} ${upperX + diagonal} ${upperY + diagonal}`,
      `L ${lowerX - diagonal} ${lowerY - diagonal}`,
      `Q ${lowerX} ${lowerY} ${lowerX + corner} ${lowerY}`,
      `L ${width} ${lowerY}`,
    ].join(' ');
    railSvg.setAttribute('viewBox', `0 0 ${width} ${height}`);
    track.setAttribute('d', path);
    trail.setAttribute('d', path);
    trackLength = track.getTotalLength();
    if (travelFrame) drawTravel();
  }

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

  function stopTravel() {
    cancelAnimationFrame(travelFrame);
    travelFrame = 0;
  }

  function startTravel(duration) {
    stopTravel();
    const fromLeft = selected === 'buyer';
    const startedAt = performance.now();

    function move(now) {
      const elapsed = Math.min(1, (now - startedAt) / duration);
      const eased = elapsed * elapsed * (3 - 2 * elapsed);
      travelPosition = fromLeft ? eased : 1 - eased;
      drawTravel();
      const opacity = Math.min(1, elapsed * 16, (1 - elapsed) * 16);
      point.style.opacity = opacity;
      trail.style.opacity = opacity * 0.58;
      if (elapsed < 1) {
        travelFrame = requestAnimationFrame(move);
        return;
      }

      travelFrame = 0;
      if (visibleRole !== selected) showRole(selected);
      if (railInView) startTravel(loopTravelDuration);
    }

    move(startedAt);
  }

  function choose(role) {
    if (role === selected) return;
    selected = role;
    for (const choice of choices) {
      choice.setAttribute('aria-pressed', String(choice.dataset.demoChoice === selected));
    }
    if (reducedMotion.matches) {
      showRole(role);
    } else {
      startTravel(roleTravelDuration);
    }
  }

  function loadSources() {
    const active = activeVideo();
    const resume = demoVisible && !active.paused && !active.ended;
    const time = active.currentTime;
    for (const video of videos.values()) {
      const source = mobileMedia.matches ? video.dataset.mobile : video.dataset.desktop;
      video.pause();
      video.muted = true;
      video.poster = `../refit-role-demo-preview/assets/${source}.webp?v=tab-tour`;
      video.src = `../refit-role-demo-preview/assets/${source}.mp4?v=tab-tour`;
    }
    active.currentTime = time;
    if (resume) play(active);
    updateControls();
  }

  function revealDemo() {
    if (demoVisible) return;
    demoVisible = true;
    if (!activeVideo().src) loadSources();
    stage.classList.add('is-open');
    demo.classList.remove('is-waiting');
    demo.inert = false;
    open.setAttribute('aria-expanded', 'true');
    if (resumeOnReveal) play(activeVideo());
  }

  function hideDemo() {
    if (!demoVisible) return;
    demoVisible = false;
    const video = activeVideo();
    resumeOnReveal = !video.paused && !video.ended;
    video.pause();
    if (demo.contains(document.activeElement)) open.focus({ preventScroll: true });
    stage.classList.remove('is-open');
    demo.classList.add('is-waiting');
    demo.inert = true;
    open.setAttribute('aria-expanded', 'false');
  }

  function dismissDemo() {
    autoRevealBlocked = true;
    hideDemo();
  }

  function updateDemoOnScroll() {
    const scrollY = Math.max(0, window.scrollY);
    const delta = scrollY - previousScrollY;
    previousScrollY = scrollY;
    if (!delta) return;
    scrollRun = Math.sign(scrollRun) === Math.sign(delta) ? scrollRun + delta : delta;

    if (scrollRun <= -18 || (delta < 0 && scrollY === 0)) {
      autoRevealBlocked = false;
      hideDemo();
    }

    const openingIsVisible = opening.getBoundingClientRect().bottom > window.innerHeight * 0.48;
    if (!openingIsVisible) {
      hideDemo();
    } else if (!demoVisible && !autoRevealBlocked && scrollRun >= 52 && scrollY >= 52) {
      revealDemo();
    }
  }

  function measureHeader() {
    preview.style.setProperty('--role-header-height', `${header.offsetHeight}px`);
  }

  for (const choice of choices) choice.addEventListener('click', () => choose(choice.dataset.demoChoice));
  open.addEventListener('click', () => {
    revealDemo();
    close.focus({ preventScroll: true });
  });
  close.addEventListener('click', dismissDemo);
  window.addEventListener('keydown', event => {
    if (event.key === 'Escape' && demoVisible) dismissDemo();
  });
  document.addEventListener('click', event => {
    if (event.target.closest('a[href^="#"]')) dismissDemo();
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
  reducedMotion.addEventListener('change', () => {
    if (reducedMotion.matches) {
      stopTravel();
      if (visibleRole !== selected) showRole(selected);
    } else if (railInView) {
      startTravel(loopTravelDuration);
    }
  });
  mobileMedia.addEventListener('change', () => {
    if (activeVideo().src) loadSources();
  });
  new ResizeObserver(placeRail).observe(rail);
  new ResizeObserver(measureHeader).observe(header);
  placeRail();
  measureHeader();
  new IntersectionObserver(([entry]) => {
    railInView = entry.isIntersecting;
    if (!railInView && visibleRole === selected) stopTravel();
    if (railInView && !travelFrame && !reducedMotion.matches) startTravel(loopTravelDuration);
  }).observe(rail);
  window.addEventListener('scroll', updateDemoOnScroll, { passive: true });
  if (location.hash === '#role-demo-window') revealDemo();
}
