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
const travelScale = 1.32;
const cardFoldDuration = 320;
const cardFoldLead = 150;

export function mountWorkflowZoom(hero, reducedMotion, cameraRegion, useMotion) {
  const onboardingDraft = document.documentElement.hasAttribute('data-onboarding-draft');
  const template = document.querySelector('template[data-workflow-zoom]');
  const viewport = cameraRegion ?? hero;
  const world = cameraRegion?.querySelector('.workflow-journey-world') ?? hero.querySelector('.role-layout');
  const map = world.querySelector('.workflow-map');
  const backgroundMap = hero.querySelector('.workflow-journey-background');
  const routeBackdrop = onboardingDraft ? backgroundMap?.parentElement : null;
  const focusView = template.content.firstElementChild.cloneNode(true);
  const focusLayout = focusView.querySelector('.workflow-focus-layout');
  const anchor = focusView.querySelector('.workflow-focus-anchor');
  const closeButton = focusView.querySelector('.workflow-focus-back');
  const title = focusView.querySelector('h2');
  const task = focusView.querySelector('.workflow-focus-task');
  const description = task.parentElement;
  const roleLabel = focusView.querySelector('.workflow-focus-role');
  const note = focusView.querySelector('.workflow-focus-note');
  const link = focusView.querySelector('.workflow-focus-link');
  const screen = focusView.querySelector('.workflow-focus-screen');
  const picture = screen.querySelector('picture');
  const mobileSource = screen.querySelector('source');
  const image = screen.querySelector('img');
  const motion = focusView.querySelector('.workflow-motion');
  const motionLabel = motion.querySelector('[data-motion-label]');
  const motionScenes = [...motion.querySelectorAll('[data-motion]')];
  focusView.toggleAttribute('data-motion-view', Boolean(useMotion));
  if (useMotion) {
    motion.after(description, link);
    link.firstChild.textContent = '업무 화면으로 이동 ';
  }
  viewport.append(focusView);

  let activeMarker;
  let returnButton;
  let cameras = [];
  let cardAnimations = [];
  let timer;
  let onReturn;
  let paused = false;
  let automaticCard = false;
  let lastCard = false;
  let closing;

  function cardClips() {
    const bounds = routeBackdrop.getBoundingClientRect();
    const card = focusLayout.getBoundingClientRect();
    const origin = anchor.getBoundingClientRect();
    const style = getComputedStyle(focusLayout);
    const clearance = parseFloat(style.getPropertyValue('--focus-route-clearance')) || 0;
    const cardRadius = parseFloat(style.borderTopLeftRadius);

    function roundedOutline(frame, padding, scale) {
      const x = value => origin.left - frame.left + (value - origin.left) * scale;
      const y = value => origin.top - frame.top + (value - origin.top) * scale;
      const radius = (cardRadius + padding) * scale;
      const left = x(card.left - padding);
      const right = x(card.right + padding);
      const top = y(card.top - padding);
      const bottom = y(card.bottom + padding);
      return [
        `M ${left + radius} ${top} H ${right - radius} Q ${right} ${top} ${right} ${top + radius}`,
        `V ${bottom - radius} Q ${right} ${bottom} ${right - radius} ${bottom}`,
        `H ${left + radius} Q ${left} ${bottom} ${left} ${bottom - radius}`,
        `V ${top + radius} Q ${left} ${top} ${left + radius} ${top} Z`,
      ].join(' ');
    }

    // Match the rounded card and the opening in the route to the same light point.
    const outline = `M 0 0 H ${bounds.width} V ${bounds.height} H 0 Z`;
    const cutout = scale => `path(evenodd, "${outline} ${roundedOutline(bounds, clearance, scale)}")`;
    const panel = scale => `path("${roundedOutline(card, clearance, scale)}")`;
    return { panel, cutout };
  }

  function alignCardCutout() {
    if (!routeBackdrop || focusView.hidden || closing || cardAnimations.length) return;
    routeBackdrop.style.clipPath = cardClips().cutout(1);
  }

  function stopCardMotion() {
    for (const animation of cardAnimations) animation.cancel();
    cardAnimations = [];
  }

  function animateCard(opening, delay = 0) {
    if (!routeBackdrop || reducedMotion.matches) return 0;
    const { panel, cutout } = cardClips();
    const startPanel = getComputedStyle(focusLayout).clipPath;
    const startCutout = getComputedStyle(routeBackdrop).clipPath;
    const stillHidden = !opening && cardAnimations[0]?.effect.getComputedTiming().progress === 0;
    stopCardMotion();

    focusLayout.style.clipPath = opening ? '' : panel(0);
    routeBackdrop.style.clipPath = opening ? cutout(1) : '';
    if (stillHidden) return 0;

    const timing = {
      duration: opening ? 360 : cardFoldDuration,
      delay,
      easing: opening ? 'cubic-bezier(.22, .73, .23, 1)' : 'cubic-bezier(.17, .70, .24, 1)',
      fill: 'both',
    };
    const animations = [
      focusLayout.animate([
        { clipPath: opening ? panel(0) : startPanel === 'none' ? panel(1) : startPanel },
        { clipPath: panel(opening ? 1 : 0) },
      ], timing),
      routeBackdrop.animate([
        { clipPath: opening ? cutout(0) : startCutout === 'none' ? cutout(0) : startCutout },
        { clipPath: cutout(opening ? 1 : 0) },
      ], timing),
    ];
    cardAnimations = animations;
    Promise.allSettled(animations.map(animation => animation.finished)).then(() => {
      if (cardAnimations !== animations) return;
      stopCardMotion();
      if (opening) alignCardCutout();
    });
    return opening ? 0 : cardFoldLead;
  }

  if (routeBackdrop) {
    const cardResize = new ResizeObserver(alignCardCutout);
    cardResize.observe(focusLayout);
    cardResize.observe(routeBackdrop);
  }

  function measure() {
    const { left, top } = world.getBoundingClientRect();
    const matrix = new DOMMatrixReadOnly(getComputedStyle(world).transform);
    return { matrix, left: left - matrix.e, top: top - matrix.f };
  }

  function alignBackgroundMap(view = measure()) {
    if (!backgroundMap) return;
    const box = map.getBoundingClientRect();
    const frame = hero.getBoundingClientRect();
    const x = (box.left - view.left - view.matrix.e) / view.matrix.a;
    const y = (box.top - view.top - view.matrix.f) / view.matrix.d;
    Object.assign(backgroundMap.style, {
      left: `${view.left + x - frame.left}px`,
      top: `${view.top + y - frame.top}px`,
      width: `${box.width / view.matrix.a}px`,
      height: `${box.height / view.matrix.d}px`,
      transformOrigin: `${-x}px ${-y}px`,
    });
  }

  function stopCamera() {
    for (const animation of cameras) animation.cancel();
    cameras = [];
  }

  function setCameraTransform(transform) {
    world.style.transform = transform;
    if (backgroundMap) backgroundMap.style.transform = transform;
  }

  function transformAround(point, target, scale) {
    return `translate(${target.x - point.x * scale}px, ${target.y - point.y * scale}px) scale(${scale})`;
  }

  function localPoint(marker, view) {
    const point = marker.getBoundingClientRect();
    return {
      x: (point.left + point.width / 2 - view.left - view.matrix.e) / view.matrix.a,
      y: (point.top + point.height / 2 - view.top - view.matrix.f) / view.matrix.d,
    };
  }

  function travelTarget(view) {
    const area = viewport.getBoundingClientRect();
    const top = Math.max(area.top, 0);
    const bottom = Math.min(area.bottom, innerHeight);
    return {
      x: area.left + area.width * (cameraRegion || innerWidth < 760 ? .5 : .59) - view.left,
      y: (top + bottom) / 2 - view.top,
    };
  }

  function trackingRoute(route, start, units) {
    const area = viewport.getBoundingClientRect();
    if (reducedMotion.matches || activeMarker ||
        Math.min(area.bottom, innerHeight) - Math.max(area.top, 0) < innerHeight * .25) return undefined;

    const view = measure();
    const bounds = route.getBoundingClientRect();
    const originX = (bounds.left - view.left - view.matrix.e) / view.matrix.a;
    const originY = (bounds.top - view.top - view.matrix.f) / view.matrix.d;
    const scaleX = bounds.width / view.matrix.a / units;
    const scaleY = bounds.height / view.matrix.d / units;
    const startX = view.matrix.e + (originX + start.x * scaleX) * view.matrix.a;
    const startY = view.matrix.f + (originY + start.y * scaleY) * view.matrix.d;
    const target = travelTarget(view);
    alignBackgroundMap(view);
    stopCamera();
    setCameraTransform(view.matrix.toString());
    hero.setAttribute('data-map-tracking', '');

    return (point, progress) => {
      const blend = 1 - (1 - progress) ** 3;
      const scale = view.matrix.a + (travelScale - view.matrix.a) * blend;
      setCameraTransform(transformAround(
        { x: originX + point.x * scaleX, y: originY + point.y * scaleY },
        { x: startX + (target.x - startX) * blend, y: startY + (target.y - startY) * blend },
        scale,
      ));
    };
  }

  function focusTransform() {
    if (cameraRegion && !screen.hidden) {
      const remainder = focusView.offsetHeight - picture.offsetHeight;
      focusView.style.setProperty('--journey-shot-height-cap', `${Math.max(60, viewport.clientHeight - remainder - 2)}px`);
    }
    if (!onboardingDraft) {
      const offset = Math.min(Math.max(0, -viewport.getBoundingClientRect().top),
        Math.max(0, viewport.clientHeight - focusView.offsetHeight));
      focusView.style.setProperty('--focus-offset', `${offset}px`);
    }
    const view = measure();
    alignBackgroundMap(view);
    const target = anchor.getBoundingClientRect();
    return transformAround(
      localPoint(activeMarker, view),
      { x: target.left - view.left, y: target.top - view.top },
      innerWidth < 760 ? 4.15 : 4.8,
    );
  }

  function moveCamera(transform, duration, easing = 'cubic-bezier(.24, .70, .18, 1)', delay = 0) {
    const from = getComputedStyle(world).transform;
    stopCamera();
    setCameraTransform(transform);
    if (reducedMotion.matches) return Promise.resolve(true);
    const frames = [{ transform: from }, { transform }];
    const timing = { duration, easing, delay, fill: 'backwards' };
    const motion = world.animate(frames, timing);
    cameras = [motion];
    if (backgroundMap) cameras.push(backgroundMap.animate(frames, timing));
    return motion.finished.then(() => {
      if (cameras[0] === motion) cameras = [];
      return true;
    }, () => false);
  }

  function pause() {
    paused = true;
    clearTimeout(timer);
  }

  function scheduleAutoClose() {
    clearTimeout(timer);
    timer = setTimeout(() => close(true), useMotion ? 3000 : cameraRegion ? 3600 : 4700);
  }

  function resume() {
    if (!activeMarker) return false;
    if (!closing) {
      automaticCard = true;
      paused = false;
      if (hero.dataset.mapFocus === 'reading') scheduleAutoClose();
    }
    return true;
  }

  function resetTracking(smooth = false) {
    if (activeMarker || !hero.hasAttribute('data-map-tracking')) return;
    if (smooth) {
      moveCamera('none', useMotion ? 460 : 570).then(finished => {
        if (finished && !activeMarker && world.style.transform === 'none') {
          hero.removeAttribute('data-map-tracking');
        }
      });
    } else {
      hero.removeAttribute('data-map-tracking');
      stopCamera();
      setCameraTransform('');
    }
  }

  function close(continueTour) {
    if (activeMarker) closing ??= finishClose(continueTour);
    return closing;
  }

  function dismiss() {
    if (!activeMarker) return;
    hero.setAttribute('data-map-switching', '');
    return close(false);
  }

  function clearFocus() {
    hero.removeAttribute('data-map-focus');
    hero.removeAttribute('data-map-returning');
    hero.removeAttribute('data-map-switching');
    stopCardMotion();
    focusLayout.style.removeProperty('clip-path');
    routeBackdrop?.style.removeProperty('clip-path');
    focusView.hidden = true;
    focusView.inert = true;
    world.inert = false;
    activeMarker = undefined;
    closing = undefined;
  }

  function resetOverview() {
    pause();
    stopCamera();
    setCameraTransform('');
    hero.removeAttribute('data-map-tracking');
    clearFocus();
  }

  async function finishClose(continueTour) {
    pause();
    focusView.inert = true;
    hero.dataset.mapFocus = 'leaving';
    const returning = lastCard && !hero.hasAttribute('data-map-switching') && !reducedMotion.matches;
    hero.toggleAttribute('data-map-returning', returning);
    const resumeTracking = continueTour && !returning && !reducedMotion.matches;
    const returnDuration = returning ? 1060 : useMotion ? 600 : 720;
    const easing = onboardingDraft ? 'cubic-bezier(.25, .26, .06, 1)' : undefined;
    const marker = activeMarker;
    const cameraDelay = animateCard(false);
    if (resumeTracking) {
      const view = measure();
      const finished = await moveCamera(transformAround(localPoint(marker, view), travelTarget(view), travelScale), returnDuration, easing, cameraDelay);
      if (!finished || activeMarker !== marker) return;
      hero.setAttribute('data-map-tracking', '');
    }
    const switching = hero.hasAttribute('data-map-switching');
    if (!resumeTracking || switching) {
      const finished = await moveCamera('none', switching && useMotion ? 440 : returnDuration, easing, resumeTracking ? 0 : cameraDelay);
      if (!finished || activeMarker !== marker) return;
      setCameraTransform('');
      hero.removeAttribute('data-map-tracking');
    }
    const switchedRole = hero.hasAttribute('data-map-switching');
    clearFocus();
    if (!switchedRole) {
      if (!continueTour) returnButton?.focus({ preventScroll: true });
      onReturn(continueTour);
    }
  }

  closeButton.addEventListener('click', () => close(false));
  focusView.addEventListener('pointerdown', event => {
    if (!onboardingDraft || event.target.closest('button, a')) pause();
  });
  focusView.addEventListener('focusin', pause);
  document.addEventListener('keydown', event => {
    if (event.key !== 'Escape' || !activeMarker) return;
    event.preventDefault();
    close(false);
  });
  window.addEventListener('resize', () => {
    if (hero.dataset.mapFocus === 'reading') setCameraTransform(focusTransform());
    else alignBackgroundMap();
    alignCardCutout();
  });

  function sceneFor(step) {
    const page = step.previewPage ?? step.page;
    return useMotion ? motionScenes.find(scene => scene.dataset.motion === page) : undefined;
  }

  function stageIcon(step) {
    const icon = sceneFor(step)?.querySelector('.workflow-motion-icon');
    if (!icon) return null;
    const recap = document.createElement('span');
    recap.className = 'workflow-recap-icon';
    recap.setAttribute('aria-hidden', 'true');
    recap.append(icon.cloneNode(true));
    return recap;
  }

  function open({ button, marker, role, step, href, automatic, keepFocus, lastInTour = false }, done) {
    if (activeMarker || !marker) return false;
    if (automatic && !keepFocus) {
      const { top, bottom } = hero.getBoundingClientRect();
      if (document.hidden || (!cameraRegion && (top < -innerHeight / 3 || bottom < innerHeight / 2)) ||
          (document.activeElement !== document.body && !hero.contains(document.activeElement))) return false;
      if (cameraRegion) {
        const area = cameraRegion.getBoundingClientRect();
        if (Math.min(area.bottom, innerHeight) - Math.max(area.top, 0) < Math.min(area.height * .35, 220)) return false;
      }
    }

    activeMarker = marker;
    returnButton = button;
    onReturn = done;
    paused = false;
    automaticCard = automatic;
    lastCard = lastInTour;
    const company = role === 'buyer' ? '사용기업' : '공급기업';
    title.textContent = useMotion ? step.stage : step.feature ?? button.textContent;
    roleLabel.textContent = step.feature && !useMotion ? `${company} · ${step.stage}` : company;
    focusView.dataset.role = role;
    task.textContent = useMotion ? step.caption ?? step.task : step.task;
    link.hidden = !href;
    if (href) link.setAttribute('href', href);
    else link.removeAttribute('href');

    const previewPage = step.previewPage ?? step.page;
    const demo = useMotion ? undefined : demoScreens[previewPage];
    const scene = sceneFor(step);
    screen.hidden = !demo;
    motion.hidden = !scene;
    task.hidden = Boolean(scene);
    description.hidden = Boolean(scene);
    for (const item of motionScenes) item.hidden = item !== scene;
    if (scene) {
      scene.querySelector('.workflow-motion-feature').textContent = step.feature;
      motionLabel.textContent = `${step.feature} 동작 미리보기`;
    }
    note.hidden = Boolean(scene) || !step.note || (Boolean(demo) && !cameraRegion);
    note.textContent = step.note ?? '';
    if (demo) {
      mobileSource.srcset = `${demoAssets}${demo}-mobile.webp`;
      image.src = `${demoAssets}${demo}-desktop.webp`;
      image.alt = `${title.textContent} 리핏 체험판 화면`;
    }

    focusView.hidden = false;
    hero.dataset.mapFocus = 'entering';
    hero.removeAttribute('data-map-tracking');
    alignCardCutout();
    const { viewBox } = map;
    for (const plane of backgroundMap ? [map, backgroundMap] : [map]) {
      plane.style.setProperty('--map-spot-x', `${100 * marker.cx.baseVal.value / viewBox.baseVal.width}%`);
      plane.style.setProperty('--map-spot-y', `${100 * marker.cy.baseVal.value / viewBox.baseVal.height}%`);
    }
    world.inert = true;
    const focusDuration = useMotion ? 760 : 900;
    const camera = moveCamera(focusTransform(), focusDuration);
    animateCard(true, focusDuration - 170);
    camera.then(arrived => {
      if (!arrived || closing) return;
      setCameraTransform(focusTransform());
      hero.dataset.mapFocus = 'reading';
      focusView.inert = false;
      if (!automatic && !keepFocus) closeButton.focus({ preventScroll: true });
      if (automaticCard && !paused) scheduleAutoClose();
    });
    return true;
  }

  const device = matchMedia('(max-width: 620px)').matches ? 'mobile' : 'desktop';
  if (!useMotion) {
    for (const page of ['rfp', 'compare', 'workspace']) {
      const preload = new Image();
      preload.src = `${demoAssets}${demoScreens[page]}-${device}.webp`;
    }
  }

  return { open, pause, resume, dismiss, trackingRoute, resetTracking, resetOverview, stageIcon };
}
