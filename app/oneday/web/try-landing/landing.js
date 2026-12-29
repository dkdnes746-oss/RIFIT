const motionPreference = window.matchMedia("(prefers-reduced-motion: reduce)");
const motionClips = document.querySelectorAll("video[data-clip]");
const carousel = document.querySelector(".carousel");
const cardButtons = document.querySelectorAll("[data-card-index]");

for (const group of document.querySelectorAll("[data-panel-switch]")) {
  const controls = group.querySelectorAll("button[aria-controls]");
  for (const control of controls) {
    control.addEventListener("click", () => {
      for (const button of controls) {
        const selected = button === control;
        button.setAttribute("aria-pressed", String(selected));
        document.getElementById(button.getAttribute("aria-controls")).hidden = !selected;
      }
    });
  }
}

const updateCarousel = () => {
  const cards = Array.from(carousel.children);
  const active = cards.reduce((closest, card, index) =>
    Math.abs(card.offsetLeft - cards[0].offsetLeft - carousel.scrollLeft) <
    Math.abs(cards[closest].offsetLeft - cards[0].offsetLeft - carousel.scrollLeft)
      ? index : closest, 0);
  cardButtons.forEach((button, index) => {
    if (active === index) button.setAttribute("aria-current", "true");
    else button.removeAttribute("aria-current");
  });
};

for (const button of cardButtons) {
  button.addEventListener("click", () => {
    const card = carousel.children[Number(button.dataset.cardIndex)];
    carousel.scrollTo({
      left: card.offsetLeft - carousel.firstElementChild.offsetLeft,
      behavior: motionPreference.matches ? "auto" : "smooth",
    });
  });
}

carousel.addEventListener("scroll", updateCarousel, { passive: true });

if ("IntersectionObserver" in window) {
  const sticky = document.querySelector(".sticky-action");
  const visibleActions = new Set();
  const finalObserver = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (entry.isIntersecting) visibleActions.add(entry.target);
      else visibleActions.delete(entry.target);
    }
    sticky.hidden = visibleActions.size > 0;
  });
  document.querySelectorAll("#try, #launch-signup").forEach(section => finalObserver.observe(section));

  if (!motionPreference.matches) {
    const showContent = new IntersectionObserver(entries => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue;
        entry.target.classList.add("is-visible");
        showContent.unobserve(entry.target);
      }
    }, { threshold: 0.08 });

    for (const section of document.querySelectorAll("[data-reveal]")) {
      if (section.getBoundingClientRect().top >= window.innerHeight) {
        section.classList.add("will-reveal");
      }
      showContent.observe(section);
    }
  }

  const visibleClips = new Set();

  function updateClip(clip) {
    if (motionPreference.matches && clip.hasAttribute("src")) {
      clip.removeAttribute("src");
      clip.load();
    } else if (visibleClips.has(clip) && !motionPreference.matches) {
      if (!clip.hasAttribute("src")) clip.src = clip.dataset.clip;
      clip.play().catch(() => {});
    } else {
      clip.pause();
    }
  }

  const videoObserver = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (entry.isIntersecting) visibleClips.add(entry.target);
      else visibleClips.delete(entry.target);
      updateClip(entry.target);
    }
  }, { threshold: 0.2 });

  motionClips.forEach(clip => videoObserver.observe(clip));
  motionPreference.addEventListener("change", () => motionClips.forEach(updateClip));
}
