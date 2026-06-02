import { useEffect, useRef, useState } from "react";
import StepDetailModal from "./StepDetailModal";
import {
  getLogLevel,
  getMergedStepStatuses,
  mergeExpectedSteps,
  stripAnsi,
} from "./logUtils";

function StepBox({
  step,
  status,
  stepIndex,
  boxRef,
  onClick,
  isExpanded,
}) {
  const label =
    step.number !== null && step.number !== undefined
      ? `Paso ${step.number}`
      : `Step ${stepIndex + 1}`;

  const placeholder =
    status === "pending"
      ? "Waiting to start..."
      : status === "active"
        ? "Running..."
        : "Waiting for output...";

  const handleKeyDown = (event) => {
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      onClick();
    }
  };

  return (
    <div
      ref={boxRef}
      className={`step-box step-box-${status} step-box-interactive${
        isExpanded ? " step-box-expanded" : ""
      }`}
      onClick={onClick}
      onKeyDown={handleKeyDown}
      role="button"
      tabIndex={0}
      aria-expanded={isExpanded}
      aria-label={`${label}: ${step.title}. Click to expand.`}
    >
      <div className="step-box-header">
        <span className="step-badge">{label}</span>
        <h3 className="step-title">{step.title}</h3>
        <span className={`step-status step-status-${status}`}>{status}</span>
      </div>

      <div className="step-box-body">
        {step.lines.length === 0 ? (
          <p className="step-placeholder">{placeholder}</p>
        ) : (
          step.lines.map((line, index) => (
            <div
              key={`${step.id}-${index}`}
              className={`step-log-line log-${getLogLevel(line)}`}
            >
              {stripAnsi(line)}
            </div>
          ))
        )}
      </div>

      <div className="step-box-hover-hint">Click to expand</div>
    </div>
  );
}

export default function StepDiagram({ logs, runStatus, expectedSteps = [] }) {
  const { setupLines, steps } = mergeExpectedSteps(expectedSteps, logs);
  const hasLogs = logs.length > 0;
  const statuses = getMergedStepStatuses(steps, runStatus, hasLogs);
  const activeRef = useRef(null);
  const [expandedStepId, setExpandedStepId] = useState(null);

  const expandedIndex = steps.findIndex((step) => step.id === expandedStepId);
  const expandedStep = expandedIndex >= 0 ? steps[expandedIndex] : null;
  const expandedStatus =
    expandedIndex >= 0 ? statuses[expandedIndex] : "pending";

  useEffect(() => {
    if (runStatus === "running" && !expandedStepId) {
      activeRef.current?.scrollIntoView({
        behavior: "smooth",
        block: "nearest",
        inline: "center",
      });
    }
  }, [logs, runStatus, steps.length, expandedStepId]);

  useEffect(() => {
    if (!expandedStepId) return undefined;

    const handleKeyDown = (event) => {
      if (event.key === "Escape") {
        setExpandedStepId(null);
      }
    };

    window.addEventListener("keydown", handleKeyDown);
    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [expandedStepId]);

  if (steps.length === 0 && setupLines.length === 0) {
    return (
      <div className="diagram-empty">
        <p>Select a script to preview its steps, then run it to stream logs.</p>
      </div>
    );
  }

  return (
    <>
      <div className="step-diagram">
        {setupLines.length > 0 && (
          <div className="step-setup">
            {setupLines.map((line, index) => (
              <div key={`setup-${index}`} className="step-setup-line">
                {stripAnsi(line)}
              </div>
            ))}
          </div>
        )}

        <div className="step-diagram-track">
          {steps.map((step, index) => (
            <div key={step.id} className="step-flow-item">
              <StepBox
                step={step}
                status={statuses[index]}
                stepIndex={index}
                boxRef={statuses[index] === "active" ? activeRef : null}
                isExpanded={expandedStepId === step.id}
                onClick={() => setExpandedStepId(step.id)}
              />
              {index < steps.length - 1 && (
                <div
                  className={`step-connector step-connector-${statuses[index]}`}
                  aria-hidden="true"
                >
                  <span className="step-connector-line" />
                  <span className="step-connector-arrow">▶</span>
                </div>
              )}
            </div>
          ))}
        </div>
      </div>

      {expandedStep && (
        <StepDetailModal
          step={expandedStep}
          status={expandedStatus}
          stepIndex={expandedIndex}
          onClose={() => setExpandedStepId(null)}
        />
      )}
    </>
  );
}
