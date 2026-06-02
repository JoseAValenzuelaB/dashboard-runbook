import json
from collections.abc import Iterator

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field

from run_script import (
    RunOptions,
    list_scripts,
    resolve_script,
    script_info_to_dict,
    stop_run,
    stream_script,
)

app = FastAPI(title="Dashboard Automation API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:5173", "http://127.0.0.1:5173"],
    allow_methods=["*"],
    allow_headers=["*"],
)


class RunRequest(BaseModel):
    script: str
    args: list[str] = Field(default_factory=list)
    env: dict[str, str] = Field(default_factory=dict)


class StopRequest(BaseModel):
    run_id: str


@app.get("/api/scripts")
def get_scripts() -> list[dict]:
    return [script_info_to_dict(info) for info in list_scripts()]


@app.post("/api/run")
def run_script_endpoint(request: RunRequest) -> StreamingResponse:
    try:
        script_path = resolve_script(request.script)
    except FileNotFoundError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    options = RunOptions(args=request.args, env=request.env)

    def event_generator() -> Iterator[str]:
        for event in stream_script(script_path, options):
            yield f"data: {json.dumps(event)}\n\n"

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


@app.post("/api/stop")
def stop_script_endpoint(request: StopRequest) -> dict:
    stopped = stop_run(request.run_id)
    if not stopped:
        raise HTTPException(status_code=404, detail="Run not found or already finished")
    return {"status": "stopped", "run_id": request.run_id}
