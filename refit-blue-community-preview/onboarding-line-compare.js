import { roundedPath } from './role-journey.js?v=aligned-cards';

const root = document.querySelector('[data-comparison-journey]');
const header = document.querySelector('.site-header');
const guideLayer = root.querySelector('[data-line-guides]');
const activeLayer = root.querySelector('[data-line-active]');
const point = root.querySelector('[data-line-point]');
const list = root.querySelector('[data-line-chapters]');
const template = root.querySelector('[data-line-chapter]');
const options = [...document.querySelectorAll('[data-line-option]')];
const roles = [...root.querySelectorAll('[data-line-role]')];
const mobile = matchMedia('(max-width: 900px)');
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const svg = 'http://www.w3.org/2000/svg';
const records = {
  buyer: ['대시보드', '업체비교', 'RFP 등록'],
  supplier: ['입찰공고', 'Workspace'],
};

let variant = 'a';
let selected = roles[0];
let cards = [];
let guides = [];
let traces = [];
let lengths = [];
let progress = [];
let moving = -1;
let frame;

function center(element, box) {
  const rect = element.getBoundingClientRect();
  return { x: rect.left - box.left + rect.width / 2, y: rect.top - box.top + rect.height / 2 };
}

function createPath(className) {
  const path = document.createElementNS(svg, 'path');
  if (className) path.setAttribute('class', className);
  return path;
}

function draw() {
  const heading = root.querySelector('.role-journey__intro');
  const stage = root.querySelector('.role-journey__stage').getBoundingClientRect();
  const first = cards[0].element.getBoundingClientRect();
  const last = cards.at(-1).element.getBoundingClientRect();
  root.parentElement.style.setProperty('--role-header-height', header.offsetHeight + 'px');
  if (!mobile.matches) {
    heading.style.setProperty('--journey-copy-top', Math.max(0, first.top - stage.top) + 'px');
    heading.style.setProperty('--journey-copy-span', last.bottom - first.top + 'px');
  }

  const box = root.getBoundingClientRect();
  const stops = cards.map(card => center(card.stop, box));
  const origin = center(selected, box);
  const stageX = stage.left - box.left;
  let entry;
  if (mobile.matches) {
    origin.y += selected.offsetHeight / 2;
    const leadY = origin.y + 11;
    const leadX = stageX + 9;
    const attachY = (stops[0].y + stops.at(-1).y) / 2 + 9;
    entry = roundedPath([origin, { x: origin.x, y: leadY }, { x: leadX, y: leadY },
      { x: leadX, y: attachY }], 9);
    origin.y = attachY;
  } else {
    origin.x = selected.parentElement.getBoundingClientRect().right - box.left + 5;
    entry = `M ${origin.x} ${origin.y}`;
  }

  const available = stops[0].x - stageX;
  const position = { a: .25, b: .78, c: .46 };
  const x = stageX + available * position[variant];
  const trunk = entry + ` H ${x}`;
  const paths = stops.map((stop, index) => {
    const delta = stop.y - origin.y;
    if (variant === 'c') {
      const diagonal = Math.min(Math.abs(delta), (stop.x - x) * .42, 72);
      const start = { x, y: origin.y };
      const bend = { x, y: stop.y - Math.sign(delta) * diagonal };
      const exit = { x: x + diagonal, y: stop.y };
      return trunk + roundedPath([start, bend, exit, stop], 13).replace(/^M [^ ]+ [^ ]+/, '');
    }
    if (variant === 'b') return trunk + ` V ${stop.y} H ${stop.x}`;
    const outer = index === 0 || index === stops.length - 1;
    const radius = outer ? Math.min(22, Math.abs(delta) / 2) : 0;
    return radius
      ? trunk + ` V ${stop.y - Math.sign(delta) * radius} Q ${x} ${stop.y} ${x + radius} ${stop.y} H ${stop.x}`
      : trunk + ` V ${stop.y} H ${stop.x}`;
  });

  lengths = traces.map((trace, index) => {
    guides[index].setAttribute('d', paths[index]);
    trace.setAttribute('d', paths[index]);
    return trace.getTotalLength();
  });
  paint();
}

function paint() {
  for (const [index, trace] of traces.entries()) {
    const amount = progress[index];
    trace.style.visibility = amount > 0 ? 'visible' : 'hidden';
    trace.style.strokeDasharray = amount === 1 ? 'none' : lengths[index] + ' ' + lengths[index];
    trace.style.strokeDashoffset = String(lengths[index] * (1 - amount));
    cards[index].element.toggleAttribute('data-revealed', amount === 1);
  }
  if (moving === -1 || reduced.matches) {
    point.setAttribute('visibility', 'hidden');
    return;
  }
  const position = traces[moving].getPointAtLength(lengths[moving] * progress[moving]);
  point.setAttribute('cx', position.x);
  point.setAttribute('cy', position.y);
  point.setAttribute('visibility', 'visible');
}

function play(indexes = [...cards.keys()]) {
  cancelAnimationFrame(frame);
  progress = cards.map(() => 0);
  moving = -1;
  if (reduced.matches) {
    for (const index of indexes) progress[index] = 1;
    paint();
    return;
  }

  let stage = 0;
  let began;
  function step(time) {
    const index = indexes[stage];
    began ??= time;
    moving = index;
    const segmentTime = Math.min(920, Math.max(560, lengths[index] * 1.45));
    const elapsed = Math.min(1, (time - began) / segmentTime);
    progress[index] = elapsed * elapsed * (3 - 2 * elapsed);
    if (elapsed === 1) {
      moving = -1;
      began = undefined;
      stage++;
    }
    paint();
    if (stage < indexes.length) frame = requestAnimationFrame(step);
  }
  paint();
  frame = requestAnimationFrame(step);
}

function renderRole(button) {
  selected = button;
  for (const role of roles) role.setAttribute('aria-pressed', String(role === button));
  cards = records[button.dataset.lineRole].map((label, index) => {
    const element = template.content.firstElementChild.cloneNode(true);
    const control = element.querySelector('button');
    control.textContent = label;
    control.setAttribute('aria-label', label + ' 연결선 보기');
    control.addEventListener('click', () => play([index]));
    return { element, stop: element.querySelector('.role-journey__stop') };
  });
  list.replaceChildren(...cards.map(card => card.element));
  guides = cards.map(() => createPath('role-journey__guide'));
  traces = cards.map(() => createPath());
  guideLayer.replaceChildren(...guides);
  activeLayer.replaceChildren(...traces);
  progress = cards.map(() => 0);
  moving = -1;
  draw();
  play();
}

for (const option of options) {
  option.addEventListener('click', () => {
    variant = option.dataset.lineOption;
    for (const other of options) other.setAttribute('aria-pressed', String(other === option));
    draw();
    play();
  });
}
for (const role of roles) role.addEventListener('click', () => renderRole(role));
document.querySelector('[data-line-replay]').addEventListener('click', () => play());

renderRole(selected);
const layout = new ResizeObserver(draw);
layout.observe(root);
layout.observe(header);
layout.observe(root.querySelector('.role-journey__intro'));
document.fonts.ready.then(draw);
mobile.addEventListener('change', draw);
reduced.addEventListener('change', () => play());
