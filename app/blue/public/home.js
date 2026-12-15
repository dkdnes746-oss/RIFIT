import { mountScene } from './scene.js';
import { mountOnboardingSamples } from './onboarding-samples.js?v=20261215-news';

async function showSampleEntries() {
  const response = await fetch(new URL('./entry-config.json', import.meta.url), { cache: 'no-store' });
  if (!response.ok || (await response.json()).showSampleEntries !== true) return;
  document.querySelectorAll('[data-sample-entry]').forEach((entry) => { entry.hidden = false; });
  document.querySelectorAll('[data-sample-label]').forEach((label) => { label.hidden = true; });
}

showSampleEntries().catch(() => {});

const features = {
  company: { label: '기업요약', description: '전문 분야와 3개년 재무 흐름을 한 화면에서 비교합니다.', deck: 2 },
  bids: { label: '입찰 정보', description: '업무 분야에 맞는 공공기관·민간기업 입찰을 확인합니다.', deck: 1 },
  archive: { label: 'RFP 관리', description: '요구 서류를 점검하고 제출 일시와 이력을 팀에 남깁니다.', deck: 0 },
};

function pressed(buttons, selected) {
  buttons.forEach(button => button.setAttribute('aria-pressed', String(button === selected)));
}

const sceneRoot = document.querySelector('#refit-scene');
const scene = mountScene(sceneRoot, document.querySelector('#scene-canvas'));
const featureButtons = [...document.querySelectorAll('.scene-switch button[data-feature]')];
const featureCaption = document.querySelector('#scene-caption');
const featureLink = document.querySelector('#scene-link');

featureButtons.forEach(button => {
  button.addEventListener('click', () => {
    const key = button.dataset.feature;
    const feature = features[key];
    pressed(featureButtons, button);
    sceneRoot.dataset.activeFeature = key;
    featureCaption.textContent = feature.description;
    featureLink.href = `#${key}`;
    featureLink.setAttribute('aria-label', `${feature.label} 자세히 보기`);
    scene.select(feature.deck);
  });
});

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
