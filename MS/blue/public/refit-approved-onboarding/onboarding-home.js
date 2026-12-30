import { mountWorkflow } from './onboarding-workflow-preview.js?v=journey-sales-copy';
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

function mountFilm() {
  const video = document.getElementById('refit-film');
  const start = document.querySelector('.film-start');
  const chapters = [...document.querySelectorAll('.film-chapters button')];
  const status = document.querySelector('.film-status');
  const heroLink = document.getElementById('hero-film-link');
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  // A user pause or the end of the film should survive scrolling and tab switches.
  let autoStart = true;
  let inView = false;
  const showStatus = text => {
    status.textContent = text;
    status.hidden = !text;
  };
  function markChapter() {
    const index = chapters.findLastIndex(button => video.currentTime >= Number(button.dataset.time));
    chapters.forEach((button, i) => {
      if (i === index) button.setAttribute('aria-current', 'true');
      else button.removeAttribute('aria-current');
    });
  }
  function cover() {
    start.hidden = false;
    video.controls = false;
    if (video.error) {
      showStatus('영상을 불러오지 못했습니다. 재생 버튼으로 다시 시도해 주세요.');
      start.setAttribute('aria-label', '영상 다시 불러오기');
    } else {
      start.setAttribute('aria-label', '처음부터 재생');
    }
  }
  async function playFrom(seconds, focusPlayer = false) {
    autoStart = false;
    if (video.error) video.load();
    video.controls = true;
    start.hidden = true;
    if (focusPlayer) video.focus({ preventScroll: true });
    showStatus('영상을 불러오는 중입니다.');
    video.currentTime = seconds;
    try {
      await video.play();
      showStatus('');
    } catch (error) {
      if (error.name === 'AbortError') return;
      cover();
      if (!video.error) showStatus('영상의 재생 버튼을 눌러 주세요.');
    }
  }
  start.addEventListener('click', () => playFrom(0, true));
  heroLink.addEventListener('click', event => {
    if (event.button || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    playFrom(0);
  });
  for (const button of chapters) {
    button.addEventListener('click', () => {
      // A short viewport can scroll the player under the floating menu.
      const top = header.querySelector('nav').getBoundingClientRect().bottom + 12;
      const rect = video.getBoundingClientRect();
      if (rect.top < top || rect.bottom > window.innerHeight) {
        const room = Math.max(0, window.innerHeight - top - rect.height);
        window.scrollBy({ top: rect.top - top - room * .25, behavior: 'instant' });
      }
      playFrom(Number(button.dataset.time));
    });
  }
  video.addEventListener('playing', () => {
    if (!video.paused) autoStart = false;
    showStatus('');
  });
  video.addEventListener('timeupdate', markChapter);
  video.addEventListener('error', cover);
  video.addEventListener('ended', () => {
    autoStart = false;
    const restoreFocus = document.activeElement === video;
    video.load();
    cover();
    markChapter();
    if (restoreFocus) start.focus({ preventScroll: true });
  });
  cover();
  markChapter();

  function syncPlayback() {
    if (video.matches(':fullscreen') || video.webkitDisplayingFullscreen) return;
    if (document.hidden || !inView) {
      if (!video.paused && !video.ended) {
        autoStart = true;
        video.pause();
        showStatus('');
      }
    } else if (autoStart && !reducedMotion.matches && !video.error) {
      video.muted = true;
      playFrom(video.currentTime);
    }
  }

  if ('IntersectionObserver' in window) {
    // Start when the player is readable. Pause only when it leaves the viewport.
    const observer = new IntersectionObserver(entries => {
      const entry = entries[entries.length - 1];
      const visible = inView ? entry.isIntersecting : entry.intersectionRatio >= .5;
      if (visible === inView) return;
      inView = visible;
      syncPlayback();
    }, { threshold: [0, .5] });
    observer.observe(video);
    document.addEventListener('visibilitychange', syncPlayback);
  }
}

mountFilm();
mountOnboardingSamples(pressed);
mountWorkflow();
