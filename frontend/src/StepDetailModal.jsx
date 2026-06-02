import { IconX } from "./Icons";
import { getLogLevel, stripAnsi } from "./logUtils";

function getStepLabel(step, stepIndex) {
  if (step.number !== null && step.number !== undefined) {
    return `Paso ${step.number}`;
  }
  return `Step ${stepIndex + 1}`;
}

export default function StepDetailModal({ step, status, stepIndex, onClose }) {
  const label = getStepLabel(step, stepIndex);
  const placeholder =
    status === "pending"
      ? "Waiting to start..."
      : status === "active"
        ? "Running..."
        : "No output yet for this step.";

  return (
    <div
      className="step-detail-overlay"
      onClick={onClose}
      role="presentation"
    >
      <div
        className={`step-detail-modal step-box-${status}`}
        onClick={(event) => event.stopPropagation()}
        role="dialog"
        aria-modal="true"
        aria-labelledby="step-detail-title"
      >
        <div className="step-detail-header">
          <div className="step-detail-heading">
            <span className="step-badge">{label}</span>
            <h2 id="step-detail-title">{step.title}</h2>
            <span className={`step-status step-status-${status}`}>{status}</span>
          </div>
          <button
            type="button"
            className="icon-button"
            onClick={onClose}
            title="Close"
            aria-label="Close step details"
          >
            <IconX />
          </button>
        </div>

        <div className="step-detail-body">
          {step.lines.length === 0 ? (
            <p className="step-placeholder">{placeholder}</p>
          ) : (
            step.lines.map((line, index) => (
              <div
                key={`${step.id}-detail-${index}`}
                className={`step-log-line log-${getLogLevel(line)}`}
              >
                {stripAnsi(line)}
              </div>
            ))
          )}
        </div>
      </div>
    </div>
  );
}
