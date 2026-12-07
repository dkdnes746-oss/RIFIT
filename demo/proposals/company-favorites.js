(() => {
  "use strict";

  const storageKey = "rifit-buyer-favorite-companies";

  function read() {
    try {
      const value = JSON.parse(localStorage.getItem(storageKey) || "[]");
      return Array.isArray(value) ? value.filter(name => typeof name === "string") : [];
    } catch {
      return [];
    }
  }

  function toggle(name) {
    const favorites = new Set(read());
    if (favorites.has(name)) favorites.delete(name);
    else favorites.add(name);
    localStorage.setItem(storageKey, JSON.stringify([...favorites]));
    return favorites.has(name);
  }

  window.rifitCompanyFavorites = {read, toggle};
})();
