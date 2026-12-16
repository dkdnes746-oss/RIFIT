import { mountRolePreview } from './role-journey-demo.js?v=role-journey';
import { mountOnboardingSamples } from './onboarding-samples.js?v=news-topics';

const newsPage = document.documentElement.dataset.view === 'news';

function pressed(buttons, selected) {
  buttons.forEach(button => button.setAttribute('aria-pressed', String(button === selected)));
}

const summaryCharts = document.querySelector('.summary-trends');
const summaryTrends = [...summaryCharts.querySelectorAll('[data-summary-trend]')];
const summaryChoices = [...document.querySelectorAll('[data-summary-choice]')];
const signedPercent = new Intl.NumberFormat('ko-KR', {
  style: 'percent', minimumFractionDigits: 2, maximumFractionDigits: 2, signDisplay: 'exceptZero',
});

summaryChoices.forEach(button => {
  button.addEventListener('click', () => {
    pressed(summaryChoices, button);
    summaryCharts.dataset.activeTrend = button.dataset.summaryChoice;
  });
});

summaryTrends.forEach(trend => {
  const buttons = [...trend.querySelectorAll('[data-year]')];
  const amounts = buttons.map(button => Number(button.querySelector('.summary-value').textContent));
  const caption = trend.querySelector('[data-summary-delta]');
  buttons.forEach((button, index) => {
    button.addEventListener('click', () => {
      pressed(buttons, button);
      const previous = amounts[index - 1];
      const rate = previous ? (amounts[index] - previous) / Math.abs(previous) : null;
      const year = `${button.dataset.year}년`;
      caption.textContent = rate == null ? year : `${year} · ${signedPercent.format(rate).replace('-', '−')}`;
      caption.setAttribute('aria-label', rate == null ? '선택한 연도' : '전년 대비 변화');
      trend.toggleAttribute('data-decline', rate < 0);
    });
  });
});

if (!newsPage && 'IntersectionObserver' in window) {
  const entrance = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      entry.target.setAttribute('data-entering', '');
      entrance.unobserve(entry.target);
    }
  }, { threshold: .4 });
  summaryTrends.forEach(trend => entrance.observe(trend));
}

const bidVideo = document.querySelector('#bids video');
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
if (!newsPage && bidVideo && 'IntersectionObserver' in window && !reducedMotion.matches) {
  const videoVisibility = new IntersectionObserver((entries, observer) => {
    if (reducedMotion.matches || !entries.some(entry => entry.intersectionRatio >= 0.5)) return;
    observer.disconnect();
    // Respect playback or seeking that the viewer started before the video was in view.
    if (!bidVideo.paused || bidVideo.currentTime > 0) return;
    bidVideo.currentTime = 0;
    bidVideo.play().catch(() => {
      // Native controls remain available if the browser blocks autoplay.
    });
  }, { threshold: 0.5 });
  videoVisibility.observe(bidVideo);
}

mountOnboardingSamples(pressed, newsPage);
const selectFullDemoRole = newsPage ? null : mountRolePreview();
if (!newsPage) mountCompanyCircuit(document.querySelector('[data-company-circuit]'));

function mountCompanyCircuit(root) {
  const tabs = [...root.querySelectorAll('[role="tab"]')];
  const panels = tabs.map(tab => document.getElementById(tab.getAttribute('aria-controls')));
  const hero = root.closest('.role-hero--company-intro');
  const board = root.querySelector('.company-circuit__board');
  let circuitArrived = false;
  const chapterPreview = mountCircuitChapterPreview(board, () => circuitArrived);
  const hub = board.querySelector('.company-circuit__hub');
  const canvas = hero.querySelector('.company-circuit__traces');
  const context = canvas.getContext('2d');
  const control = board.querySelector('[data-circuit-motion]');
  // These pins follow the silhouette of the 64px REFIT icon.
  const markPins = {
    left: [[3, 13], [3, 23], [3, 32], [3, 41], [3, 50]],
    right: [[54, 19], [54, 32], [43, 45]],
    top: [[15, 4], [25, 4], [37, 5], [48, 9]],
    bottom: [[15, 59], [24, 46], [37, 59], [49, 59]],
  };
  const colors = ['#b2c9ff', '#98ffe4'];
  const roles = ['buyer', 'supplier'];
  const duration = 3.35;
  let selected = 0;
  let width = 0;
  let height = 0;
  let circuit = [];
  let feeds = [];
  let time = 0;
  let previous = 0;
  let frame;
  let playback = 'finished';

  function track(points, radius = 10) {
    const samples = [points[0]];
    for (let i = 1; i < points.length - 1; i++) {
      const [x,y] = points[i];
      const [ax,ay] = points[i-1];
      const [bx,by] = points[i+1];
      const a = Math.hypot(x-ax,y-ay);
      const b = Math.hypot(x-bx,y-by);
      if (!a || !b) continue;
      const step = Math.min(radius,a/2,b/2);
      const entry = [x+(ax-x)*step/a,y+(ay-y)*step/a];
      const exit = [x+(bx-x)*step/b,y+(by-y)*step/b];
      for (let k = 0; k <= 6; k++) {
        const t = k/6;
        const s = 1-t;
        samples.push([s*s*entry[0]+2*s*t*x+t*t*exit[0],s*s*entry[1]+2*s*t*y+t*t*exit[1]]);
      }
    }
    samples.push(points.at(-1));
    let length = 0;
    const vertices = samples.map(([x,y],i) => {
      if (i) length += Math.hypot(x-samples[i-1][0],y-samples[i-1][1]);
      return { x,y,length };
    });
    return { vertices,length };
  }

  function position(path, at) {
    const i = path.vertices.findIndex(point => point.length >= at);
    if (i <= 0) return i === 0 ? path.vertices[0] : path.vertices.at(-1);
    const a = path.vertices[i-1];
    const b = path.vertices[i];
    const t = (at-a.length)/(b.length-a.length);
    return { x:a.x+(b.x-a.x)*t, y:a.y+(b.y-a.y)*t };
  }

  function stroke(points,color,weight) {
    context.beginPath();
    context.moveTo(points[0].x,points[0].y);
    for (const { x,y } of points.slice(1)) context.lineTo(x,y);
    context.lineWidth = weight;
    context.strokeStyle = color;
    context.stroke();
  }

  function pulse(path,color,progress,ambient = false) {
    const head = progress*path.length;
    const tail = Math.min(Math.max(path.length*.38,27),113);
    if (head <= 0 || head >= path.length + tail) return;
    for (let i = 0; i < 8; i++) {
      const front = Math.min(path.length,head-i*tail/8);
      const back = Math.max(0,head-(i+1)*tail/8);
      if (front <= back) continue;
      const points = [position(path,back), ...path.vertices.filter(point => point.length > back && point.length < front), position(path,front)];
      const brightness = (1-i/8)**1.36;
      context.globalAlpha = brightness*(ambient ? .18 : .27);
      stroke(points,color,7);
      context.globalAlpha = brightness*(ambient ? .64 : 1);
      context.shadowBlur = 12;
      context.shadowColor = color;
      stroke(points,color,2);
      context.shadowBlur = 0;
    }
    context.globalAlpha = 1;
  }

  function setCircuitArrival(arrived) {
    if (arrived === circuitArrived) return;
    circuitArrived = arrived;
    chapterPreview.onArrivalChange();
  }

  function draw() {
    if (!width || !height) return;
    context.clearRect(0,0,width,height);
    for (const [i, { path,color }] of circuit.entries()) {
      stroke(path.vertices,color + '32', .85);
      if (i%3 === 0) pulse(path,color,(time-.09-i*.046)/1.3,true);
    }
    let allArrived = feeds.length > 0;
    for (const { route,color,start,node } of feeds) {
      const progress = (time-start)/1.27;
      const arrived = progress >= 1;
      stroke(route.vertices,color + (arrived ? 'ab' : '70'), 1.3);
      pulse(route,color,progress);
      node.toggleAttribute('data-lit', arrived);
      allArrived &&= arrived;
    }
    setCircuitArrival(allArrived);
  }

  function refreshGeometry() {
    const cards = [...panels[selected].querySelectorAll('.company-circuit__end')];
    if (!context) {
      cards.forEach(card => card.toggleAttribute('data-lit', true));
      setCircuitArrival(true);
      return;
    }

    const box = canvas.getBoundingClientRect();
    width = box.width;
    height = box.height;
    if (!width || !height) return;
    const density = Math.min(window.devicePixelRatio, 2);
    canvas.width = Math.round(width * density);
    canvas.height = Math.round(height * density);
    context.setTransform(canvas.width / width, 0, 0, canvas.height / height, 0, 0);
    context.lineJoin = context.lineCap = 'round';

    const mark = hub.getBoundingClientRect();
    const markPoint = ([x, y]) => [
      mark.left - box.left + x / 64 * mark.width,
      mark.top - box.top + y / 64 * mark.height,
    ];
    const [centerX] = markPoint([32, 32]);
    const color = colors[selected];

    feeds = cards.map((node, index) => {
      const card = node.getBoundingClientRect();
      const contact = node.querySelector('.company-circuit__contact').getBoundingClientRect();
      const endX = contact.left + contact.width / 2 - box.left;
      const endY = contact.top + contact.height / 2 - box.top;
      const [startX, startY] = markPoint(markPins.right[index]);
      const span = card.left - box.left - startX;
      const elbow = startX + span * (.22 + index * .14);
      const middleX = startX + span * .82;
      const middleY = startY + (endY - startY) * .62 + (index - 1) * 5;
      const route = track([[startX, startY], [elbow, startY], [elbow, middleY],
        [middleX, middleY], [middleX, endY], [endX, endY]]);
      return { route, color, start: .43 + index * .38 + selected * .1, node };
    });

    const bus = markPins.left.map((pin, index) => {
      const [endX, endY] = markPoint(pin);
      const startY = height * (.16 + index * .16);
      const bend = endX - (endX + 2) * (.34 + index * .09);
      return { path: track([[-2, startY], [bend, startY], [bend, endY], [endX, endY]]), color };
    });
    const branches = [markPins.top, markPins.bottom].flatMap((pins, side) => pins.map((pin, index) => {
      const [endX, endY] = markPoint(pin);
      const outerY = side === 0 ? -2 : height + 2;
      const outerX = centerX + (index - 1.5) * Math.min(width * .062, 49);
      const bend = endY + (outerY - endY) * (.39 + index * .075);
      const path = track([[outerX, outerY], [outerX, bend], [endX, bend], [endX, endY]]);
      return { path, color };
    }));
    circuit = [...bus, ...branches];
    draw();
  }

  const motionLabels = {
    playing: '모션 멈춤',
    paused: '모션 계속 보기',
    finished: '모션 다시 보기',
  };

  function setMotion(state) {
    playback = state;
    control.textContent = motionLabels[state];
  }

  function tick(timestamp) {
    if (previous) time = Math.min(duration, time + Math.min(.05, (timestamp - previous) / 1000));
    previous = timestamp;
    draw();
    if (time < duration) frame = requestAnimationFrame(tick);
    else setMotion('finished');
  }

  function start() {
    previous = 0;
    setMotion('playing');
    frame = requestAnimationFrame(tick);
  }

  function restartRole({ resumeMotion = false } = {}) {
    cancelAnimationFrame(frame);
    setCircuitArrival(false);
    chapterPreview.startRole();
    time = reducedMotion.matches ? duration : 0;
    refreshGeometry();
    if (context && !reducedMotion.matches && (resumeMotion || playback !== 'paused')) start();
  }

  function select(index) {
    if (index === selected) return;
    selected = index;
    board.dataset.role = roles[index];
    for (const [tabIndex, tab] of tabs.entries()) {
      const active = tabIndex === index;
      tab.setAttribute('aria-selected', String(active));
      tab.tabIndex = active ? 0 : -1;
      panels[tabIndex].hidden = !active;
    }
    selectFullDemoRole(roles[index]);
    restartRole();
  }

  for (const [index, tab] of tabs.entries()) {
    tab.addEventListener('click', () => {
      if (index === selected) restartRole({ resumeMotion: true });
      else select(index);
    });
    tab.addEventListener('keydown', event => {
      const next = { ArrowLeft: 1 - index, ArrowRight: 1 - index, Home: 0, End: 1 }[event.key];
      if (next === undefined) return;
      event.preventDefault();
      select(next);
      tabs[next].focus({ preventScroll: true });
    });
  }

  if (!context) {
    refreshGeometry();
    return;
  }

  const geometryObserver = new ResizeObserver(refreshGeometry);
  geometryObserver.observe(hero);
  geometryObserver.observe(board);
  document.fonts.ready.then(refreshGeometry);
  control.addEventListener('click', () => {
    if (playback === 'playing') {
      cancelAnimationFrame(frame);
      setMotion('paused');
    } else {
      if (playback === 'finished') {
        time = 0;
        draw();
      }
      start();
    }
  });

  function honorMotionPreference() {
    control.hidden = reducedMotion.matches;
    if (reducedMotion.matches) {
      cancelAnimationFrame(frame);
      time = duration;
      setMotion('finished');
      draw();
    }
  }

  reducedMotion.addEventListener('change', honorMotionPreference);
  honorMotionPreference();
  refreshGeometry();
  if (!reducedMotion.matches) start();
}

function mountCircuitChapterPreview(board, hasCircuitArrived) {
  const panel = board.querySelector('.circuit-chapter');
  const header = panel.querySelector('.circuit-chapter__header');
  const title = panel.querySelector('[data-circuit-replay]');
  const closeButton = panel.querySelector('[data-circuit-close]');
  const screen = panel.querySelector('.circuit-chapter__screen');
  const video = screen.querySelector('video');
  const status = screen.querySelector('[role="status"]');
  const workspace = panel.querySelector('[data-circuit-workspace]');
  const mobile = window.matchMedia('(max-width: 680px)');
  const preview = board.closest('[data-role-preview]');
  const sequenceButton = preview.querySelector('[data-circuit-sequence]');
  const fullDemo = preview.querySelector('#role-demo-window');
  const chapterLinks = [...board.querySelectorAll('[data-circuit-clip]')];
  const revealEasing = 'cubic-bezier(.22,.78,.26,1)';
  const screenReveal = { duration: 520, delay: 110, fill: 'backwards', easing: revealEasing };
  let active;
  let animations = [];
  let tour;
  let cardTitle;
  let timer;
  let nextDelay;
  let closingAnimation;
  let showingBoard = !('IntersectionObserver' in window);
  let pausedOffscreen = false;
  let supplierStartTimer;
  let supplierReadyAfter;

  function message(text) {
    status.textContent = text;
    status.hidden = !text;
  }

  function showVideoError() {
    if (!active) return;
    cancelSupplierStart();
    stopTour();
    message('영상을 불러오지 못했습니다. 업무 화면을 바로 열어볼 수 있습니다.');
  }

  function play(restart = true) {
    const current = active;
    message('');
    if (restart) video.currentTime = 0;
    video.play().catch(error => {
      if (active !== current || error.name === 'AbortError') return;
      if (error.name === 'NotAllowedError') {
        stopTour();
        message('제목을 누르면 시연이 재생됩니다.');
      } else showVideoError();
    });
  }

  function isSupplier(link) {
    return link.dataset.circuitClip.startsWith('supplier-');
  }

  function cancelSupplierStart() {
    clearTimeout(supplierStartTimer);
    supplierStartTimer = undefined;
    supplierReadyAfter = undefined;
  }

  function startSupplierWhenReady() {
    if (supplierReadyAfter === undefined) return;
    const elapsed = performance.now() - supplierReadyAfter;
    if (elapsed < 0) {
      clearTimeout(supplierStartTimer);
      supplierStartTimer = setTimeout(startSupplierWhenReady, Math.ceil(-elapsed));
      return;
    }
    if (tour && (!showingBoard || document.hidden)) return;
    if (video.readyState < video.HAVE_FUTURE_DATA && elapsed < 1600) {
      clearTimeout(supplierStartTimer);
      supplierStartTimer = setTimeout(startSupplierWhenReady, 1600 - elapsed);
      return;
    }
    cancelSupplierStart();
    play(false);
  }

  function queueSupplierStart() {
    const revealDelay = reducedMotion.matches ? 0 : screenReveal.duration + screenReveal.delay + 55;
    supplierReadyAfter = performance.now() + revealDelay;
    supplierStartTimer = setTimeout(startSupplierWhenReady, revealDelay);
  }

  function titleAtCard() {
    const boardPosition = board.getBoundingClientRect();
    const destination = title.getBoundingClientRect();
    const horizontal = boardPosition.left + cardTitle.left - destination.left;
    const vertical = boardPosition.top + cardTitle.centerY - destination.top - destination.height / 2;
    const scale = cardTitle.fontSize / Number.parseFloat(getComputedStyle(title).fontSize);
    return `translate(${horizontal}px, ${vertical}px) scale(${scale})`;
  }

  function animateTitle() {
    animations = [
      title.animate([
        { transform: titleAtCard() },
        { transform: 'none' },
      ], { duration: 510, easing: revealEasing }),
      screen.animate([
        { opacity: 0, transform: 'translateY(12px) scale(.975)' },
        { opacity: 1, transform: 'none' },
      ], screenReveal),
    ];
  }

  function open(link, automatic = false) {
    const heading = link.querySelector('h2');
    const origin = heading.getBoundingClientRect();
    const boardPosition = board.getBoundingClientRect();
    cardTitle = {
      left: origin.left - boardPosition.left,
      centerY: origin.top + origin.height / 2 - boardPosition.top,
      fontSize: Number.parseFloat(getComputedStyle(heading).fontSize),
    };
    const device = mobile.matches ? 'mobile' : 'desktop';
    const density = Math.min(Math.ceil(window.devicePixelRatio || 1), mobile.matches ? 3 : 2);
    const supplier = isSupplier(link);
    const directory = supplier ? 'supplier-tour' : 'clear';
    const media = './assets/onboarding-tour/chapters/' + directory + '/' + link.dataset.circuitClip + '-' + device;

    active = link;
    link.setAttribute('aria-expanded', 'true');
    link.closest('[role="tabpanel"]').inert = true;
    board.dataset.chapterOpen = '';
    title.textContent = heading.textContent;
    title.setAttribute('aria-label', title.textContent + ' 시연 다시 보기');
    workspace.href = link.href;
    panel.hidden = false;
    video.setAttribute('aria-label', title.textContent + ' 시연');
    message('');
    screen.style.removeProperty('--chapter-ratio');
    video.poster = media + '.webp';
    video.preload = supplier ? 'auto' : 'none';
    video.src = media + '-' + density + 'x.mp4';
    if (!reducedMotion.matches) animateTitle();
    if (automatic || !reducedMotion.matches) {
      if (supplier) queueSupplierStart();
      else play();
    } else message('제목을 누르면 시연이 재생됩니다.');

    if (!automatic) title.focus({ preventScroll: true });
  }

  function close(restoreFocus = true) {
    if (!active) return;
    cancelSupplierStart();
    const link = active;
    active = undefined;
    animations.forEach(animation => animation.cancel());
    animations = [];
    closingAnimation?.cancel();
    closingAnimation = undefined;
    pausedOffscreen = false;
    video.pause();
    video.removeAttribute('src');
    video.load();
    panel.hidden = true;
    delete panel.dataset.closing;
    delete board.dataset.chapterOpen;
    link.closest('[role="tabpanel"]').inert = false;
    link.setAttribute('aria-expanded', 'false');
    if (restoreFocus) link.focus({ preventScroll: true });
  }

  function closeWithMotion(restoreFocus, onClosed) {
    function finish() {
      close(restoreFocus);
      onClosed?.();
    }
    if (!active || reducedMotion.matches) {
      finish();
      return;
    }

    cancelSupplierStart();
    video.pause();
    pausedOffscreen = false;
    panel.dataset.closing = '';
    const fromTitle = getComputedStyle(title).transform;
    const fromScreen = getComputedStyle(screen).opacity;
    const fromPanel = getComputedStyle(panel).opacity;
    closingAnimation?.cancel();
    animations.forEach(animation => animation.cancel());

    animations = [
      title.animate([
        { transform: fromTitle },
        { transform: titleAtCard() },
      ], { duration: 430, easing: 'cubic-bezier(.4,0,.35,1)', fill: 'forwards' }),
      screen.animate([
        { opacity: fromScreen, transform: 'none' },
        { opacity: 0, transform: 'translateY(-8px) scaleY(.78)' },
      ], { duration: 280, easing: 'ease-in', fill: 'forwards' }),
    ];
    closingAnimation = panel.animate([
      { opacity: fromPanel },
      { opacity: fromPanel, offset: .55 },
      { opacity: 0 },
    ], { duration: 430, easing: 'ease-in-out', fill: 'forwards' });
    closingAnimation.onfinish = finish;
  }

  function clearNext() {
    clearTimeout(timer);
    timer = undefined;
  }

  function setSequenceState() {
    sequenceButton.textContent = tour ? '자동 시연 멈춤' : '순서대로 보기';
  }

  function stopTour() {
    clearNext();
    tour = undefined;
    pausedOffscreen = false;
    setSequenceState();
  }

  function syncTour() {
    if (!tour || closingAnimation) return;
    if (!hasCircuitArrived()) {
      clearNext();
      return;
    }
    const cardHasFocus = board.contains(document.activeElement?.closest('[data-circuit-clip]'));
    if (!showingBoard || document.hidden || cardHasFocus) {
      clearNext();
      if (active && !video.paused) {
        pausedOffscreen = true;
        video.pause();
      }
      return;
    }
    if (active) {
      startSupplierWhenReady();
      if (pausedOffscreen) {
        pausedOffscreen = false;
        play(false);
      }
      return;
    }
    if (timer === undefined) {
      timer = setTimeout(() => {
        timer = undefined;
        const link = tour.cards[tour.index];
        tour.index = (tour.index + 1) % tour.cards.length;
        open(link, true);
      }, nextDelay);
    }
  }

  function beginTour(delay) {
    stopTour();
    const cards = chapterLinks.filter(link => !link.closest('[role="tabpanel"]').hidden);
    tour = { cards, index: 0 };
    nextDelay = delay;
    setSequenceState();
    closeWithMotion(false, syncTour);
  }

  function startRole() {
    if (!reducedMotion.matches && !fullDemo.classList.contains('is-open')) {
      beginTour(240);
    } else {
      stopTour();
      close(false);
    }
  }

  if ('IntersectionObserver' in window) {
    const observer = new IntersectionObserver(([entry]) => {
      showingBoard = entry.intersectionRatio >= .3;
      syncTour();
    }, { threshold: .3 });
    observer.observe(board);
  }

  document.addEventListener('visibilitychange', syncTour);
  board.addEventListener('focusin', event => {
    if (panel.contains(event.target)) stopTour();
    else syncTour();
  });
  board.addEventListener('focusout', () => queueMicrotask(syncTour));

  for (const link of chapterLinks) {
    link.addEventListener('click', event => {
      if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;
      event.preventDefault();
      stopTour();
      open(link);
    });
  }

  sequenceButton.addEventListener('click', () => {
    if (tour) {
      stopTour();
      closeWithMotion(false);
    } else beginTour(300);
  });

  function dismissChapter() {
    stopTour();
    closeWithMotion(true);
  }

  closeButton.addEventListener('click', dismissChapter);
  title.addEventListener('click', () => {
    stopTour();
    cancelSupplierStart();
    play();
  });
  new ResizeObserver(([entry]) => {
    const { width } = entry.contentRect;
    if (width > 0) header.style.inlineSize = `${width}px`;
  }).observe(video);

  video.addEventListener('loadedmetadata', () => {
    if (video.videoWidth && video.videoHeight) {
      screen.style.setProperty('--chapter-ratio', video.videoWidth / video.videoHeight);
    }
  });
  video.addEventListener('canplay', startSupplierWhenReady);
  video.addEventListener('error', showVideoError);
  video.addEventListener('ended', () => {
    if (!active || !tour) return;
    nextDelay = isSupplier(active) ? 1150 : 850;
    closeWithMotion(false, syncTour);
  });
  board.addEventListener('keydown', event => {
    if (event.key !== 'Escape' || !active) return;
    event.preventDefault();
    dismissChapter();
  });
  preview.addEventListener('refit-demo-visibility', event => {
    if (event.detail) {
      stopTour();
      close(false);
    }
  });
  reducedMotion.addEventListener('change', ({ matches }) => {
    if (!matches || !tour) return;
    stopTour();
    close(false);
  });

  startRole();
  return { startRole, onArrivalChange: syncTour };
}
