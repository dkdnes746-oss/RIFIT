
export function roundedPath(points, radius = 16) {
  const vertices = points.filter((point, index) => index === 0 ||
    point.x !== points[index - 1].x || point.y !== points[index - 1].y);
  const coordinate = point => point.x + ' ' + point.y;
  const towards = (corner, end, distance) => {
    const length = Math.hypot(end.x - corner.x, end.y - corner.y);
    const fraction = distance / length;
    return { x: corner.x + (end.x - corner.x) * fraction, y: corner.y + (end.y - corner.y) * fraction };
  };
  const output = ['M ' + coordinate(vertices[0])];
  for (let index = 1; index < vertices.length - 1; index++) {
    const prev = vertices[index - 1];
    const corner = vertices[index];
    const next = vertices[index + 1];
    const bend = Math.min(radius,
      Math.hypot(corner.x - prev.x, corner.y - prev.y) / 2,
      Math.hypot(next.x - corner.x, next.y - corner.y) / 2);
    output.push('L ' + coordinate(towards(corner, prev, bend)),
      'Q ' + coordinate(corner) + ' ' + coordinate(towards(corner, next, bend)));
  }
  if (vertices.length > 1) output.push('L ' + coordinate(vertices.at(-1)));
  return output.join(' ');
}

export function tourPaths(origin, stops, cardLeft, stack = false) {
  const first = stops[0];
  if (stack) {
    const bendY = origin.y + 10;
    const firstPath = roundedPath([origin, { x: origin.x, y: bendY }, { x: first.x, y: bendY }, first]);
    return [firstPath, ...stops.slice(1).map((stop, index) => roundedPath([stops[index], stop]))];
  }

  const spineX = cardLeft + 59;
  const entry = `M ${origin.x} ${origin.y} H ${spineX}`;
  return stops.map((stop, index) => {
    const outer = index === 0 || index === stops.length - 1;
    const direction = Math.sign(stop.y - origin.y);
    const bend = outer ? Math.min(20, Math.abs(stop.y - origin.y) / 2, (stop.x - spineX) / 2) : 0;
    if (!bend) return `${entry} V ${stop.y} H ${stop.x}`;
    return `${entry} V ${stop.y - direction * bend} ` +
      `Q ${spineX} ${stop.y} ${spineX + bend} ${stop.y} H ${stop.x}`;
  });
}

export function createTourRunner(view) {
  let current;
  let chapters = [];

  function start() {
    current?.abort();
    current = new AbortController();
    return current;
  }

  async function play(run, indexes, replayIndex = -1) {
    for (const index of indexes) {
      const chapter = chapters[index];
      if (!view.isRevealed(chapter)) {
        await view.travel(index, run.signal);
        if (run.signal.aborted) return;
        view.reveal(chapter);
      }
      await view.play(chapter, run.signal, index === replayIndex);
      if (run.signal.aborted) return;
    }
    view.finish();
  }

  function choose(role, autoplay = true) {
    const run = start();
    chapters = view.reset(role);
    if (autoplay) return play(run, [...chapters.keys()]);
  }

  function replay(index) {
    const run = start();
    return play(run, [index], index);
  }

  return { choose, replay, stop: () => current?.abort() };
}

const recordings = {
  buyer: [['dashboard', '대시보드'], ['compare', '업체비교'], ['rfp', 'RFP 등록']],
  supplier: [['bids', '입찰공고'], ['workspace', 'Workspace']],
};
const svgNamespace = 'http://www.w3.org/2000/svg';

export function mountRoleJourney(root, {selectFullDemoRole = () => {}} = {}) {
  const preview = root.parentElement;
  const controls = [...root.querySelectorAll('[data-journey-role]')];
  const chapterList = root.querySelector('[data-journey-chapters]');
  const template = root.querySelector('[data-journey-chapter]');
  const mobileFilm = root.querySelector('[data-journey-mobile-film]');
  const line = root.querySelector('[data-journey-paths]');
  const point = root.querySelector('[data-journey-point]');
  const status = root.querySelector('[data-journey-status]');
  const stage = root.querySelector('[data-journey-stage]');
  const panel = stage.querySelector('[data-journey-player]');
  const viewer = {
    panel, stage, chapterList,
    controls: panel.querySelector('.role-journey-player__controls'),
    screen: panel.querySelector('.role-journey-player__screen'),
    video: panel.querySelector('video'),
    notice: panel.querySelector('[data-journey-notice]'),
    toggle: panel.querySelector('[data-journey-toggle]'),
  };
  const close = panel.querySelector('[data-journey-close]');
  const fullDemo = preview.querySelector('[data-demo-open]');
  const fullDemoOpen = () => fullDemo.getAttribute('aria-expanded') === 'true';
  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  const stacked = matchMedia('(max-width: 900px)');
  let role;
  let activeButton;
  let chapters = [];
  let guides = [];
  let paths = [];
  let currentTitle;
  let lengths = [];
  const arrived = new Set();
  let movingIndex = -1;
  let movingProgress = 0;

  const route = createTourRunner({
    reset(nextRole) {
      role = nextRole;
      arrived.clear();
      movingIndex = -1;
      movingProgress = 0;
      status.textContent = '';
      activeButton = controls.find(button => button.dataset.journeyRole === role);
      for (const button of controls) {
        button.setAttribute('aria-pressed', String(button === activeButton));
      }
      selectFullDemoRole(role);
      chapters = recordings[role].map(([id, label], index) => {
        const element = template.content.firstElementChild.cloneNode(true);
        const card = element.querySelector('.role-journey__card');
        const stop = element.querySelector('.role-journey__stop');
        const title = card.querySelector('button');
        const clip = role + '-' + id;
        title.textContent = label;
        title.setAttribute('aria-label', label + ' 시연 처음부터 재생');
        title.addEventListener('click', () => {
          if (!fullDemoOpen()) void route.replay(index);
        });
        const mobile = stacked.matches ? mountMobileFilm(card, mobileFilm, clip, label) : null;
        return {element, card, title, stop, label, clip, mobile};
      });
      chapterList.replaceChildren(...chapters.map(chapter => chapter.element));
      guides = chapters.map(() => {
        const guide = document.createElementNS(svgNamespace, 'path');
        guide.classList.add('role-journey__guide');
        return guide;
      });
      paths = chapters.map(() => {
        const path = document.createElementNS(svgNamespace, 'path');
        path.style.visibility = 'hidden';
        return path;
      });
      line.replaceChildren(...guides, ...paths);
      redraw();
      return chapters;
    },
    travel(index, signal) {
      if (reducedMotion.matches) return;
      movingIndex = index;
      movingProgress = 0;
      paint();
      return new Promise(resolve => {
        let frame;
        let start;
        const duration = Math.min(1050, Math.max(540, lengths[index] * 1.7));

        function end() {
          cancelAnimationFrame(frame);
          signal.removeEventListener('abort', end);
          if (!signal.aborted) arrived.add(index);
          movingIndex = -1;
          paint();
          resolve();
        }

        function tick(time) {
          start ??= time;
          const elapsed = Math.min(1, (time - start) / duration);
          movingProgress = elapsed * elapsed * (3 - 2 * elapsed);
          paint();
          if (elapsed === 1) end();
          else frame = requestAnimationFrame(tick);
        }

        signal.addEventListener('abort', end, {once: true});
        frame = requestAnimationFrame(tick);
      });
    },
    isRevealed(chapter) {
      return chapter.element.hasAttribute('data-revealed');
    },
    reveal(chapter) {
      chapter.element.dataset.revealed = '';
      if (chapter.mobile) chapter.mobile.film.inert = false;
      status.textContent = chapter.label + ' 시연';
      if (reducedMotion.matches) redraw();
    },
    play(chapter, signal, replay) {
      if (reducedMotion.matches && !replay) return;
      const bounds = root.getBoundingClientRect();
      if (fullDemoOpen() || (!replay && (bounds.bottom <= 0 || bounds.top >= innerHeight))) {
        route.stop();
        return;
      }
      currentTitle = chapter.title;
      return chapter.mobile
        ? playMobileChapter(chapter.mobile, signal, replay)
        : playChapter(chapter, signal, viewer, reducedMotion.matches);
    },
    finish() {
      status.textContent = '시연을 마쳤습니다.';
    },
  });

  function relativeCenter(element, rect) {
    const box = element.getBoundingClientRect();
    return {x: box.left - rect.left + box.width / 2, y: box.top - rect.top + box.height / 2};
  }

  function redraw() {
    if (!activeButton) return;
    const box = root.getBoundingClientRect();
    const origin = relativeCenter(activeButton, box);
    const stops = chapters.map(chapter => relativeCenter(chapter.stop, box));
    if (stacked.matches) {
      origin.y += activeButton.offsetHeight / 2;
      origin.x = Math.max(origin.x, 12);
    } else {
      const first = chapters[0].element.getBoundingClientRect();
      const last = chapters.at(-1).element.getBoundingClientRect();
      root.style.setProperty('--journey-copy-top', `${first.top - stage.getBoundingClientRect().top}px`);
      root.style.setProperty('--journey-copy-span', `${last.bottom - first.top}px`);
      origin.y = relativeCenter(activeButton, box).y;
      const segment = activeButton.parentElement.getBoundingClientRect();
      origin.x = segment.right - box.left + 5;
    }
    const cardLeft = chapterList.getBoundingClientRect().left - box.left;
    const geometry = tourPaths(origin, stops, cardLeft, stacked.matches);
    lengths = paths.map((path, index) => {
      guides[index].setAttribute('d', geometry[index]);
      path.setAttribute('d', geometry[index]);
      return path.getTotalLength();
    });
    paint();
  }

  function paint() {
    for (const [index, path] of paths.entries()) {
      const length = lengths[index];
      const progress = reducedMotion.matches || arrived.has(index) ? 1 : index === movingIndex ? movingProgress : 0;
      path.style.visibility = progress > 0 ? 'visible' : 'hidden';
      path.style.strokeDasharray = length + ' ' + length;
      path.style.strokeDashoffset = String(length * (1 - progress));
    }
    if (movingIndex === -1 || reducedMotion.matches) {
      point.setAttribute('visibility', 'hidden');
      return;
    }
    const path = paths[movingIndex];
    const position = path.getPointAtLength(lengths[movingIndex] * movingProgress);
    point.setAttribute('cx', position.x);
    point.setAttribute('cy', position.y);
    point.setAttribute('visibility', 'visible');
  }

  for (const button of controls) {
    button.addEventListener('click', () => {
      const next = button.dataset.journeyRole;
      if (role !== next || next === 'buyer') void route.choose(next, !fullDemoOpen());
    });
  }

  function closeClip() {
    route.stop();
    currentTitle?.focus({ preventScroll: true });
  }

  close.addEventListener('click', closeClip);
  document.addEventListener('keydown', event => {
    if (event.key !== 'Escape' || panel.hidden) return;
    event.preventDefault();
    closeClip();
  });
  preview.addEventListener('refit-demo-visibility', event => {
    if (event.detail) route.stop();
  });
  const layout = new ResizeObserver(redraw);
  layout.observe(root);
  layout.observe(chapterList);
  stacked.addEventListener('change', () => {
    void route.choose(role, !fullDemoOpen());
  });
  reducedMotion.addEventListener('change', () => {
    if (reducedMotion.matches) route.stop();
    redraw();
  });
  void route.choose('buyer', !fullDemoOpen());
}

function mountMobileFilm(card, template, clip, label) {
  const film = template.content.firstElementChild.cloneNode(true);
  const video = film.querySelector('video');
  const notice = film.querySelector('p');
  const toggle = film.querySelector('[data-mobile-toggle]');
  const time = film.querySelector('[data-mobile-time]');
  const seek = film.querySelector('[data-mobile-seek]');
  const media = './assets/onboarding-tour/chapters/' + clip + '-mobile';
  video.poster = media + '.webp';
  video.src = media + '.mp4';
  video.setAttribute('aria-label', label + ' 시연');
  function updatePlayback() {
    const playing = !video.paused && !video.ended;
    toggle.toggleAttribute('data-playing', playing);
    toggle.setAttribute('aria-label', playing ? '일시정지' : '재생');
    if (playing) notice.hidden = true;
  }

  function updatePosition() {
    const seconds = Math.floor(video.currentTime);
    time.textContent = Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0');
    seek.disabled = !Number.isFinite(video.duration) || video.duration <= 0;
    seek.max = seek.disabled ? '0' : String(video.duration);
    seek.value = String(video.currentTime);
  }

  toggle.addEventListener('click', () => {
    if (!video.paused && !video.ended) {
      video.pause();
      return;
    }
    if (video.ended) video.currentTime = 0;
    video.play().catch(() => {
      notice.textContent = '영상을 재생하지 못했습니다.';
      notice.hidden = false;
    });
  });
  seek.addEventListener('input', () => { video.currentTime = seek.valueAsNumber; });
  for (const event of ['playing', 'pause', 'ended']) video.addEventListener(event, updatePlayback);
  for (const event of ['loadedmetadata', 'durationchange', 'timeupdate']) video.addEventListener(event, updatePosition);
  card.append(film);
  return {film, video, notice};
}

function playMobileChapter(mobile, signal, replay) {
  return new Promise(resolve => {
    const {video, notice} = mobile;
    if (replay) video.currentTime = 0;

    function finish() {
      signal.removeEventListener('abort', finish);
      video.removeEventListener('ended', finish);
      video.removeEventListener('error', fail);
      video.removeEventListener('playing', clearNotice);
      if (signal.aborted) video.pause();
      resolve();
    }

    function fail() {
      notice.textContent = '영상을 불러오지 못했습니다.';
      notice.hidden = false;
      finish();
    }

    function clearNotice() {
      notice.hidden = true;
    }

    signal.addEventListener('abort', finish, {once: true});
    video.addEventListener('ended', finish);
    video.addEventListener('error', fail);
    video.addEventListener('playing', clearNotice);
    if (video.error) {
      fail();
      return;
    }
    video.play().catch(error => {
      if (signal.aborted || error.name === 'AbortError') return;
      if (error.name === 'NotAllowedError') {
        notice.textContent = '재생 버튼을 누르면 영상이 시작됩니다.';
        notice.hidden = false;
      } else {
        fail();
      }
    });
  });
}

function animateCard(card, from, controls, screen) {
  const frame = card.getBoundingClientRect();
  const left = from.left - frame.left;
  const top = from.top - frame.top;
  const timing = {duration: 600, easing: 'linear'};
  const eased = 'cubic-bezier(.18,.73,.24,1)';
  return [
    card.animate([
      {left: left + 'px', top: top + 'px', width: from.width + 'px',
        height: from.height + 'px', borderRadius: '20px', easing: eased},
      {offset: .26, left: left + 'px', top: Math.max(0, top - 48) + 'px',
        width: from.width + 'px', height: from.height + 'px', borderRadius: '20px', easing: eased},
      {left: '0px', top: '0px', width: frame.width + 'px', height: frame.height + 'px', borderRadius: '22px'},
    ], timing),
    screen.animate([{opacity: 0}, {opacity: 1}], {duration: 325, delay: 220, fill: 'backwards', easing: eased}),
    controls.animate([{opacity: 0}, {opacity: 1}], {duration: 200, delay: 314, fill: 'backwards', easing: eased}),
  ];
}

function playChapter(chapter, signal, viewer, reducedMotion) {
  return new Promise(resolve => {
    const {panel, stage, chapterList, controls, screen, video, notice, toggle} = viewer;
    let closed = false;
    let animations = [];
    const media = './assets/onboarding-tour/chapters/' + chapter.clip + '-desktop';

    function updateControls() {
      toggle.textContent = video.paused ? '재생' : '일시정지';
      if (!video.paused) notice.hidden = true;
    }

    function finish() {
      closed = true;
      signal.removeEventListener('abort', finish);
      video.removeEventListener('ended', finish);
      video.removeEventListener('error', fail);
      video.removeEventListener('playing', updateControls);
      video.removeEventListener('pause', updateControls);
      toggle.removeEventListener('click', togglePlayback);
      video.pause();
      for (const animation of animations) animation.cancel();
      const restoreFocus = panel.contains(document.activeElement);
      panel.hidden = true;
      panel.append(controls, screen);
      delete chapter.card.dataset.expanded;
      chapter.element.append(chapter.card);
      chapterList.inert = false;
      delete stage.dataset.playing;
      if (restoreFocus) chapter.title.focus({ preventScroll: true });
      resolve();
    }

    function fail() {
      notice.textContent = '영상을 불러오지 못했습니다. 창을 닫고 카드 제목을 눌러 다시 시도해 주세요.';
      notice.hidden = false;
      toggle.disabled = true;
    }

    function start() {
      video.play().catch(error => {
        if (closed || error.name === 'AbortError') return;
        if (error.name === 'NotAllowedError') {
          notice.textContent = '재생 버튼을 누르면 영상이 시작됩니다.';
          notice.hidden = false;
          updateControls();
        } else {
          fail();
        }
      });
    }

    function togglePlayback() {
      if (video.paused) start();
      else video.pause();
    }

    signal.addEventListener('abort', finish, {once: true});
    video.addEventListener('ended', finish);
    video.addEventListener('error', fail);
    video.addEventListener('playing', updateControls);
    video.addEventListener('pause', updateControls);
    toggle.addEventListener('click', togglePlayback);
    notice.hidden = true;
    toggle.disabled = false;
    video.setAttribute('aria-label', chapter.label + ' 시연');
    video.poster = media + '.webp';
    video.src = media + '.mp4';
    video.currentTime = 0;
    updateControls();
    const from = chapter.card.getBoundingClientRect();
    panel.hidden = false;
    stage.dataset.playing = '';
    chapterList.inert = true;
    chapter.card.dataset.expanded = '';
    panel.append(chapter.card);
    chapter.card.append(controls, screen);
    if (!reducedMotion) animations = animateCard(chapter.card, from, controls, screen);
    start();
  });
}
