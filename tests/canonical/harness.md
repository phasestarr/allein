# Harness

## Configuration that matters

| Setting | Finding |
|---|---|
| `models` | Text and image models are separate. Both need the gateway's `base_url`. If only the text model is set, the SDK adds an image model that bypasses the gateway, and startup fails without an API key. |
| `agent_behavior` | The default, `AUTONOMOUS`, tells the model that the user will not answer questions. See below. |
| `thinking_level` | Reasoning text arrives **only if this is set**. See [Models and usage](models-and-usage.md#thinking). |
| `enabled_tools` | Works as an exact list. `manage_task` is added together with `run_command`. |
| `policies` | `run_command` is denied unless a policy allows it. |
| `TZ` environment variable | Every message to the model includes the current local time. It follows this variable, which can be set for each run with the `env` option. |
| `system_instructions` | A plain string is appended to the SDK's own prompt. |

The harness needs only the run token. It works with Gemini and Vertex AI endpoints.

## Agent behavior

The same vague request, "make me a presentation", was sent in both modes, with a few unrelated files in the workspace:

| Mode | Result |
|---|---|
| `AUTONOMOUS` | Did not ask. Spent six minutes and 200,000 net tokens on slides about the unrelated files. |
| `INTERACTIVE` | Listed the files and asked what the presentation was for. After the reply it made what was wanted. |

`INTERACTIVE` also tells the model to use **artifacts**: Markdown documents in the harness's own folder, `app_data_dir/brain/<conversation>`, with metadata in `<name>.metadata.json`. A report became an artifact, and the answer contained little more than a link to it. With the [added instructions](#added-instructions), the report was written to `/workspace` and the answer included a summary.

Slash commands such as `/plan` have no special effect. They reach the model as text.

## Added instructions

With only the SDK's own prompt, the model:

- tried to install packages;
- left a web server running that no user could reach;
- created URL artifacts, which are bookmark files;
- linked images instead of showing them in the answer.

The instructions in [instructions.txt](../../sandbox/instructions.txt) fixed all of that. In every run, all files made for the user were linked.

## Background commands

A command that runs longer than the wait time the model chose, at most 10 seconds, moves to the background. The harness then tells the model to end its turn, and wakes it when the command finishes. As a result:

- **A run can contain several answers.** The first one may only say "running, please wait".
- **A run ends when the harness is idle**, not when an answer is complete.
- **A command that never ends keeps the run open.** A web server and a command waiting for input both did this until the run was cancelled.
- Cancelling at that point is clean, and the next message continues the conversation.

## Stopping

Cancelling takes effect within 0.1 seconds, while the model answers as well as while a command runs. The running command is killed, partial files stay, and the conversation can continue afterwards. The SDK reports it with `AntigravityCancelledError`. This is a kind of `asyncio.CancelledError`, so `except Exception` does not catch it.

**The next message can bring a stopped request back.** The model still sees the old request without an answer. Different tasks were stopped after seven seconds, each followed by an unrelated question:

| Stopped task | Next message | Task resumed |
|---|---|---|
| Creating files, such as a program or a spreadsheet | Only the question | 5 of 5 |
| Counting in a shell loop | Only the question | 0 of 3, and unclear in a fourth case |
| Both kinds | The question, after a line saying that the user stopped the previous request | 0 of 7 |

When a task was resumed, the question sometimes stayed unanswered for the 50 seconds that the test waited.

If the *runtime* is killed instead, its commands survive as orphans. Finished processes also stay as zombies unless the container's first process collects them.

## Many runs in one process

The harness was started and stopped 50 times by one process that kept the SDK loaded.

- A start and stop took 0.4 seconds. Memory stayed at 87 MB, and no process, thread or open file was left behind.
- **The SDK blocks its thread while it starts and stops the harness**, for up to 0.5 seconds here. If the harness does not exit, the SDK waits for three minutes. In a thread of its own, this did not disturb the runtime's HTTP server.

## Provider errors

| Situation | Harness |
|---|---|
| 400, 402, 403 | Stops at once |
| 429, 502, 503, 504, dropped connection | Retries after about 4 seconds |
| **500** | **Stops at once** |
| 429 for an image | Three attempts within a few seconds, then the tool fails |
| Answer cut off by the token limit | Continues in a new answer |
| Empty answer, invalid or unknown tool call | Tells the model and continues |
| Prompt blocked by the provider | Tells the model and continues |
| **Answer cut off by a safety filter** | **Looks like a normal, finished answer.** Only the gateway sees the reason. |

After a dropped connection, the partial answer stays in the event stream as a finished step, followed by an error and a new answer.

## Files

- Uploaded images, PDF and CSV files were received and used as input.
- Excel files, charts, web pages and generated images were created and linked in the answer.
- A nine-slide presentation with web research, a table and editable charts took 12 minutes. After a save was restored in another sandbox, the agent changed four things in the same file in 6 minutes.
- `from_file`, which gives a file directly to the model, accepts images, PDF, text, audio and video, but no Office files. It raises an error for those.
- An attached file is sent at full size with **every** later request. A 25 MB image made each request 34 MB.
- `view_file` converts images to smaller JPEGs and can open PDFs. For an Excel file it returns an error, and the model uses Python instead.
- `AGENTS.md`, `GEMINI.md` and `.agents/rules` in the workspace are **not** read automatically.

## Saved state

- The conversation is one SQLite file, `save_dir/<conversation>.db`, plus the artifact folder. Together they started at about 0.6 MB, and a real conversation with a few steps took 2 MB.
- A real conversation was packed, restored in a new pod and continued. It remembered earlier messages and files, and the provider accepted the old model signatures.
- State written by 0.1.23 opened in 0.1.24, and then again in 0.1.23.
- Missing or damaged state is refused with a clear error.
- The run token is not stored in it.
- Images the model has looked at are kept in the artifact folder, so state grows over time.
- One long run that checks its own slides as images grew the state to 19 MB.

## Context compaction

With a low threshold, one conversation was compacted five times and still knew a name and password from the first message. Compaction took 8 to 34 seconds each time. It sends an ordinary model request, so the gateway needs no special case.
