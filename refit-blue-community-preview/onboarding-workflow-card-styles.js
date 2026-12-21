const frame = document.querySelector('#comparison-frame');
const preview = document.querySelector('.comparison-preview');
const error = document.querySelector('.comparison-error');
const designButtons = [...document.querySelectorAll('[data-design]')];
const expandedButtons = [...document.querySelectorAll('[data-expanded]')];
const background = document.querySelector('#comparison-background');
const replay = document.querySelector('#comparison-replay');
const root = document.documentElement;
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const previewPage = './onboarding-workflow-r-preview.html?layout=journey&visual=motion&view=recap&v=r-solid-overview';
const stylesheet = './onboarding-workflow-card-styles.css?v=28';
const params = new URLSearchParams(location.search);
const gradient = params.get('gradient');
const glassButton = expandedButtons.find(button => button.dataset.expanded === 'glass');
const openGlassCard = params.get('card') === 'glass';
let activeDesign = designButtons[0].dataset.design;
let activeExpanded = expandedButtons.find(button => button.getAttribute('aria-pressed') === 'true').dataset.expanded;
let overview;

function syncBackground() {
  const mode = root.dataset.overviewBackground;
  background.setAttribute('aria-pressed', String(mode === 'white'));
  document.querySelector('meta[name="theme-color"]').content = mode === 'white' ? '#ffffff' : '#071322';
  if (overview) overview.page.documentElement.dataset.overviewBackground = mode;
}

function syncControls() {
  const { hero, workflow } = overview;
  const focusState = hero.dataset.mapFocus;
  const ready = focusState === 'reading' ? Boolean(activeScene()) :
    !focusState && !hero.hasAttribute('data-map-tracking') && workflow.hasAttribute('data-journey-recap');
  replay.disabled = reducedMotion.matches || !ready;
  if (focusState === 'reading' && frame.clientWidth < 960) {
    requestAnimationFrame(() => {
      if (overview?.hero !== hero || hero.dataset.mapFocus !== 'reading') return;
      const card = hero.querySelector('.workflow-focus-layout');
      const viewport = frame.contentWindow;
      viewport.scrollTo({ top: viewport.scrollY + card.getBoundingClientRect().top - 6, behavior: 'instant' });
    });
  }
}

function activeScene() {
  return overview.hero.querySelector('.workflow-focus:not([hidden]) .workflow-motion:not([hidden]) .workflow-motion-scene:not([hidden])');
}

function revealIcons() {
  if (replay.disabled) return;
  const scene = activeScene();
  const icons = scene ? [scene] : overview.workflow.querySelectorAll('.workflow-recap-icon');
  for (const icon of icons) {
    for (const animation of icon.getAnimations({ subtree: true })) {
      animation.currentTime = 0;
      animation.play();
    }
  }
}

function alignRegion() {
  const region = overview.hero.querySelector('.workflow-journey-viewport');
  const header = overview.page.querySelector('.site-header');
  const top = region.getBoundingClientRect().top;
  if (frame.clientWidth < 960 || top < header.offsetHeight || top > frame.clientHeight / 2) {
    const viewport = frame.contentWindow;
    viewport.scrollTo({ top: viewport.scrollY + top - header.offsetHeight - 4, behavior: 'instant' });
  }
}

function selectExpanded(selected) {
  activeExpanded = selected.dataset.expanded;
  for (const button of expandedButtons) {
    button.setAttribute('aria-pressed', String(button === selected));
  }
  if (!overview) return;
  overview.page.documentElement.dataset.expandedDesign = activeExpanded;
  if (!overview.hero.hasAttribute('data-map-focus') && !overview.hero.hasAttribute('data-map-tracking')) {
    alignRegion();
    overview.workflow.querySelector('.workflow-step-list > li > button').click();
  }
}

function selectDesign(selected) {
  activeDesign = selected.dataset.design;
  for (const button of designButtons) {
    button.setAttribute('aria-pressed', String(button === selected));
  }
  if (!overview) return;
  overview.page.documentElement.dataset.overviewDesign = activeDesign;
  if (overview.hero.dataset.mapFocus === 'reading') {
    overview.hero.querySelector('.workflow-focus-back').click();
  } else {
    revealIcons();
  }
}

function failLoading() {
  overview = undefined;
  replay.disabled = true;
  preview.setAttribute('aria-busy', 'false');
  error.hidden = false;
}

frame.addEventListener('load', () => {
  if (!frame.hasAttribute('src')) return;
  const page = frame.contentDocument;
  const hero = page?.querySelector('.workflow-hero');
  const workflow = hero?.querySelector('[data-workflow]');
  if (!workflow?.hasAttribute('data-journey-recap')) {
    failLoading();
    return;
  }

  if (gradient === 'center') {
    const reviewCard = workflow.querySelector('.workflow-step-list > [data-label="r-loop"]');
    const reviewIcon = workflow.querySelector('[data-label="r-base"] > .workflow-recap-icon')?.cloneNode(true);
    const iconLabel = reviewIcon?.querySelector('.workflow-motion-paper b');
    if (reviewCard && iconLabel) {
      iconLabel.textContent = '선정';
      reviewIcon.querySelector('.workflow-motion-registration')?.classList.remove('workflow-motion-registration');
      reviewCard.append(reviewIcon);
    }
  }

  for (const link of page.querySelectorAll('a[href]:not([href^="#"]), .workflow-focus-link')) {
    link.target = '_blank';
    link.rel = 'noopener';
  }
  const css = page.createElement('link');
  css.rel = 'stylesheet';
  css.href = stylesheet;
  page.documentElement.dataset.overviewDesign = activeDesign;
  page.documentElement.dataset.expandedDesign = activeExpanded;
  page.documentElement.setAttribute('data-frame-background', '');
  if (gradient === 'reverse' || gradient === 'center') page.documentElement.dataset.glassGradient = gradient;
  page.documentElement.dataset.overviewBackground = root.dataset.overviewBackground;
  css.addEventListener('error', failLoading, { once: true });
  css.addEventListener('load', async () => {
    await page.fonts.ready;
    overview = { page, hero, workflow };
    syncBackground();
    const observer = new MutationObserver(syncControls);
    observer.observe(hero, { attributeFilter: ['data-map-focus', 'data-map-tracking'] });
    observer.observe(workflow, { attributeFilter: ['data-journey-recap'] });
    syncControls();
    preview.setAttribute('aria-busy', 'false');
    if (openGlassCard && activeExpanded === 'glass') selectExpanded(glassButton);
    else if (frame.clientWidth < 960) alignRegion();
  }, { once: true });
  page.head.append(css);
});

for (const button of designButtons) {
  button.addEventListener('click', () => selectDesign(button));
}
for (const button of expandedButtons) {
  button.addEventListener('click', () => selectExpanded(button));
}
new MutationObserver(syncBackground).observe(root, { attributeFilter: ['data-overview-background'] });
syncBackground();
background.addEventListener('click', () => {
  root.dataset.overviewBackground = root.dataset.overviewBackground === 'white' ? 'navy' : 'white';
});
replay.addEventListener('click', revealIcons);
reducedMotion.addEventListener('change', () => { if (overview) syncControls(); });
document.querySelector('#comparison-retry').addEventListener('click', () => {
  error.hidden = true;
  preview.setAttribute('aria-busy', 'true');
  frame.src = previewPage;
});

if (openGlassCard || gradient === 'center') selectExpanded(glassButton);
frame.src = previewPage;
