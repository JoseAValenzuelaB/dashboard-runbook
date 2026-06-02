import { useEffect, useRef, useState } from "react";
import StepDiagram from "./StepDiagram";
import { IconCompress, IconExpand } from "./Icons";
import { getLogLevel, stripAnsi } from "./logUtils";

const API_BASE = "http://localhost:8000";

async function consumeEventStream(response, onEvent) {
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let buffer = "";

  while (true) {
    const { done, value } = await reader.read();
    if (done) break;

    buffer += decoder.decode(value, { stream: true });
    const chunks = buffer.split("\n\n");
    buffer = chunks.pop() ?? "";

    for (const chunk of chunks) {
      const line = chunk
        .split("\n")
        .find((entry) => entry.startsWith("data: "));
      if (!line) continue;
      onEvent(JSON.parse(line.slice(6)));
    }
  }
}

export default function App() {
  const [scripts, setScripts] = useState([]);
  const [selectedPath, setSelectedPath] = useState("");
  const [argValues, setArgValues] = useState({});
  const [envValues, setEnvValues] = useState({});
  const [logs, setLogs] = useState([]);
  const [status, setStatus] = useState("idle");
  const [exitCode, setExitCode] = useState(null);
  const [runId, setRunId] = useState(null);
  const [viewMode, setViewMode] = useState("diagram");
  const [diagramFullscreen, setDiagramFullscreen] = useState(false);
  const logEndRef = useRef(null);
  const abortRef = useRef(null);

  const selectedScript = scripts.find((script) => script.path === selectedPath);

  useEffect(() => {
    fetch(`${API_BASE}/api/scripts`)
      .then((res) => res.json())
      .then((data) => {
        setScripts(data);
        if (data.length > 0) {
          setSelectedPath(data[0].path);
        }
      })
      .catch(() => setStatus("error"));
  }, []);

  useEffect(() => {
    if (!selectedScript) return;

    setArgValues(
      Object.fromEntries(
        selectedScript.args.map((arg) => [arg.name, arg.default]),
      ),
    );
    setEnvValues(
      Object.fromEntries(
        selectedScript.env.map((env) => [env.name, env.default]),
      ),
    );
  }, [selectedScript]);

  useEffect(() => {
    if (viewMode === "raw") {
      logEndRef.current?.scrollIntoView({ behavior: "smooth" });
    }
  }, [logs, viewMode]);

  useEffect(() => {
    return () => abortRef.current?.abort();
  }, []);

  useEffect(() => {
    if (!diagramFullscreen) return undefined;

    const handleKeyDown = (event) => {
      if (event.key === "Escape") {
        setDiagramFullscreen(false);
      }
    };

    document.body.style.overflow = "hidden";
    window.addEventListener("keydown", handleKeyDown);

    return () => {
      document.body.style.overflow = "";
      window.removeEventListener("keydown", handleKeyDown);
    };
  }, [diagramFullscreen]);

  const openDiagramFullscreen = () => {
    setViewMode("diagram");
    setDiagramFullscreen(true);
  };

  const resetRunState = () => {
    setLogs([]);
    setExitCode(null);
    setRunId(null);
  };

  const runScript = async () => {
    if (!selectedScript || status === "running") return;

    abortRef.current?.abort();
    const controller = new AbortController();
    abortRef.current = controller;

    resetRunState();
    setStatus("running");

    const args = selectedScript.args.map((arg) => argValues[arg.name] ?? "");
    const env = Object.fromEntries(
      selectedScript.env
        .map((item) => [item.name, envValues[item.name] ?? ""])
        .filter(([, value]) => value !== ""),
    );

    try {
      const response = await fetch(`${API_BASE}/api/run`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          script: selectedScript.path,
          args,
          env,
        }),
        signal: controller.signal,
      });

      if (!response.ok) {
        const error = await response.json();
        throw new Error(error.detail ?? "Failed to start script");
      }

      await consumeEventStream(response, (data) => {
        if (data.type === "start") {
          setRunId(data.run_id);
          setLogs((prev) => [
            ...prev,
            `$ ${data.command}`,
            `cwd: ${data.cwd}`,
          ]);
        } else if (data.type === "log") {
          setLogs((prev) => [...prev, data.line.replace(/\n$/, "")]);
        } else if (data.type === "done") {
          setExitCode(data.exit_code);
          setStatus(
            data.status === "stopped"
              ? "stopped"
              : data.exit_code === 0
                ? "success"
                : "failed",
          );
          setRunId(null);
        } else if (data.type === "error") {
          setLogs((prev) => [...prev, `Error: ${data.message}`]);
          setStatus("failed");
          setRunId(null);
        }
      });
    } catch (error) {
      if (error.name !== "AbortError") {
        setLogs((prev) => [...prev, `Error: ${error.message}`]);
        setStatus("failed");
      }
      setRunId(null);
    }
  };

  const stopScript = async () => {
    if (!runId) return;

    try {
      await fetch(`${API_BASE}/api/stop`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ run_id: runId }),
      });
    } finally {
      abortRef.current?.abort();
    }
  };

  const clearLogs = () => {
    resetRunState();
    setStatus("idle");
  };

  return (
    <div className="app">
      <header className="header">
        <h1>Script Runner</h1>
        <p>Run shell scripts with arguments, env vars, and live logs.</p>
      </header>

      <section className="controls">
        <label className="field">
          <span>Script</span>
          <select
            value={selectedPath}
            onChange={(e) => setSelectedPath(e.target.value)}
            disabled={status === "running" || scripts.length === 0}
          >
            {scripts.length === 0 ? (
              <option value="">No scripts found</option>
            ) : (
              scripts.map((script) => (
                <option key={script.path} value={script.path}>
                  {script.name}
                </option>
              ))
            )}
          </select>
        </label>

        {selectedScript?.description && (
          <p className="script-description">{selectedScript.description}</p>
        )}

        {selectedScript?.args.length > 0 && (
          <div className="field-group">
            <h3>Arguments</h3>
            <div className="field-grid">
              {selectedScript.args.map((arg) => (
                <label key={arg.name} className="field">
                  <span>{arg.name}</span>
                  <input
                    type="text"
                    value={argValues[arg.name] ?? ""}
                    placeholder={arg.default}
                    disabled={status === "running"}
                    onChange={(e) =>
                      setArgValues((prev) => ({
                        ...prev,
                        [arg.name]: e.target.value,
                      }))
                    }
                  />
                  {arg.description && (
                    <small>{arg.description}</small>
                  )}
                </label>
              ))}
            </div>
          </div>
        )}

        {selectedScript?.env.length > 0 && (
          <div className="field-group">
            <h3>Environment</h3>
            <div className="field-grid">
              {selectedScript.env.map((env) => (
                <label key={env.name} className="field">
                  <span>{env.name}</span>
                  <input
                    type="text"
                    value={envValues[env.name] ?? ""}
                    placeholder={env.default}
                    disabled={status === "running"}
                    onChange={(e) =>
                      setEnvValues((prev) => ({
                        ...prev,
                        [env.name]: e.target.value,
                      }))
                    }
                  />
                  {env.description && (
                    <small>{env.description}</small>
                  )}
                </label>
              ))}
            </div>
          </div>
        )}

        <div className="actions">
          <button
            type="button"
            onClick={runScript}
            disabled={!selectedScript || status === "running"}
          >
            {status === "running" ? "Running..." : "Run Demo"}
          </button>

          <button
            type="button"
            className="danger"
            onClick={stopScript}
            disabled={status !== "running" || !runId}
          >
            Stop
          </button>

          <button type="button" className="secondary" onClick={clearLogs}>
            Clear
          </button>

          <span className={`badge badge-${status}`}>{status}</span>
          {exitCode !== null && (
            <span className="exit-code">exit {exitCode}</span>
          )}
        </div>
      </section>

      <section className="log-panel">
        <div className="log-header">
          <span>Output</span>
          <div className="log-header-actions">
            <div className="view-toggle">
              <button
                type="button"
                className={viewMode === "diagram" ? "active" : ""}
                onClick={() => setViewMode("diagram")}
              >
                Diagram
              </button>
              <button
                type="button"
                className={viewMode === "raw" ? "active" : ""}
                onClick={() => setViewMode("raw")}
              >
                Raw Logs
              </button>
            </div>
            <button
              type="button"
              className="icon-button"
              onClick={openDiagramFullscreen}
              title="Expand diagram full screen"
              aria-label="Expand diagram full screen"
            >
              <IconExpand />
            </button>
          </div>
        </div>

        {viewMode === "diagram" ? (
          <div className="diagram-output">
            <StepDiagram
              logs={logs}
              runStatus={status}
              expectedSteps={selectedScript?.steps ?? []}
            />
          </div>
        ) : (
          <pre className="log-output">
            {logs.length === 0 ? (
              <span className="placeholder">Logs will appear here...</span>
            ) : (
              logs.map((line, index) => (
                <div
                  key={`${index}-${line}`}
                  className={`log-line log-${getLogLevel(line)}`}
                >
                  {stripAnsi(line)}
                </div>
              ))
            )}
            <div ref={logEndRef} />
          </pre>
        )}
      </section>

      {diagramFullscreen && (
        <div className="diagram-fullscreen" role="dialog" aria-modal="true">
          <div className="diagram-fullscreen-header">
            <div>
              <h2>Step Diagram</h2>
              {selectedScript?.name && (
                <p>{selectedScript.name}</p>
              )}
            </div>
            <button
              type="button"
              className="icon-button icon-button-light"
              onClick={() => setDiagramFullscreen(false)}
              title="Exit full screen"
              aria-label="Exit full screen"
            >
              <IconCompress />
            </button>
          </div>
          <div className="diagram-fullscreen-body">
            <StepDiagram
              logs={logs}
              runStatus={status}
              expectedSteps={selectedScript?.steps ?? []}
            />
          </div>
        </div>
      )}
    </div>
  );
}
