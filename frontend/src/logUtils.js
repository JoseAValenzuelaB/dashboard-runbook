export function stripAnsi(text) {
  return text.replace(/\x1b\[[0-9;]*m/g, "");
}

export function getLogLevel(line) {
  const clean = stripAnsi(line);
  if (/═{3,}/.test(clean)) return "header";
  if (/^\s*(RUNBOOK|Paso \d|Resumen)/.test(clean)) return "header";
  if (/\[ERROR\]/i.test(clean)) return "error";
  if (/\[WARN\]/i.test(clean)) return "warn";
  if (/\[\+\]/.test(clean)) return "success";
  if (/\[i\]/.test(clean)) return "info";
  if (/\[STEP\]/i.test(clean)) return "step";
  if (/\[INFO\]/i.test(clean)) return "info";
  if (
    /^Starting Nmap|^Nmap scan report|^Nmap done|^PORT\s|^Not shown:|^Device type:|^Running|^OS /.test(
      clean,
    )
  ) {
    return "nmap";
  }
  return "default";
}

function isBannerLine(line) {
  return /^═+$/.test(stripAnsi(line).trim());
}

function extractStepTitle(line) {
  const clean = stripAnsi(line).trim();
  const pasoMatch = clean.match(/^Paso (\d+):\s*(.+)$/);
  if (pasoMatch) {
    return {
      id: `paso-${pasoMatch[1]}`,
      number: Number(pasoMatch[1]),
      title: pasoMatch[2],
    };
  }

  if (/^RUNBOOK/i.test(clean)) {
    return { id: "runbook", number: null, title: clean };
  }

  if (clean === "Resumen") {
    return { id: "resumen", number: null, title: "Resumen" };
  }

  const stepMatch = clean.match(/^\[STEP\]\s*(.+)$/i);
  if (stepMatch) {
    const title = stepMatch[1];
    const slug = title.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
    return { id: `step-${slug}`, number: null, title };
  }

  return null;
}

export function parseLogsIntoSteps(logs) {
  const setupLines = [];
  const steps = [];
  let current = null;

  for (const rawLine of logs) {
    const clean = stripAnsi(rawLine).trim();

    if (!clean || isBannerLine(rawLine)) {
      continue;
    }

    const stepInfo = extractStepTitle(rawLine);
    if (stepInfo) {
      if (current) {
        steps.push(current);
      }
      current = {
        ...stepInfo,
        lines: [],
      };
      continue;
    }

    if (current) {
      current.lines.push(rawLine);
    } else {
      setupLines.push(rawLine);
    }
  }

  if (current) {
    steps.push(current);
  }

  return { setupLines, steps };
}

function matchLiveStep(expected, liveSteps) {
  return liveSteps.find((live) => {
    if (live.id === expected.id) return true;
    if (expected.number != null && live.number === expected.number) return true;
    if (live.title === expected.title) return true;

    const expectedPrefix = expected.title.match(/^(\d+\/\d+)/)?.[1];
    const livePrefix = live.title.match(/^(\d+\/\d+)/)?.[1];
    if (expectedPrefix && expectedPrefix === livePrefix) return true;

    return false;
  });
}

export function mergeExpectedSteps(expectedSteps, logs) {
  const { setupLines, steps: liveSteps } = parseLogsIntoSteps(logs);

  if (!expectedSteps?.length) {
    return { setupLines, steps: liveSteps };
  }

  const merged = expectedSteps.map((expected) => {
    const live = matchLiveStep(expected, liveSteps);
    return {
      id: expected.id,
      number: expected.number ?? null,
      title: expected.title,
      lines: live?.lines ?? [],
      started: Boolean(live),
    };
  });

  return { setupLines, steps: merged };
}

function findCurrentStepIndex(steps, runStatus) {
  if (steps.length === 0) {
    return -1;
  }

  const lastStartedIndex = steps.reduce(
    (last, step, index) => (step.started ? index : last),
    -1,
  );

  if (runStatus === "running") {
    return lastStartedIndex >= 0 ? lastStartedIndex : 0;
  }

  return lastStartedIndex;
}

export function getMergedStepStatuses(steps, runStatus, hasLogs) {
  if (steps.length === 0) {
    return [];
  }

  if (runStatus === "idle" && !hasLogs) {
    return steps.map(() => "pending");
  }

  if (runStatus === "success") {
    return steps.map(() => "complete");
  }

  const currentIndex = findCurrentStepIndex(steps, runStatus);

  if (runStatus === "running") {
    return steps.map((_, index) => {
      if (index < currentIndex) return "complete";
      if (index === currentIndex) return "active";
      return "pending";
    });
  }

  if (runStatus === "stopped") {
    return steps.map((_, index) => {
      if (index < currentIndex) return "complete";
      if (index === currentIndex) return "stopped";
      return "pending";
    });
  }

  if (runStatus === "failed" || runStatus === "error") {
    return steps.map((_, index) => {
      if (index < currentIndex) return "complete";
      if (index === currentIndex) return "failed";
      return "pending";
    });
  }

  return steps.map(() => "pending");
}

export function getStepStatuses(steps, runStatus) {
  if (steps.length === 0) return [];

  if (runStatus === "idle") {
    return steps.map(() => "pending");
  }

  if (runStatus === "running") {
    return steps.map((step, index) => {
      if (step.lines.length > 0 && index < steps.length - 1) return "complete";
      if (index === steps.length - 1) return "active";
      return "pending";
    });
  }

  if (runStatus === "success") {
    return steps.map(() => "complete");
  }

  if (runStatus === "stopped") {
    return steps.map((step, index) => {
      if (step.lines.length > 0 && index < steps.length - 1) return "complete";
      if (index === steps.length - 1) return "stopped";
      return "pending";
    });
  }

  return steps.map((step, index) => {
    if (step.lines.length > 0 && index < steps.length - 1) return "complete";
    if (index === steps.length - 1) return "failed";
    return "pending";
  });
}
