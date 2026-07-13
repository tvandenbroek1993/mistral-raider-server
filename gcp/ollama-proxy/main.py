#!/usr/bin/env python3
"""Thin OpenAI-compatible proxy for Cursor BYOK → upstream Ollama tunnel."""

from __future__ import annotations

import os
from urllib.parse import urljoin

import httpx
from flask import Flask, Response, request

app = Flask(__name__)

UPSTREAM = os.environ.get("OLLAMA_UPSTREAM", "").rstrip("/")
API_KEY = os.environ.get("PROXY_API_KEY", "")


def check_auth() -> bool:
    if not API_KEY:
        return True
    auth = request.headers.get("Authorization", "")
    return auth == f"Bearer {API_KEY}" or auth == API_KEY


@app.route("/", defaults={"path": ""}, methods=["GET", "POST", "OPTIONS"])
@app.route("/<path:path>", methods=["GET", "POST", "OPTIONS"])
def proxy(path: str) -> Response:
    if not UPSTREAM:
        return Response("OLLAMA_UPSTREAM not configured", status=503)

    if request.method == "OPTIONS":
        return Response(status=204)

    if not check_auth():
        return Response("Unauthorized", status=401)

    target = urljoin(f"{UPSTREAM}/", path)
    if request.query_string:
        target = f"{target}?{request.query_string.decode()}"

    headers = {
        k: v
        for k, v in request.headers
        if k.lower() not in {"host", "authorization", "content-length"}
    }

    with httpx.stream(
        request.method,
        target,
        headers=headers,
        content=request.get_data(),
        timeout=httpx.Timeout(600.0, connect=30.0),
    ) as upstream:
        excluded = {"content-encoding", "content-length", "transfer-encoding", "connection"}
        resp_headers = [(k, v) for k, v in upstream.headers.items() if k.lower() not in excluded]

        def generate():
            for chunk in upstream.iter_bytes():
                yield chunk

        return Response(generate(), status=upstream.status_code, headers=resp_headers)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8080")))
