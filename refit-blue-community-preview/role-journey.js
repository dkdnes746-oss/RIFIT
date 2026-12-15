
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
    const junction = { x: first.x, y: origin.y + 14 };
    return stops.map((stop, index) => {
      const lane = first.x - 7 * (index + 1);
      return roundedPath([origin, { x: origin.x, y: junction.y }, junction,
        { x: lane, y: junction.y }, { x: lane, y: stop.y }, stop], 9);
    });
  }

  const junction = { x: cardLeft + 6, y: origin.y };
  return stops.map(stop => {
    if (Math.abs(stop.y - junction.y) >= 26) {
      return roundedPath([origin, junction, { x: junction.x, y: stop.y }, stop], 24);
    }
    const span = stop.x - junction.x;
    return `M ${origin.x} ${origin.y} L ${junction.x} ${junction.y} ` +
      `C ${junction.x + span * .32} ${junction.y}, ${junction.x + span * .44} ${stop.y}, ` +
      `${junction.x + span * .72} ${stop.y} L ${stop.x} ${stop.y}`;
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
  const line = root.querySelector('[data-journey-paths]');
  const point = root.querySelector('[data-journey-point]');
  const status = root.querySelector('[data-journey-status]');
  const stage = root.querySelector('[data-journey-stage]');
  const panel = stage.querySelector('[data-journey-player]');
  const viewer = {
    panel, stage, chapterList,
    video: panel.querySelector('video'),
    title: panel.querySelector('h2'),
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
        const heading = element.querySelector('h2');
        const stop = element.querySelector('.role-journey__stop');
        if (stacked.matches) element.prepend(stop);
        const title = heading.querySelector('button');
        title.textContent = label;
        title.setAttribute('aria-label', label + ' 시연 처음부터 재생');
        title.addEventListener('click', () => {
          if (!fullDemoOpen()) void route.replay(index);
        });
        return {element, heading, title, stop, label, clip: role + '-' + id};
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
      const source = stacked.matches ? 'mobile' : 'desktop';
      return playChapter(chapter, source, signal, viewer, reducedMotion.matches);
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
      if (role !== next) void route.choose(next, !fullDemoOpen());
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
    for (const chapter of chapters) {
      const holder = stacked.matches ? chapter.element : chapter.heading;
      holder.prepend(chapter.stop);
    }
    redraw();
  });
  reducedMotion.addEventListener('change', () => {
    if (reducedMotion.matches) route.stop();
    redraw();
  });
  void route.choose('buyer', !fullDemoOpen());
}

function animateCard(panel, title, from) {
  const frame = panel.getBoundingClientRect();
  const heading = title.getBoundingClientRect();
  const edges = [from.top - frame.top, frame.right - from.right,
    frame.bottom - from.bottom, from.left - frame.left];
  const crop = edges.map(edge => Math.max(0, edge) + 'px').join(' ');
  const x = from.left + 15 - heading.left;
  const y = from.top + (from.height - heading.height) / 2 - heading.top;
  const timing = { duration: 480, easing: 'cubic-bezier(.18,.73,.24,1)' };
  return [
    panel.animate([{clipPath: `inset(${crop} round 8px)`}, {clipPath: 'inset(0 round 14px)'}], timing),
    title.animate([{transform: `translate(${x}px, ${y}px)`}, {transform: 'none'}], timing),
  ];
}

function playChapter(chapter, source, signal, viewer, reducedMotion) {
  return new Promise(resolve => {
    const {panel, stage, chapterList, video, notice, toggle, title} = viewer;
    let closed = false;
    let animations = [];
    const media = './assets/onboarding-tour/chapters/' + chapter.clip + '-' + source;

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
    title.textContent = chapter.label;
    video.setAttribute('aria-label', chapter.label + ' 시연');
    video.poster = media + '.webp';
    video.src = media + '.mp4';
    video.currentTime = 0;
    updateControls();
    const from = chapter.title.getBoundingClientRect();
    panel.hidden = false;
    stage.dataset.playing = '';
    chapterList.inert = true;
    if (!reducedMotion) animations = animateCard(panel, title, from);
    start();
  });
}
