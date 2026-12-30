# User interface

## Layout

| Area | Content |
|---|---|
| Left | Thread list. The user's name is at the bottom and opens the settings. |
| Center | Conversation, with the message composer below it. |
| Right | Workspace file list. |

### Thread list

- **Title.** The title is the beginning of the first message. The server cuts it to a [fixed length](limits.md#files-and-messages) and stores it that way. The browser shortens it further to fit the available width.
- **Order.** Pinned threads are at the top, in the order they were pinned. All others follow, with the most recently active first.
- **Actions.** Every thread has **Pin**, **Rename** and **Delete**. Rename changes the stored title. Delete removes the thread with [its messages and files](data-model.md#deletion).

### Settings

In v1, users can change their [display name](authentication.md#user-id-and-display-name). Until they do, their user ID is shown.

## Language

The interface is in English, and automatic translation by the browser is turned off. Answers appear in the language the agent writes.

## Browser storage

The browser keeps no data in `localStorage` or `sessionStorage`. Settings are stored on the server. An unsent draft is lost when the page is reloaded.

## Composer

- Attached files upload immediately and appear next to the text before the message is sent.
- After sending, images appear as previews and other files as an icon with a name.
- Nothing is sent automatically. A draft written during a run waits until the user sends it.

| Situation | Text and attachments | Button |
|---|---|---|
| No active run | Can be edited | **Send**, once there is text |
| A file is uploading | Can be edited. Each file shows its progress and can be cancelled. | **Send**, disabled |
| An upload failed or was blocked | Can be edited. The file can be retried or removed. | **Send**, disabled until then |
| A file is over a limit or does not fit into the workspace | Can be edited. The file is not uploaded, and the reason is shown. | **Send**, once there is text |
| Message sent, no answer from the server yet | Locked | **Send**, disabled |
| Run active | Can be edited | **Stop** |
| Stop requested | Can be edited | **Stop**, disabled, until the run has ended |
| Message refused because of a limit | Kept | **Send** |
| Thread is read-only | The reason is shown instead | None |

**Send** is disabled during an upload so that no message leaves without its files. While the previous run is still being saved or the workspace is being cleaned up, a message can be sent, and its run is shown as being prepared.

## Conversation

A run appears as a series of bubbles: the agent's reasoning, each tool it uses, and the final answer. Text streams as it is produced. Files in the answer are described in [Files](files.md#files-in-answers).

Bubbles show what the SDK sends, without rewording it:

| SDK event | Shown as |
|---|---|
| Thinking | Collapsible reasoning |
| Text | Answer text |
| Tool call | A [tool bubble](#tool-bubbles) |
| Compaction | A [maintenance notice](#maintenance-notices) |
| Error followed by a retry | A small notice that the request is being repeated |
| Messages from the harness to the model | Not shown |

Details that matter when processing SDK events:

- One step is reported several times while it is active. Updates replace each other, using the step ID as the key. Many updates contain nothing new and are dropped.
- Bubbles are ordered by step number, not by arrival.
- The final answer is the last text of the run. Earlier texts are progress notes and look the same.
- Command output does not arrive while a command runs. For commands that continue in the background, the [sandbox runtime](sandbox.md#sandbox-runtime) reads it from their log file.
- Nothing may arrive for two minutes or more while the model writes a large file. The conversation therefore always shows that the run is active and for how long.
- An unknown event must never break the conversation. An unknown tool uses the same bubble as any other.

Events are converted to Allein's own format before they are stored. Small text updates are grouped to limit database writes, and long tool output is shortened.

[Events](../tests/canonical/events.md) describes the SDK's events in detail.

### Tool bubbles

A tool bubble shows the tool's name as the SDK reports it, such as `run_command`, and whether it is running, done or failed. Clicking it opens the details, which are the values from the event:

| Tool | Details |
|---|---|
| `run_command` | The complete command or code, working directory, output and exit code |
| `edit_file` | File path and changed lines. A new file is also reported as `edit_file`, with every line inserted. |
| `view_file` | File path and line range |
| `search_web` | Query and summary |
| `generate_image` | Prompt and aspect ratio. The [image](#generated-images) itself is always visible. |
| Any other tool | Input and result, as received |

The model also writes a short description of each tool call, which arrives as the step's text. Allein does not show it.

### Maintenance notices

Two kinds of work happen without being part of an answer. Both appear as the same small notice, which looks different from a tool bubble and shows whether the work is still running, is finished, or was cut off.

| Notice | Started by | Meaning |
|---|---|---|
| Context compaction | The harness, during a run | Earlier context is being summarized. This can take half a minute. |
| Workspace cleanup | Allein, after a run | The agent is [removing files](run-lifecycle.md#cleaning-up-the-workspace) it no longer needs. |

### Formatting

Answers use GitHub-style Markdown with tables, KaTeX math and Mermaid diagrams. The Markdown parser needs an extension for Chinese, Japanese and Korean. Without it, bold text that ends with a bracket and is followed by a Korean letter is not recognized.

HTML in answers is shown as text.

### Links and images

In the agent's text, only [files from `/workspace`](files.md#files-in-answers) can be opened or previewed. Every other link or image there is shown as text without a function. If its address differs from that text, the address follows it, so that users can copy the source of a web search.

The reason is that an uploaded document can contain hidden instructions for the agent. An image from another site loads without a click, and its address could carry parts of the conversation there.

- **One place in the Markdown renderer decides about every link and image**, and its default is text. This [includes](../tests/canonical/events.md#links-in-the-browser) addresses that Markdown turns into links by itself. While an answer streams, all of its links are text, because files are checked when the run ends.
- **Mermaid diagrams are shown as images.** Mermaid can put links and external images into a diagram, even in its strict mode. Inside an image, browsers do not follow links or load anything.
- **A Content-Security-Policy is the second barrier.** With it, the browser loads scripts, images and data only from Allein itself. It does not stop a click on a link, so it cannot replace the other two.

### Generated images

1. While an image is being made, a placeholder with the requested aspect ratio appears. This can take more than a minute when the provider is busy.
2. The finished image replaces it as a medium-sized preview. Images made one after another appear side by side in a grid.
3. Clicking a preview opens the image at full size. The prompt is shown there too.
4. If the answer embeds the image, it appears there in full width.
5. If an image fails, its placeholder shows a short notice.

### Notices about runs

A notice in the conversation tells the user when a run did not end normally or when its work was lost.

| What happened | What the user learns |
|---|---|
| The user stopped the run | The previous request was stopped. |
| The run ended with an error | What went wrong |
| The sandbox was lost, during a run or before its save was complete, or the provider rejected the conversation itself | The work of that run is lost, and the agent does not remember it. |

The composer then works as usual, and the user continues with the next message. [Run lifecycle](run-lifecycle.md#what-the-agent-is-told) describes what the agent learns.

## Workspace file list

The list shows the path, size and modification time of files under `/workspace`. It is for viewing only.

SDK events alone are not enough, because files created by a shell command are not reported. The sandbox runtime therefore checks `/workspace` after each tool call and reports changes, including deleted files. The latest list is stored, so it stays visible after the sandbox is deleted.
