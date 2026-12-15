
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

export function tourPaths(origin, stops, bounds, stack = false) {
  if (!stops.length) return [];
  const first = stops[0];
  const originY = origin.y + (stack ? 10 : 20);
  const entryX = stack ? first.x : bounds.left - 12;
  const firstY = first.y;
  const paths = [roundedPath([origin, {x: origin.x, y: originY},
    {x: entryX, y: originY}, {x: entryX, y: firstY}, first])];
  for (let index = 1; index < stops.length; index++) {
    const previous = stops[index - 1];
    const current = stops[index];
    if (stack || Math.abs(current.y - previous.y) < 4) {
      paths.push(roundedPath([previous, {x: previous.x, y: current.y}, current]));
    } else {
      const edge = bounds.right - 4;
      paths.push(roundedPath([previous, {x: edge, y: previous.y},
        {x: edge, y: current.y}, current]));
    }
  }
  return paths;
}

export function createTourRunner(view) {
  let current;
  async function choose(role) {
    current?.abort();
    const run = new AbortController();
    current = run;
    const chapters = view.reset(role);
    for (const [index, chapter] of chapters.entries()) {
      await view.travel(index, run.signal);
      if (run.signal.aborted) return;
      view.reveal(chapter);
      await view.play(chapter, run.signal);
      if (run.signal.aborted) return;
    }
    if (current === run) view.finish(role);
  }
  return { choose, stop: () => current?.abort() };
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
  const mobile = matchMedia('(max-width: 760px)');
  let role;
  let activeButton;
  let chapters = [];
  let paths = [];
  let modalOpen = false;
  let lengths = [];
  let completed = 0;
  let movingIndex = -1;
  let movingProgress = 0;

  const route = createTourRunner({
    reset(nextRole) {
      role = nextRole;
      completed = 0;
      movingIndex = -1;
      movingProgress = 0;
      status.textContent = '';
      activeButton = controls.find(button => button.dataset.journeyRole === role);
      for (const button of controls) {
        button.setAttribute('aria-pressed', String(button === activeButton));
      }
      selectFullDemoRole(role);
      for (const chapter of chapters) chapter.video.pause();
      chapters = recordings[role].map(([id, label]) => {
        const element = template.content.firstElementChild.cloneNode(true);
        const video = element.querySelector('video');
        const source = mobile.matches ? 'mobile' : 'desktop';
        const media = `./assets/onboarding-tour/chapters/${role}-${id}-${source}`;
        video.poster = `${media}.webp`;
        video.src = `${media}.mp4`;
        video.setAttribute('aria-label', label + ' 시연');
        element.querySelector('h2').textContent = label;
        return {element, video, stop: element.querySelector('.role-journey__stop'),
          notice: element.querySelector('.role-journey__notice'), label};
      });
      chapterList.replaceChildren(...chapters.map(chapter => chapter.element));
      paths = chapters.map(() => {
        const path = document.createElementNS(svgNamespace, 'path');
        path.style.visibility = 'hidden';
        return path;
      });
      line.replaceChildren(...paths);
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
          if (!signal.aborted) completed = index + 1;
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
    reveal(chapter) {
      chapter.element.dataset.revealed = '';
      chapter.video.parentElement.inert = false;
      status.textContent = chapter.label + ' 시연';
    },
    play(chapter, signal) {
      if (reducedMotion.matches) return;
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
    if (mobile.matches) {
      origin.y += activeButton.offsetHeight / 2;
      origin.x = Math.max(origin.x, 12);
    } else {
      const segment = activeButton.parentElement.getBoundingClientRect();
      origin.x = segment.right - box.left + 5;
    }
    const geometry = tourPaths(origin, stops, {
      left: list.left - box.left, right: list.right - box.left,
    }, mobile.matches);
    lengths = paths.map((path, index) => {
      path.setAttribute('d', geometry[index]);
      return path.getTotalLength();
    });
    paint();
  }

  function paint() {
    for (const [index, path] of paths.entries()) {
      const length = lengths[index];
      const progress = reducedMotion.matches || index < completed ? 1 : index === movingIndex ? movingProgress : 0;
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
  new ResizeObserver(redraw).observe(root);
  mobile.addEventListener('change', () => void route.choose(role));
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
          notice.textContent = '재생을 누르면 시연을 시작합니다.';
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
