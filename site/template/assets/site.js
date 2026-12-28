(function () {
  var root = document.documentElement;
  var savedTheme = localStorage.getItem("quest_theme");
  var prefersLight =
    window.matchMedia &&
    window.matchMedia("(prefers-color-scheme: light)").matches;
  var initialTheme = savedTheme || (prefersLight ? "light" : "dark");
  root.setAttribute("data-theme", initialTheme);

  function updateThemeButton(btn, theme) {
    if (!btn) return;
    btn.textContent = theme === "light" ? "☾" : "☀";
    btn.setAttribute(
      "aria-label",
      theme === "light" ? "Switch to dark mode" : "Switch to light mode"
    );
  }

  var themeBtn = document.getElementById("theme-toggle");
  updateThemeButton(themeBtn, initialTheme);
  if (themeBtn) {
    themeBtn.addEventListener("click", function () {
      var next =
        root.getAttribute("data-theme") === "light" ? "dark" : "light";
      root.setAttribute("data-theme", next);
      localStorage.setItem("quest_theme", next);
      updateThemeButton(themeBtn, next);
    });
  }

  // Mobile drawer
  var menuBtn = document.getElementById("menu-toggle");
  var drawer = document.getElementById("mobile-drawer");
  if (menuBtn && drawer) {
    menuBtn.addEventListener("click", function () {
      var isOpen = drawer.classList.toggle("open");
      menuBtn.setAttribute("aria-expanded", String(isOpen));
    });
  }

  // Copy buttons
  var copyButtons = document.querySelectorAll("[data-copy]");
  copyButtons.forEach(function (btn) {
    btn.addEventListener("click", function () {
      var val = btn.getAttribute("data-copy") || "";
      if (!val || !navigator.clipboard) return;
      var original = btn.textContent;
      navigator.clipboard.writeText(val).then(function () {
        btn.textContent = "Copied";
        setTimeout(function () {
          btn.textContent = original;
        }, 1800);
      });
    });
  });

  // Feature tabs (features.html)
  var tabButtons = document.querySelectorAll("[data-tab]");
  var tabPanels = document.querySelectorAll("[data-panel]");
  if (tabButtons.length && tabPanels.length) {
    tabButtons.forEach(function (btn) {
      btn.addEventListener("click", function () {
        var target = btn.getAttribute("data-tab");
        tabButtons.forEach(function (b) {
          var active = b === btn;
          b.classList.toggle("active", active);
          b.setAttribute("aria-selected", String(active));
        });
        tabPanels.forEach(function (p) {
          p.classList.toggle("active", p.getAttribute("data-panel") === target);
        });
      });
    });
  }
  // Auto-scroll active legal tab into view on mobile horizontal bar
  var activeLegalTab = document.querySelector(".legal-sidebar a.active");
  if (activeLegalTab && window.innerWidth <= 960) {
    activeLegalTab.scrollIntoView({
      behavior: "auto",
      inline: "center",
      block: "nearest",
    });
  }
})();
