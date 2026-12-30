"""Minimal model gateway for the local test cluster.

Accepts one run token, allows only the configured models and Google Search, adds
the real credential and streams the response back unchanged. Prints the token
usage of each request.
"""

import asyncio
import json
import os
import random
import re
import time

import google.auth
import google.auth.transport.requests
from aiohttp import ClientSession, ClientTimeout, web

RUN_TOKEN, PROJECT, LOCATION = (os.environ[name] for name in ("RUN_TOKEN", "PROJECT_ID", "LOCATION"))
MODELS = {"gemini-4-hydrogen", "gemini-3.1-flash-lite-image"}
PROVIDER_TOOLS = {"functionDeclarations", "googleSearch"}
IMAGE_RETRY_SECONDS = 90
HOST = "aiplatform.googleapis.com" if LOCATION == "global" else f"{LOCATION}-aiplatform.googleapis.com"
PATH = re.compile(
    rf"/v1beta1/projects/{re.escape(PROJECT)}/locations/{re.escape(LOCATION)}/publishers/google/models/"
    r"(?P<model>[^/:]+):(?:generateContent|streamGenerateContent)"
)

credentials, _ = google.auth.default(scopes=["https://www.googleapis.com/auth/cloud-platform"])
credentials_lock = asyncio.Lock()


async def provider_token() -> str:
    async with credentials_lock:
        if not credentials.valid:
            await asyncio.to_thread(credentials.refresh, google.auth.transport.requests.Request())
        return credentials.token


def refuse(reason: str) -> web.Response:
    # The harness stops at once on 403, but keeps retrying on 429.
    return web.json_response({"error": {"code": 403, "message": reason, "status": "PERMISSION_DENIED"}}, status=403)


def reported_usage(response: bytes) -> dict:
    """Returns the last token counts in a streamed or plain response, or nothing."""
    usage = {}
    text = response.decode("utf-8", "replace")
    for part in [line[5:] for line in text.splitlines() if line.startswith("data:")] or [text]:
        try:
            counts = json.loads(part).get("usageMetadata", {})
        except (json.JSONDecodeError, AttributeError):
            continue
        usage.update({key: value for key, value in counts.items() if key.endswith("TokenCount")})
    return usage


async def send(client: ClientSession, url: str, body: bytes, model: str):
    """Sends a request. Waits and retries while the image model has no capacity,
    because the harness gives up on images after a few seconds."""
    delay, waited = 2.0, 0.0
    while True:
        headers = {"content-type": "application/json", "authorization": f"Bearer {await provider_token()}"}
        upstream = await client.post(url, data=body, headers=headers)
        if upstream.status != 429 or "image" not in model or waited >= IMAGE_RETRY_SECONDS:
            return upstream
        upstream.release()
        pause = delay * random.uniform(0.75, 1.25)
        await asyncio.sleep(pause)
        waited, delay = waited + pause, min(delay * 1.7, 15)


async def handle(request: web.Request) -> web.StreamResponse:
    if request.headers.get("authorization") != f"Bearer {RUN_TOKEN}":
        return refuse("invalid run token")
    match = PATH.fullmatch(request.path)
    if not match or match["model"] not in MODELS:
        return refuse("model or operation not allowed")
    body = await request.read()
    used = {name for tool in json.loads(body).get("tools") or [] for name in tool}
    if used - PROVIDER_TOOLS:
        return refuse(f"provider tool not allowed: {sorted(used - PROVIDER_TOOLS)}")

    started, received, status = time.monotonic(), bytearray(), None
    try:
        async with await send(request.app["client"], f"https://{HOST}{request.path_qs}", body, match["model"]) as upstream:
            status = upstream.status
            response = web.StreamResponse(status=status, headers={"content-type": upstream.content_type})
            await response.prepare(request)
            async for chunk in upstream.content.iter_any():
                received += chunk
                await response.write(chunk)
            await response.write_eof()
            return response
    finally:
        record = {"model": match["model"], "search": "googleSearch" in used, "status": status}
        print(json.dumps({**record, "seconds": round(time.monotonic() - started, 1), **reported_usage(received)}), flush=True)


async def create_app() -> web.Application:
    app = web.Application(client_max_size=256 * 1024**2)
    # The model can stay silent for minutes, so there is no overall timeout.
    app["client"] = ClientSession(timeout=ClientTimeout(total=None, sock_connect=15))
    app.router.add_get("/healthz", lambda _: web.Response(text="ok"))
    app.router.add_post("/{path:.*}", handle)
    return app


if __name__ == "__main__":
    web.run_app(create_app(), port=8080, access_log=None)
