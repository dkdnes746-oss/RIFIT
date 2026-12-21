const frame = document.querySelector('#comparison-frame');
const preview = document.querySelector('.comparison-preview');
const error = document.querySelector('.comparison-error');
const root = document.documentElement;
const previewPage = './onboarding-workflow-r-preview.html?layout=journey&visual=motion&view=recap&v=r-final-route';
const stylesheet = './onboarding-workflow-card-styles.css?v=29';
const openGlassCard = new URLSearchParams(location.search).get('card') === 'glass';

function syncBackground() {
  const frameRoot = frame.contentDocument?.documentElement;
  if (frameRoot?.hasAttribute('data-frame-background')) {
    frameRoot.dataset.overviewBackground = root.dataset.overviewBackground;
  }
}

function failLoading() {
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

  const reviewCard = workflow.querySelector('.workflow-step-list > [data-label="r-loop"]');
  const reviewIcon = workflow.querySelector('[data-label="r-base"] > .workflow-recap-icon')?.cloneNode(true);
  const iconLabel = reviewIcon?.querySelector('.workflow-motion-paper b');
  if (reviewCard && iconLabel) {
    iconLabel.textContent = '선정';
    reviewIcon.querySelector('.workflow-motion-registration')?.classList.remove('workflow-motion-registration');
    reviewCard.append(reviewIcon);
  }

  for (const link of page.querySelectorAll('a[href]:not([href^="#"]), .workflow-focus-link')) {
    link.target = '_blank';
    link.rel = 'noopener';
  }
  const css = page.createElement('link');
  css.rel = 'stylesheet';
  css.href = stylesheet;
  Object.assign(page.documentElement.dataset, {
    overviewDesign: 'route',
    expandedDesign: 'glass',
    glassGradient: 'center',
    frameBackground: '',
    overviewBackground: root.dataset.overviewBackground,
  });
  css.addEventListener('error', failLoading, { once: true });
  css.addEventListener('load', async () => {
    await page.fonts.ready;
    if (frame.contentDocument !== page) return;
    syncBackground();
    const viewport = frame.contentWindow;
    const observer = new MutationObserver(() => {
      if (hero.dataset.mapFocus !== 'reading' || frame.clientWidth >= 960) return;
      requestAnimationFrame(() => {
        if (frame.contentDocument !== page || hero.dataset.mapFocus !== 'reading') return;
        const card = hero.querySelector('.workflow-focus-layout');
        viewport.scrollTo({ top: viewport.scrollY + card.getBoundingClientRect().top - 6, behavior: 'instant' });
      });
    });
    observer.observe(hero, { attributeFilter: ['data-map-focus'] });
    preview.setAttribute('aria-busy', 'false');
    if (openGlassCard) {
      requestAnimationFrame(() => {
        if (frame.contentDocument === page) workflow.querySelector('.workflow-step-list > li > button').click();
      });
    }
  }, { once: true });
  page.head.append(css);
});

new MutationObserver(syncBackground).observe(root, { attributeFilter: ['data-overview-background'] });
document.querySelector('#comparison-retry').addEventListener('click', () => {
  error.hidden = true;
  preview.setAttribute('aria-busy', 'true');
  frame.src = previewPage;
});
frame.src = previewPage;
