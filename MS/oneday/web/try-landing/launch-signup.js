const launchForm = document.querySelector("#launch-signup-form");
const launchStatus = document.querySelector("#launch-signup-status");

function signupEndpoint(config) {
  const url = new URL(config.endpoint);
  if (url.protocol !== "https:" || url.hostname !== "script.google.com" ||
      url.username || url.password || url.port || url.search || url.hash ||
      !/^\/macros\/s\/[a-zA-Z0-9_-]+\/exec$/.test(url.pathname)) {
    throw new Error("Invalid signup endpoint");
  }
  return url;
}

async function signupRequest(url, options) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 15000);
  try {
    const response = await fetch(url, { ...options, signal: controller.signal, credentials: "omit" });
    if (!response.ok) throw new Error("Signup request failed");
    return await response.json();
  } finally {
    clearTimeout(timeout);
  }
}

async function connectLaunchSignup() {
  let endpoint;
  try {
    const config = await signupRequest("/try-landing/launch-signup-config.json", { cache: "no-store" });
    if (!config.endpoint) return;
    endpoint = signupEndpoint(config);
    const health = await signupRequest(endpoint, { cache: "no-store" });
    if (health.ready !== true) return;
  } catch {
    return;
  }

  launchForm.hidden = false;
  launchStatus.textContent = "";
  const fields = launchForm.querySelector("fieldset");
  let requestId;
  let previousDetails;

  launchForm.addEventListener("submit", async event => {
    event.preventDefault();
    if (fields.disabled) return;
    const form = new FormData(launchForm);
    const name = form.get("name").trim();
    const email = form.get("email").trim();
    if (!name || !email || !form.has("consent")) {
      launchStatus.textContent = "이름, 이메일, 동의를 확인해 주세요.";
      return;
    }

    const details = JSON.stringify([name, email]);
    if (details !== previousDetails) {
      requestId = Array.from(crypto.getRandomValues(new Uint8Array(16)),
        value => value.toString(16).padStart(2, "0")).join("");
      previousDetails = details;
    }

    fields.disabled = true;
    launchStatus.textContent = "신청을 접수하고 있어요.";
    try {
      const result = await signupRequest(endpoint, {
        method: "POST",
        headers: { "Content-Type": "text/plain; charset=utf-8" },
        body: JSON.stringify({ id: requestId, name, email, consent: "v1-90d" }),
      });
      if (result.ok !== true || result.id !== requestId) throw new Error("Signup receipt missing");
      launchForm.reset();
      launchForm.hidden = true;
      launchStatus.textContent = "출시 알림 신청이 접수됐어요.";
    } catch {
      launchStatus.textContent = "신청 접수를 확인하지 못했어요. 잠시 후 다시 눌러 주세요.";
    } finally {
      fields.disabled = false;
    }
  });
}

connectLaunchSignup();
