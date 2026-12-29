const motionPreference = window.matchMedia("(prefers-reduced-motion: reduce)");
const motionClips = document.querySelectorAll("video[data-clip]");
const carousel = document.querySelector(".carousel");
const cardButtons = document.querySelectorAll("[data-card-index]");

for (const control of document.querySelectorAll("[data-method]")) {
  control.addEventListener("click", () => {
    const showCurrent = control.dataset.method === "current";
    document.querySelector("#current-method").hidden = !showCurrent;
    document.querySelector("#teummate-method").hidden = showCurrent;
    for (const button of document.querySelectorAll("[data-method]")) {
      button.setAttribute("aria-pressed", String(button === control));
    }
  });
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
  const finalAction = document.querySelector("#try");
  const finalObserver = new IntersectionObserver(([entry]) => {
    sticky.hidden = entry.isIntersecting;
  });
  finalObserver.observe(finalAction);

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
