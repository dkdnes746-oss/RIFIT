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
  const dialog = template.content.firstElementChild.cloneNode(true);
  const closeButton = dialog.querySelector('.workflow-zoom-close');
  const title = dialog.querySelector('h2');
  const task = dialog.querySelector('#workflow-zoom-task');
  const roleLabel = dialog.querySelector('.workflow-zoom-role');
  const note = dialog.querySelector('.workflow-zoom-note');
  const link = dialog.querySelector('.workflow-zoom-link');
  const screen = dialog.querySelector('.workflow-zoom-screen');
  const mobileSource = screen.querySelector('source');
  const image = screen.querySelector('img');
  document.body.append(dialog);

  let origin;
  let animation;
  let timer;
  let onReturn;
  let closing = false;

  function cardTransform() {
    const card = origin.closest('li').getBoundingClientRect();
    const frame = dialog.getBoundingClientRect();
    const x = card.left + card.width / 2 - (frame.left + frame.width / 2);
    const y = card.top + card.height / 2 - (frame.top + frame.height / 2);
    const scale = Math.min(card.width / frame.width, card.height / frame.height);
    return `translate(${x}px, ${y}px) scale(${scale})`;
  }

  function pause() {
    clearTimeout(timer);
  }

  function close(continueTour) {
    if (!dialog.open || closing) return;
    closing = true;
    pause();

    function finish() {
      dialog.close();
      animation?.cancel();
      animation = undefined;
      dialog.removeAttribute('data-closing');
      closing = false;
      onReturn(continueTour);
    }

    if (reducedMotion.matches) {
      finish();
      return;
    }
    const computed = getComputedStyle(dialog);
    const from = { transform: computed.transform, opacity: computed.opacity };
    animation?.cancel();
    dialog.setAttribute('data-closing', '');
    animation = dialog.animate(
      [from, { transform: cardTransform(), opacity: 0 }],
      { duration: 510, easing: 'cubic-bezier(.3, .02, .35, 1)', fill: 'forwards' },
    );
    animation.finished.then(finish);
  }

  closeButton.addEventListener('click', () => close(false));
  dialog.addEventListener('cancel', event => {
    event.preventDefault();
    close(false);
  });

  function open({ button, role, step, href, automatic }, done) {
    if (dialog.open) return false;
    if (automatic) {
      const { top, bottom } = hero.getBoundingClientRect();
      if (document.hidden || top < -innerHeight / 3 || bottom < innerHeight / 2 ||
          (document.activeElement !== document.body && !hero.contains(document.activeElement))) return false;
    }

    origin = button;
    onReturn = done;
    title.textContent = button.textContent;
    roleLabel.textContent = role === 'buyer' ? '사용기업' : '공급기업';
    dialog.dataset.role = role;
    task.textContent = step.task;
    link.hidden = !href;
    if (href) link.setAttribute('href', href);
    else link.removeAttribute('href');

    const demo = demoScreens[step.page];
    screen.hidden = !demo;
    dialog.toggleAttribute('data-screen', Boolean(demo));
    note.hidden = Boolean(demo) || !step.note;
    note.textContent = step.note ?? '';
    if (demo) {
      mobileSource.srcset = `${demoAssets}${demo}-mobile.webp`;
      image.src = `${demoAssets}${demo}-desktop.webp`;
      image.alt = `${title.textContent} 리핏 체험판 화면`;
    }

    dialog.showModal();
    closeButton.focus({ preventScroll: true });
    if (!reducedMotion.matches) {
      animation = dialog.animate(
        [{ transform: cardTransform(), opacity: 0.3 }, { transform: 'none', opacity: 1 }],
        { duration: 740, easing: 'cubic-bezier(.24, .74, .19, 1)' },
      );
    }
    if (automatic) timer = setTimeout(() => close(true), 5100);
    return true;
  }

  const device = matchMedia('(max-width: 620px)').matches ? 'mobile' : 'desktop';
  for (const page of ['rfp', 'compare', 'workspace']) {
    const preload = new Image();
    preload.src = `${demoAssets}${demoScreens[page]}-${device}.webp`;
  }

  return { open, pause };
}
