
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

    // Spread a short step over the shelf instead of fitting two tight elbows together.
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

  function choose(role) {
    const run = start();
    chapters = view.reset(role);
    return play(run, [...chapters.keys()]);
  }

  function replay(index) {
    const run = start();
    const unopened = [...chapters.keys()].filter(next => next !== index && !view.isRevealed(chapters[next]));
    return play(run, [index, ...unopened], index);
  }

  return { choose, replay };
}

const recordings = {
  buyer: [['dashboard', '대시보드'], ['compare', '업체비교'], ['rfp', 'RFP 등록']],
  supplier: [['bids', '입찰공고'], ['workspace', 'Workspace']],
};
const svgNamespace = 'http://www.w3.org/2000/svg';

export function mountRoleJourney(root, {selectFullDemoRole = () => {}} = {}) {
  const controls = [...root.querySelectorAll('[data-journey-role]')];
  const chapterList = root.querySelector('[data-journey-chapters]');
  const template = root.querySelector('[data-journey-chapter]');
  const line = root.querySelector('[data-journey-paths]');
  const point = root.querySelector('[data-journey-point]');
  const status = root.querySelector('[data-journey-status]');
  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  const stacked = matchMedia('(max-width: 900px)');
  let role;
  let activeButton;
  let chapters = [];
  let guides = [];
  let paths = [];
  let modalOpen = false;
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
      for (const chapter of chapters) chapter.video.pause();
      chapters = recordings[role].map(([id, label], index) => {
        const element = template.content.firstElementChild.cloneNode(true);
        const video = element.querySelector('video');
        const source = stacked.matches ? 'mobile' : 'desktop';
        const media = `./assets/onboarding-tour/chapters/${role}-${id}-${source}`;
        video.poster = `${media}.webp`;
        video.src = `${media}.mp4`;
        video.setAttribute('aria-label', label + ' 시연');
        const title = element.querySelector('h2 button');
        title.textContent = label;
        title.setAttribute('aria-label', label + ' 시연 처음부터 재생');
        title.addEventListener('click', () => void route.replay(index));
        return {element, video, film: element.querySelector('.role-journey__film'),
          stop: element.querySelector('.role-journey__stop'),
          notice: element.querySelector('.role-journey__notice'), label};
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
      chapter.film.inert = false;
      status.textContent = chapter.label + ' 시연';
      if (reducedMotion.matches) redraw();
    },
    play(chapter, signal, replay) {
      if (reducedMotion.matches && !replay) return;
      if (replay) chapter.video.currentTime = 0;
      return playChapter(chapter, signal, root.parentElement, modalOpen);
    },
    finish() {
      status.textContent = '업무별 시연을 모두 열었습니다.';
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
    const list = chapterList.getBoundingClientRect();
    if (stacked.matches) {
      origin.y += activeButton.offsetHeight / 2;
      origin.x = Math.max(origin.x, 12);
    } else {
      const segment = activeButton.parentElement.getBoundingClientRect();
      origin.x = segment.right - box.left + 5;
    }
    const geometry = tourPaths(origin, stops, list.left - box.left, stacked.matches);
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
      if (role !== next) void route.choose(next);
    });
  }
  root.parentElement.addEventListener('refit-demo-visibility', event => { modalOpen = event.detail; });
  const layout = new ResizeObserver(redraw);
  layout.observe(root);
  layout.observe(chapterList);
  chapterList.addEventListener('transitionend', event => {
    if (event.propertyName === 'transform') redraw();
  });
  stacked.addEventListener('change', () => void route.choose(role));
  reducedMotion.addEventListener('change', () => void route.choose(role));
  void route.choose('buyer');
}

function playChapter(chapter, signal, preview, modalOpen) {
  return new Promise(resolve => {
    const {video, notice} = chapter;
    let resume = modalOpen;
    const clearNotice = () => { notice.hidden = true; };

    function finish() {
      signal.removeEventListener('abort', cancel);
      video.removeEventListener('ended', finish);
      video.removeEventListener('error', fail);
      video.removeEventListener('playing', clearNotice);
      preview.removeEventListener('refit-demo-visibility', visibility);
      resolve();
    }

    function cancel() {
      video.pause();
      finish();
    }

    function fail() {
      notice.textContent = '이 시연을 불러오지 못했습니다.';
      notice.hidden = false;
      finish();
    }

    function start() {
      video.play().catch(error => {
        if (signal.aborted || error.name === 'AbortError') return;
        if (error.name === 'NotAllowedError') {
          notice.textContent = '카드 제목을 누르면 시연을 시작합니다.';
          notice.hidden = false;
        } else {
          fail();
        }
      });
    }

    function visibility(event) {
      if (event.detail) {
        resume = !video.paused && !video.ended;
        video.pause();
      } else if (resume) {
        resume = false;
        start();
      }
    }

    preview.addEventListener('refit-demo-visibility', visibility);
    signal.addEventListener('abort', cancel, {once: true});
    video.addEventListener('ended', finish);
    video.addEventListener('error', fail);
    video.addEventListener('playing', clearNotice);
    if (video.error) {
      fail();
      return;
    }
    if (!modalOpen) start();
  });
}
