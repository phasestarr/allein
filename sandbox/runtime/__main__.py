"""Allein's sandbox runtime. So far it only answers health checks."""

import uvicorn


async def app(scope, receive, send):
    if scope["type"] != "http":
        return
    status = 200 if scope["path"] == "/healthz" else 404
    await send({"type": "http.response.start", "status": status, "headers": []})
    await send({"type": "http.response.body", "body": b""})


if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=8080, lifespan="off", access_log=False)
