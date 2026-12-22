import { mountWorkflow } from './onboarding-workflow-preview.js?v=journey-approved-side-cards';
import { mountOnboardingSamples } from './onboarding-samples.js?v=9';

const header = document.querySelector('.site-header');

function updateMenuBackdrop() {
  header.toggleAttribute('data-menu-scrolled', window.scrollY > 8);
}

window.addEventListener('scroll', updateMenuBackdrop, { passive: true });
window.addEventListener('pageshow', updateMenuBackdrop);
updateMenuBackdrop();

function pressed(buttons, selected) {
  buttons.forEach(button => button.setAttribute('aria-pressed', String(button === selected)));
}

const summaryCharts = document.querySelector('.summary-trends');
const summaryTrends = [...summaryCharts.querySelectorAll('[data-summary-trend]')];
const summaryChoices = [...document.querySelectorAll('[data-summary-choice]')];
const signedPercent = new Intl.NumberFormat('ko-KR', {
  style: 'percent', minimumFractionDigits: 2, maximumFractionDigits: 2, signDisplay: 'exceptZero',
});

summaryChoices.forEach(button => {
  button.addEventListener('click', () => {
    pressed(summaryChoices, button);
    summaryCharts.dataset.activeTrend = button.dataset.summaryChoice;
  });
});

summaryTrends.forEach(trend => {
  const buttons = [...trend.querySelectorAll('[data-year]')];
  const amounts = buttons.map(button => Number(button.querySelector('.summary-value').textContent));
  const caption = trend.querySelector('[data-summary-delta]');
  buttons.forEach((button, index) => {
    button.addEventListener('click', () => {
      pressed(buttons, button);
      const previous = amounts[index - 1];
      const rate = previous ? (amounts[index] - previous) / Math.abs(previous) : null;
      const year = `${button.dataset.year}년`;
      caption.textContent = rate == null ? year : `${year} · ${signedPercent.format(rate).replace('-', '−')}`;
      caption.setAttribute('aria-label', rate == null ? '선택한 연도' : '전년 대비 변화');
      trend.toggleAttribute('data-decline', rate < 0);
    });
  });
});

if ('IntersectionObserver' in window) {
  const entrance = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      entry.target.setAttribute('data-entering', '');
      entrance.unobserve(entry.target);
    }
  }, { threshold: .4 });
  summaryTrends.forEach(trend => entrance.observe(trend));
}

const bidVideo = document.querySelector('#bids video');
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
if (bidVideo && 'IntersectionObserver' in window && !reducedMotion.matches) {
  const videoVisibility = new IntersectionObserver((entries, observer) => {
    if (reducedMotion.matches || !entries.some(entry => entry.intersectionRatio >= 0.5)) return;
    observer.disconnect();
    // Respect playback or seeking that the viewer started before the video was in view.
    if (!bidVideo.paused || bidVideo.currentTime > 0) return;
    bidVideo.currentTime = 0;
    bidVideo.play().catch(() => {
      // Native controls remain available if the browser blocks autoplay.
    });
  }, { threshold: 0.5 });
  videoVisibility.observe(bidVideo);
}

mountOnboardingSamples(pressed);
mountWorkflow();
