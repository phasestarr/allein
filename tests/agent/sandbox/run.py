"""Runs one message through the Antigravity harness with Allein's settings.

Standard input: the run token on the first line, then the message.
Output: one JSON object for each finished step.
"""

import asyncio
import json
import os
import sys

from google.antigravity import Agent, LocalAgentConfig, models, types
from google.antigravity.hooks import policy

TOOLS = ["run_command", "view_file", "create_file", "edit_file", "search_web", "generate_image"]
CONVERSATION = "00000000-0000-4000-8000-000000000001"


def config(token: str) -> LocalAgentConfig:
    def model(name: str, kind: models.ModelType, **options) -> models.ModelTarget:
        endpoint = models.VertexEndpoint(
            base_url="http://model-gateway:8080",
            project=os.environ["PROJECT_ID"],
            location=os.environ["LOCATION"],
            http_headers={"Authorization": f"Bearer {token}"},
            **options,
        )
        return models.ModelTarget(name=name, types=[kind], endpoint=endpoint)

    return LocalAgentConfig(
        models=[
            # Reasoning text arrives only if the thinking level is set.
            model("gemini-4-hydrogen", models.ModelType.TEXT, options=models.GeminiModelOptions(thinking_level="high")),
            # Without its own entry, the image model would bypass the gateway.
            model("gemini-3.1-flash-lite-image", models.ModelType.IMAGE),
        ],
        capabilities=types.CapabilitiesConfig(
            agent_behavior=types.AgentBehavior.INTERACTIVE,
            enabled_tools=[types.BuiltinTools(name) for name in TOOLS],
            enable_subagents=False,
        ),
        policies=[policy.allow_all()],
        system_instructions=open("/app/instructions.txt", encoding="utf-8").read(),
        workspaces=["/workspace"],
        save_dir="/state/sdk",
        app_data_dir="/state/app",
        conversation_id=CONVERSATION,
        session_continuation_mode=types.SessionContinuationMode.CREATE_OR_RESUME,
    )


async def main() -> None:
    token, message = sys.stdin.read().split("\n", 1)
    async with Agent(config(token)) as agent:
        await agent.conversation.send(message)
        # Ends when the harness is idle, which includes background commands.
        async for step in agent.conversation.receive_steps():
            data = step.model_dump(mode="json", exclude_defaults=True, warnings=False)
            if data.get("status") in ("DONE", "ERROR") and data.get("source") != "USER":
                keys = ("step_index", "type", "source", "status", "thinking", "content", "tool_calls", "error")
                print(json.dumps({key: data[key] for key in keys if data.get(key)}, ensure_ascii=False), flush=True)


asyncio.run(main())
