const demoScreens = {
  rfp: 'hd/buyer-rfp',
  showroom: 'buyer-showroom',
  compare: 'hd/buyer-compare',
  review: 'buyer-reviews',
  bids: 'hd/supplier-bids',
  prepare: 'hd/supplier-preparation',
  workspace: 'supplier-files',
  history: 'hd/supplier-history',
};
const demoAssets = './assets/onboarding-tour/chapters/';

export function mountWorkflowZoom(hero, reducedMotion) {
  const template = document.querySelector('template[data-workflow-zoom]');
  const world = hero.querySelector('.role-layout');
  const focusView = template.content.firstElementChild.cloneNode(true);
  const anchor = focusView.querySelector('.workflow-focus-anchor');
  const closeButton = focusView.querySelector('.workflow-focus-back');
  const title = focusView.querySelector('h2');
  const task = focusView.querySelector('.workflow-focus-task');
  const roleLabel = focusView.querySelector('.workflow-focus-role');
  const note = focusView.querySelector('.workflow-focus-note');
  const link = focusView.querySelector('.workflow-focus-link');
  const screen = focusView.querySelector('.workflow-focus-screen');
  const mobileSource = screen.querySelector('source');
  const image = screen.querySelector('img');
  hero.append(focusView);

  let activeMarker;
  let returnButton;
  let camera;
  let timer;
  let onReturn;
  let paused = false;
  let closing = false;

  function focusTransform() {
    const offset = Math.min(Math.max(0, -hero.getBoundingClientRect().top),
      Math.max(0, hero.clientHeight - focusView.offsetHeight));
    focusView.style.setProperty('--focus-offset', `${offset}px`);
    const previous = world.style.transform;
    world.style.transform = 'none';
    const { left, top } = world.getBoundingClientRect();
    const point = activeMarker.getBoundingClientRect();
    const target = anchor.getBoundingClientRect();
    world.style.transform = previous;
    const scale = innerWidth < 760 ? 2.2 : 2.65;
    const x = target.left - left - (point.left + point.width / 2 - left) * scale;
    const y = target.top - top - (point.top + point.height / 2 - top) * scale;
    return `translate(${x}px, ${y}px) scale(${scale})`;
  }

  function moveCamera(transform, duration) {
    const from = getComputedStyle(world).transform;
    camera?.cancel();
    world.style.transform = transform;
    if (reducedMotion.matches) return Promise.resolve(true);
    const motion = world.animate([{ transform: from }, { transform }], {
      duration,
      easing: 'cubic-bezier(.24, .70, .18, 1)',
    });
    camera = motion;
    return motion.finished.then(() => {
      if (camera === motion) camera = undefined;
      return true;
    }, () => false);
  }

  function pause() {
    paused = true;
    clearTimeout(timer);
  }

  async function close(continueTour) {
    if (!activeMarker || closing) return;
    closing = true;
    pause();
    focusView.inert = true;
    hero.dataset.mapFocus = 'leaving';
    await moveCamera('none', 720);
    world.style.removeProperty('transform');
    delete hero.dataset.mapFocus;
    focusView.hidden = true;
    world.inert = false;
    activeMarker = undefined;
    closing = false;
    if (!continueTour) returnButton?.focus({ preventScroll: true });
    onReturn(continueTour);
  }

  closeButton.addEventListener('click', () => close(false));
  focusView.addEventListener('pointerdown', pause);
  focusView.addEventListener('focusin', pause);
  document.addEventListener('keydown', event => {
    if (event.key !== 'Escape' || !activeMarker) return;
    event.preventDefault();
    close(false);
  });
  window.addEventListener('resize', () => {
    if (hero.dataset.mapFocus === 'reading') world.style.transform = focusTransform();
  });

  function open({ button, marker, role, step, href, automatic }, done) {
    if (activeMarker || !marker) return false;
    if (automatic) {
      const { top, bottom } = hero.getBoundingClientRect();
      if (document.hidden || top < -innerHeight / 3 || bottom < innerHeight / 2 ||
          (document.activeElement !== document.body && !hero.contains(document.activeElement))) return false;
    }

    activeMarker = marker;
    returnButton = button;
    onReturn = done;
    paused = false;
    title.textContent = button.textContent;
    roleLabel.textContent = role === 'buyer' ? '사용기업' : '공급기업';
    focusView.dataset.role = role;
    task.textContent = step.task;
    link.hidden = !href;
    if (href) link.setAttribute('href', href);
    else link.removeAttribute('href');

    const demo = demoScreens[step.page];
    screen.hidden = !demo;
    note.hidden = Boolean(demo) || !step.note;
    note.textContent = step.note ?? '';
    if (demo) {
      mobileSource.srcset = `${demoAssets}${demo}-mobile.webp`;
      image.src = `${demoAssets}${demo}-desktop.webp`;
      image.alt = `${title.textContent} 리핏 체험판 화면`;
    }

    focusView.hidden = false;
    hero.dataset.mapFocus = 'entering';
    world.inert = true;
    moveCamera(focusTransform(), 900).then(arrived => {
      if (!arrived || closing) return;
      world.style.transform = focusTransform();
      hero.dataset.mapFocus = 'reading';
      focusView.inert = false;
      if (!automatic) closeButton.focus({ preventScroll: true });
      if (automatic && !paused) timer = setTimeout(() => close(true), 4700);
    });
    return true;
  }

  const device = matchMedia('(max-width: 620px)').matches ? 'mobile' : 'desktop';
  for (const page of ['rfp', 'compare', 'workspace']) {
    const preload = new Image();
    preload.src = `${demoAssets}${demoScreens[page]}-${device}.webp`;
  }

  return { open, pause };
}
