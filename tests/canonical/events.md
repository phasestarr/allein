# Events

Seen in more than 20 real-model runs and 30 scripted ones. The user interface rules based on them are in [User interface](../../docs/user-interface.md#conversation).

## Steps

The SDK sends **steps**. The same step is sent again whenever it changes, so updates replace each other by `step_index`.

| Type | Source | Meaning |
|---|---|---|
| `TEXT_RESPONSE` | `USER` | The user's message |
| `THINKING` | `MODEL` | Reasoning. Can become `TEXT_RESPONSE` in the same step when text follows. |
| `TEXT_RESPONSE` | `MODEL` | Answer text, in pieces of about 40 characters, ten times a second |
| `TOOL_CALL` | `MODEL` | A tool, from start to result |
| `COMPACTION` | `SYSTEM` | Earlier context is being summarized |
| `TEXT_RESPONSE` | `SYSTEM`, `DONE` | A message from the harness to the model, for example that a background command finished |
| `TEXT_RESPONSE` | `SYSTEM`, `ERROR` | A provider or model error, usually followed by a retry |

The status is `ACTIVE`, `DONE` or `ERROR`.

## Tools

| Tool | Useful fields |
|---|---|
| `run_command` | `command_line`, `working_dir`, `exit_code`, `combined_output` |
| `edit_file` | `file_path`, `diff_block`. Also used for new files. |
| `view_file` | `file_path`, `start_line`, `end_line` |
| `search_web` | `query`, `summary` |
| `generate_image` | `prompt`, `aspect_ratio`, `image_paths`, `output_path` |

The step's text is a short description of the call, written by the model and usually in English. The SDK requires it for every call. The tool's name is in `tool_calls`.

## Pitfalls

- **Order by `step_index`, not by arrival.** A text step can finish after the tools it started.
- **`is_complete_response` does not mark the final answer.** It is also true for text before a tool call. The final answer is the last model text when the run ends.
- **Command output does not stream.** While a command runs, updates arrive for each piece of output but contain none of it. A command that printed 700,000 lines caused 1,270 empty updates.
- **Output is cut to its last 8 KB.** Background commands write their full output to `brain/<conversation>/.system_generated/tasks/task-<n>.log` while they run. Shorter commands have no log.
- **Long silences are normal.** While the model writes a large file, nothing arrives until it is complete. The longest silence was 156 seconds.
- **Several tools can run at once**, each in its own step.
- **System messages are not for the user.** They contain internal paths and task numbers.

## Links in answers

The model writes these forms, sometimes mixed in one answer:

| Form | Example |
|---|---|
| Encoded path | `[a.png](file:///workspace/%EC%B0%A8%ED%8A%B8.png)` |
| Plain Unicode path | `[a.png](file:///workspace/차트.png)` |
| Embedded image | `![chart](/workspace/차트.png)` |
| Line range | ``[`main`](file:///workspace/a.py#L4-L8)`` |
| The user's own upload | `[data.csv](file:///workspace/uploads/data.csv)` |
| A folder | `[uploads](file:///workspace/uploads)` |

The same file is often linked several times in one answer.

## Formatting in answers

Answers used tables, nested lists, KaTeX math (`$…$` and `$$…$$`, also inside lists) and Mermaid diagrams. All of them rendered correctly in a test page.

Standard Markdown does not make `**판별식(Discriminant)**이라` bold, because the closing `**` follows a bracket and precedes a letter. This is common in Korean. The `markdown-it-cjk-friendly` extension fixes it, and so does `remark-cjk-friendly` for `react-markdown`.

## Links in the browser

Tested in headless Chrome with `react-markdown` 10.1.0, `remark-gfm` 4.0.1, `rehype-katex` 7.0.1 and `mermaid` 13.0.0. The components for `a` and `img` were replaced by ones that return only text.

| Source of a link or image | By default | With replaced components |
|---|---|---|
| Link, bare address, email address, reference, footnote, `javascript:` link | Link | Text |
| Image, linked image | Image that loads by itself | Text |
| HTML | Text | Text |
| `\href`, `\url` and `\includegraphics` in a formula | No link or image | No link or image |
| `click` and `img` in a Mermaid diagram, with `securityLevel: strict` | **Link and external image** | **The same**, because Mermaid draws them itself |

- By default, `react-markdown` removes `file:` addresses. Its `urlTransform` option keeps them, so that links to `/workspace` can be recognized.
- A Mermaid diagram also displays as an `<img>` with an SVG data address.
- A Content-Security-Policy with `img-src 'self' blob: data:` blocked an external image.
