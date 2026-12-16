const frame = document.querySelector('#comparison-frame');
const preview = document.querySelector('.comparison-preview');
const error = document.querySelector('.comparison-error');
const designButtons = [...document.querySelectorAll('[data-design]')];
const stages = document.querySelector('#comparison-step');
const replay = document.querySelector('#comparison-replay');
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const previewPage = './onboarding-workflow-r-preview.html?layout=journey&visual=motion&v=r-card-aligned';
const stylesheet = './onboarding-workflow-card-styles.css?v=1';
let activeDesign = designButtons[0].dataset.design;
let controls;
let requestedStage = null;

function selectDesign(selected) {
  activeDesign = selected.dataset.design;
  designButtons.forEach(button => button.setAttribute('aria-pressed', String(button === selected)));
  if (controls) {
    controls.page.documentElement.dataset.cardDesign = activeDesign;
    if (!controls.focus.hidden) alignStage();
    frame.contentWindow.dispatchEvent(new Event('resize'));
    revealCardAnimation();
  }
}

function scene() {
  return controls?.focus.querySelector('.workflow-motion-scene:not([hidden])');
}

function revealCardAnimation() {
  if (reducedMotion.matches) return;
  scene()?.getAnimations({ subtree: true }).forEach(animation => {
    animation.currentTime = 0;
    animation.play();
  });
}

function alignStage() {
  const { header, region } = controls;
  const { top } = region.getBoundingClientRect();
  const inset = header.offsetHeight + 12;
  if (frame.clientWidth < 960 || top < inset) {
    frame.contentWindow.scrollBy({ top: top - inset, behavior: 'instant' });
  }
}

function syncStage() {
  const { focus, hero, path, buttons, title } = controls;
  const motionState = hero.dataset.mapFocus;
  if (motionState === 'entering' || motionState === 'leaving') return;

  const current = focus.hidden ? '' : title.textContent;
  if (requestedStage !== null && current !== requestedStage) {
    stages.disabled = true;
    replay.disabled = true;
    if (!focus.hidden) {
      path.click();
    } else {
      alignStage();
      buttons.get(requestedStage)?.click();
    }
    return;
  }

  const ready = requestedStage !== null;
  requestedStage = null;
  stages.value = current;
  stages.disabled = false;
  replay.disabled = focus.hidden || reducedMotion.matches || !scene();
  if (ready) {
    if (current) {
      alignStage();
      const play = hero.querySelector('[data-flow-play]');
      if (play.textContent === '흐름 멈추기') play.click();
    }
    preview.setAttribute('aria-busy', 'false');
  }
}

function failLoading() {
  controls = undefined;
  stages.disabled = true;
  replay.disabled = true;
  preview.setAttribute('aria-busy', 'false');
  error.hidden = false;
}

frame.addEventListener('load', () => {
  if (!frame.hasAttribute('src')) return;
  const page = frame.contentDocument;
  const hero = page?.querySelector('.workflow-hero');
  if (!hero) {
    failLoading();
    return;
  }
  const buttons = new Map([...hero.querySelectorAll('.workflow-step-list > li > button')]
    .map(button => [button.textContent, button]));
  if (!buttons.size) {
    failLoading();
    return;
  }
  const focus = page.querySelector('.workflow-focus');
  controls = {
    page, hero, focus, buttons,
    header: page.querySelector('.site-header'),
    region: page.querySelector('.workflow-journey-viewport'),
    title: focus.querySelector('h2'),
    path: focus.querySelector('.workflow-focus-back'),
  };
  for (const link of page.querySelectorAll('a[href]:not([href^="#"]), .workflow-focus-link')) {
    link.target = '_blank';
    link.rel = 'noopener';
  }
  stages.replaceChildren(new Option('전체 R 경로', ''), ...[...buttons.keys()].map(name => new Option(name)));
  const css = page.createElement('link');
  css.rel = 'stylesheet';
  css.href = stylesheet;
  page.documentElement.dataset.cardDesign = activeDesign;
  css.addEventListener('error', failLoading, { once: true });
  css.addEventListener('load', async () => {
    await page.fonts.ready;
    if (page !== controls?.page) return;
    requestedStage = buttons.keys().next().value;
    new MutationObserver(syncStage).observe(hero, { attributes: true, attributeFilter: ['data-map-focus'] });
    syncStage();
  }, { once: true });
  page.head.append(css);
});

designButtons.forEach(button => button.addEventListener('click', () => selectDesign(button)));
stages.addEventListener('change', () => {
  requestedStage = stages.value;
  syncStage();
});
replay.addEventListener('click', revealCardAnimation);
reducedMotion.addEventListener('change', () => { if (controls) syncStage(); });
document.querySelector('#comparison-retry').addEventListener('click', () => {
  error.hidden = true;
  preview.setAttribute('aria-busy', 'true');
  frame.src = previewPage;
});

frame.src = previewPage;
