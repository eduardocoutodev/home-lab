(() => {
  function addHeadlampSignInNote() {
    const card = document.querySelector("#headlamp-service > .service-card");
    if (!card || card.querySelector(".headlamp-sign-in")) return;

    const note = document.createElement("details");
    note.className = "headlamp-sign-in px-3 py-2 text-xs";
    note.innerHTML = `
      <summary class="cursor-pointer">Get a Headlamp sign-in token</summary>
      <p class="my-2">Run this on the K3s server, then paste the one-hour read-only token into Headlamp.</p>
      <textarea class="w-full rounded p-2 font-mono text-xs bg-theme-200/20 dark:bg-black/20" rows="3"
        aria-label="Headlamp token command" readonly spellcheck="false">sudo k3s kubectl -n headlamp create token headlamp-viewer --duration=1h</textarea>
      <button class="mt-1 rounded px-2 py-1 bg-theme-200/50 dark:bg-white/10" type="button">Copy command</button>
      <span class="ml-2" role="status"></span>
    `;

    const command = note.querySelector("textarea");
    const status = note.querySelector('[role="status"]');
    note.querySelector("button").addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(command.value);
        status.textContent = "Copied";
      } catch {
        command.focus();
        command.select();
        status.textContent = "Command selected. Copy it with your keyboard.";
      }
    });

    card.append(note);
  }

  addHeadlampSignInNote();
  // Homepage can add or replace tiles after the initial render.
  new MutationObserver(addHeadlampSignInNote).observe(document.documentElement, {
    childList: true,
    subtree: true,
  });
})();
