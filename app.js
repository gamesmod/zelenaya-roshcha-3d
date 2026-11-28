(() => {
  "use strict";

  document.documentElement.classList.add("js");

  const nav = document.querySelector("#primary-nav");
  const navToggle = document.querySelector(".nav-toggle");
  const progress = document.querySelector("#progress");
  const goal = document.querySelector("#goal");
  const context = document.querySelector("#context");
  const stepInputs = [...document.querySelectorAll("[data-step]")];
  const briefOutput = document.querySelector("#brief-output");
  const copyButton = document.querySelector("#copy-brief");
  const downloadButton = document.querySelector("#download-brief");
  const copyStatus = document.querySelector("#copy-status");
  const filterButtons = [...document.querySelectorAll(".filter")];
  const taskCards = [...document.querySelectorAll(".task-card")];
  const filterStatus = document.querySelector("#filter-status");

  const stepText = {
    versions:
      "Проверь версии доступных инструментов и пакетных менеджеров; ничего не устанавливай.",
    git: "Покажи состояние Git: ветку, статус, последние коммиты и краткий diff.",
    tests:
      "Запусти проверку или тесты, сохрани полный вывод и покажи первую значимую ошибку.",
    logs: "Разбери последний лог: сгруппируй ошибки по типу и времени, отдели шум от повторяющихся проблем.",
    plan: "Предложи минимальный план исправления с оценкой риска; не применяй его без подтверждения.",
    report:
      "Подготовь короткий Markdown-отчёт с фактами, командами, выводами и открытыми вопросами.",
  };

  const plural = (count, one, few, many) => {
    const mod10 = count % 10;
    const mod100 = count % 100;
    if (mod10 === 1 && mod100 !== 11) return one;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
    return many;
  };

  const updateProgress = () => {
    if (!progress) return;
    const scrollable =
      document.documentElement.scrollHeight - window.innerHeight;
    const ratio = scrollable > 0 ? Math.min(window.scrollY / scrollable, 1) : 0;
    progress.style.transform = `scaleX(${ratio})`;
  };

  window.addEventListener("scroll", updateProgress, { passive: true });
  window.addEventListener("resize", updateProgress);
  updateProgress();

  const closeNav = () => {
    if (!nav || !navToggle) return;
    nav.classList.remove("is-open");
    navToggle.setAttribute("aria-expanded", "false");
  };

  if (navToggle && nav) {
    navToggle.addEventListener("click", () => {
      const isOpen = nav.classList.toggle("is-open");
      navToggle.setAttribute("aria-expanded", String(isOpen));
    });

    nav.querySelectorAll("a").forEach((link) => {
      link.addEventListener("click", closeNav);
    });

    document.addEventListener("click", (event) => {
      if (!nav.classList.contains("is-open")) return;
      if (nav.contains(event.target) || navToggle.contains(event.target))
        return;
      closeNav();
    });

    document.addEventListener("keydown", (event) => {
      if (event.key === "Escape") closeNav();
    });

    window.addEventListener("resize", () => {
      if (window.innerWidth > 900) closeNav();
    });
  }

  const buildBrief = () => {
    if (!briefOutput) return;

    const goalText =
      goal?.value.trim() ||
      "Понять, что происходит в проекте, и подготовить безопасный план действий.";
    const contextText =
      context?.value.trim() ||
      "Рабочая папка проекта; контекст уточню при необходимости.";
    const selectedSteps = stepInputs
      .filter((input) => input.checked)
      .map((input) => stepText[input.dataset.step])
      .filter(Boolean);

    const steps = selectedSteps.length
      ? selectedSteps
      : [
          "Собери базовый контекст: версии инструментов, состояние Git и доступные проверки.",
        ];

    const lines = [
      "Роль: аккуратный оператор Computer Use в приложении «Терминал».",
      "",
      `Цель: ${goalText}`,
      `Контекст: ${contextText}`,
      "",
      "Сначала выполни только безопасные шаги:",
      ...steps.map((step, index) => `${index + 1}. ${step}`),
      "",
      "Правила:",
      "— Сначала только чтение: не устанавливай пакеты, не удаляй файлы и не меняй конфигурацию.",
      "— Перед любыми изменениями покажи план, список затронутых файлов и команды, затем дождись моего явного «да».",
      "— Для изменений предпочитай dry-run, diff или резервную копию.",
      "— Не выводи и не запрашивай пароли, токены и приватные ключи.",
      "— Если команда кажется рискованной или контекст неясен — остановись и задай вопрос.",
      "",
      "Ожидаемый результат:",
      "— Краткое резюме выполненного.",
      "— Команды и ключевой вывод (без секретов).",
      "— Что осталось сделать и какие риски есть.",
      "— Markdown-отчёт, если это уместно.",
    ];

    briefOutput.textContent = lines.join("\n");
  };

  stepInputs.forEach((input) => input.addEventListener("change", buildBrief));
  goal?.addEventListener("input", buildBrief);
  context?.addEventListener("input", buildBrief);
  buildBrief();

  const showCopyStatus = (message) => {
    if (!copyStatus) return;
    copyStatus.textContent = message;
    copyStatus.classList.add("is-visible");
    window.clearTimeout(showCopyStatus.timeout);
    showCopyStatus.timeout = window.setTimeout(() => {
      copyStatus.classList.remove("is-visible");
    }, 2600);
  };

  const copyText = async (text) => {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(text);
      return;
    }

    const helper = document.createElement("textarea");
    helper.value = text;
    helper.setAttribute("readonly", "");
    helper.style.position = "fixed";
    helper.style.opacity = "0";
    document.body.appendChild(helper);
    helper.select();
    document.execCommand("copy");
    helper.remove();
  };

  copyButton?.addEventListener("click", async () => {
    if (!briefOutput) return;
    const original = copyButton.innerHTML;
    try {
      await copyText(briefOutput.textContent);
      copyButton.innerHTML = 'Скопировано <span aria-hidden="true">✓</span>';
      showCopyStatus("Бриф скопирован. Вставьте его в задачу Computer Use.");
      window.setTimeout(() => {
        copyButton.innerHTML = original;
      }, 2400);
    } catch {
      showCopyStatus(
        "Не удалось скопировать автоматически. Выделите текст справа и скопируйте вручную.",
      );
    }
  });

  downloadButton?.addEventListener("click", () => {
    if (!briefOutput) return;
    const blob = new Blob([briefOutput.textContent], {
      type: "text/markdown;charset=utf-8",
    });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = "brief-computer-use-terminal.md";
    document.body.appendChild(link);
    link.click();
    link.remove();
    URL.revokeObjectURL(url);
    showCopyStatus("Файл brief-computer-use-terminal.md подготовлен.");
  });

  filterButtons.forEach((button) => {
    button.addEventListener("click", () => {
      const filter = button.dataset.filter;
      let visibleCount = 0;

      filterButtons.forEach((item) => {
        const active = item === button;
        item.classList.toggle("is-active", active);
        item.setAttribute("aria-pressed", String(active));
      });

      taskCards.forEach((card) => {
        const visible = filter === "all" || card.dataset.category === filter;
        card.hidden = !visible;
        if (visible) visibleCount += 1;
      });

      if (filterStatus) {
        filterStatus.textContent = `Показано ${visibleCount} ${plural(visibleCount, "сценарий", "сценария", "сценариев")}.`;
      }
    });
  });

  const revealItems = [...document.querySelectorAll("[data-reveal]")];
  const reduceMotion = window.matchMedia(
    "(prefers-reduced-motion: reduce)",
  ).matches;

  if (!reduceMotion && "IntersectionObserver" in window) {
    const revealObserver = new IntersectionObserver(
      (entries, observer) => {
        entries.forEach((entry) => {
          if (!entry.isIntersecting) return;
          entry.target.classList.add("is-visible");
          observer.unobserve(entry.target);
        });
      },
      { threshold: 0.1, rootMargin: "0px 0px -7% 0px" },
    );

    revealItems.forEach((item) => revealObserver.observe(item));
  } else {
    revealItems.forEach((item) => item.classList.add("is-visible"));
  }

  const navLinks = [...document.querySelectorAll("#primary-nav a")];
  const observedSections = ["capabilities", "tasks", "safety", "builder"]
    .map((id) => document.getElementById(id))
    .filter(Boolean);

  if ("IntersectionObserver" in window && observedSections.length) {
    const navObserver = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (!entry.isIntersecting) return;
          navLinks.forEach((link) => {
            const current = link.getAttribute("href") === `#${entry.target.id}`;
            link.classList.toggle("is-current", current);
            if (current) {
              link.setAttribute("aria-current", "location");
            } else {
              link.removeAttribute("aria-current");
            }
          });
        });
      },
      { rootMargin: "-28% 0px -58% 0px", threshold: 0 },
    );

    observedSections.forEach((section) => navObserver.observe(section));
  }
})();
