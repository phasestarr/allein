# Sandbox

A sandbox is a temporary pod that runs the Antigravity harness for one thread. It can be deleted at any time without losing finished work, because [saves](run-lifecycle.md#saving) live in object storage.

## Pod

The pod has one container with these parts:

| Part | Purpose |
|---|---|
| **tini** | The container's first process. It starts the sandbox runtime and collects finished processes. |
| **Sandbox runtime** | Allein's own process, which runs as long as the pod. See [Sandbox runtime](#sandbox-runtime). |
| **Harness** | Started by the SDK for each run. |
| `/workspace` | The files the agent works on. |
| `/state` | The harness's model context (`save_dir`) and its artifact folder (`app_data_dir`). |
| `/tmp` | Temporary files. They are not saved. |

All three directories are on `emptyDir` volumes with a size limit. No persistent volume is used, so inactive threads take up no cluster disk.

The paths are the same in every sandbox. The model context contains absolute paths, so moving the workspace would confuse the agent.

`/workspace` and `/state` share one volume, and `/tmp` has its own. The shared volume is larger than the [workspace limit](limits.md#runs-and-sandboxes), because that limit does not stop a run. The model context needs little of it, usually [a few megabytes](../tests/canonical/harness.md#saved-state).

The sizes of the volumes are upper bounds. Nothing is set aside for them, so a sandbox takes up only what it writes. The pod requests a part of this space, so that Kubernetes considers disk space when it chooses a node.

Security settings:

- The gVisor `RuntimeClass` is required. If it is missing, runs do not start; there is no fallback to a normal container.
- The container does not run as root, has no Linux capabilities, and has no service account token.
- CPU, memory and disk limits are always set.
- The pod definition contains no user data or credentials. The worker sends the control token, run token and save after the pod is ready.

### Sandbox runtime

Loading the SDK takes longer than starting the harness, so the runtime stays loaded between runs. It does the following:

- Starts the harness for each run and reports its events. This happens in a thread of its own, because the SDK [blocks](../tests/canonical/harness.md#many-runs-in-one-process) while it starts and stops the harness.
- Reads the log of a background command while it runs, because the SDK does not stream command output.
- Packs and unpacks the archives of a [save](run-lifecycle.md#saving).
- Ends leftover commands after a run.
- **Watches memory.** gVisor runs all processes of a pod in one host process, so exceeding the memory limit would kill the whole sandbox. Shortly before that, the runtime stops the largest command instead. The agent sees a failed command and can react.
- **Watches disk space.** Kubernetes evicts a pod that exceeds the size of a volume, and all unsaved work is lost. The runtime therefore stops the running commands when a volume is almost full and still filling up. Commands that only read or delete files are not stopped, so the agent can free space. If the volume is over its size by then, [stopping the commands is not enough](../tests/canonical/sandbox.md#disk). The runtime then also deletes the files that were changed last, until the volume has room again. It does this only in `/workspace` and `/tmp`, never in `/state`.
- **Limits the size of one file.** A command cannot write a file over the [limit](limits.md#runs-and-sandboxes). This stops many runaway commands before the volume is full. A file of that size could not be given to the user anyway.

The runtime is not the container's first process. That process must collect every finished process that nobody else waits for, but the SDK waits for the harness itself. If the runtime did both, it could take the harness's exit code away from the SDK. [tini](https://github.com/krallin/tini), a minimal init program, does the collecting instead. When the runtime ends, tini ends too, and with it the pod.

The runtime's process is called `allein-runtime`, not `python`. An agent may end its own programs with a command such as `pkill python`, which would otherwise [end the whole sandbox](../tests/canonical/sandbox.md#isolation).

### Control token

The worker controls the runtime over HTTP: it starts and stops runs, reads events and transfers saves. Network policies apply between pods, not inside one, so a command run by the agent can reach the same port through `localhost`.

Each sandbox therefore has a random control token. The worker sends it as soon as the pod is ready, before any command can run. The runtime accepts a token only once and then refuses every request without it. It keeps the token in memory only, where commands [cannot read it](../tests/canonical/sandbox.md#isolation).

## Network

gVisor does not restrict network traffic, so a `NetworkPolicy` does.

- **Outgoing:** only the model gateway. DNS is blocked too, and the gateway's address is written to the pod's hosts file.
- **Incoming:** only the worker.

The cluster's network plugin must enforce network policies. The provisioner tests this before it allows any run. See [Deployment](deployment.md#preflight-checks).

## Software

Nothing can be downloaded at run time, so the sandbox image includes what agents commonly need:

| Area | Included |
|---|---|
| Languages | Python 3.13, Node.js (current LTS release), TypeScript |
| Data | pandas, numpy, scipy, scikit-learn, statsmodels, sympy, pyarrow |
| Charts and images | matplotlib, seaborn, pillow |
| Office files in Python | openpyxl, xlsxwriter, xlrd, python-docx, python-pptx |
| PDF files in Python | pypdf, pdfplumber, pypdfium2, pdf2image, reportlab, img2pdf |
| Other Python libraries | tqdm, python-dateutil, pytz, joblib |
| Node.js packages | pptxgenjs, docx |
| Programs | LibreOffice (Writer, Calc, Impress), pandoc, Poppler |
| Command line | git, ripgrep, fd, jq, sqlite3, bc, file, tree, zip, unzip, 7zip, bsdtar, zstd |
| Fonts | Nanum, Noto CJK, Noto Color Emoji, Open Sans, Roboto. Liberation, Carlito and Caladea replace Arial, Times New Roman, Courier New, Calibri and Cambria with the same letter widths. |

Versions are fixed, so an image changes only when its source does. The SDK is installed in a separate Python environment, so it and the agent's libraries can be updated independently. Operators can use their own image built on top of the default one.

## Agent settings

| Setting | Value | Reason |
|---|---|---|
| Behavior | `INTERACTIVE` | The agent asks when a request is unclear. The SDK's default, `AUTONOMOUS`, tells it that nobody will answer. |
| Thinking level | `high` | The model's own default. The SDK delivers reasoning text only when the level is set explicitly. |
| Models | The SDK's defaults | One for text and one for images |
| Time zone | The user's | The harness tells the model the current local time. |

Allein adds a short text to the SDK's system prompt. It tells the agent to:

- save files made for the user in `/workspace`, link each one, and embed images in the answer;
- use the installed software, because there is no internet access;
- provide files instead of starting servers, which users cannot reach, or creating URL artifacts;
- stop background commands it no longer needs.

Every line prevents a problem that was seen [without it](../tests/canonical/harness.md#added-instructions). The exact text is in [instructions.txt](../sandbox/instructions.txt).

## Tools

Tools are enabled by an explicit list, so a new SDK version cannot add one unnoticed.

| Tool | v1 | Reason |
|---|---|---|
| `run_command` | On | The agent also uses it to list and search files. |
| `view_file`, `create_file`, `edit_file` | On | Native file tools. |
| `search_web` | On | The search runs at the model provider and goes through the model gateway, so it works without internet access. |
| `generate_image` | On | The harness calls the image model through the model gateway and stores the result in its artifact folder. See [Generated images](files.md#generated-images). |
| `manage_task` | On | The SDK adds it automatically with `run_command`. |
| `invoke_subagent` | Off | Subagents multiply usage and can edit the same files at the same time. |
| `run_workflow` | Off | Beta feature built on subagents. |
| `read_url_content` | Off | Needs internet access. |
| `schedule` | Off | Timers would outlive the run, and idle sandboxes are deleted. |
| `ask_question` | Off | The agent asks in its answer instead, and the user replies with a new message. This works well with `INTERACTIVE` behavior. |
| `list_directory`, `search_directory`, `find_file` | Off | Deprecated by the SDK. |

The SDK blocks `run_command` by default, so Allein sets a policy that allows all enabled tools. Long-running background commands (`enable_daemons`) stay off.

## Lifetime

1. The provisioner creates a sandbox when a thread's run needs one.
2. The worker restores the thread's save, if there is one.
3. The harness starts, handles one run, and exits. The worker then stores a new save.
4. The sandbox stays ready for the next message.
5. After 5 idle minutes, the provisioner deletes it. It does so earlier if the app has reached its [limit of live sandboxes](limits.md#concurrency).

Starting the harness once per run means its files are closed and consistent when they are saved.

Sandboxes are created while the app is running, so they are not in Git and Argo CD does not manage them. The provisioner regularly compares live pods with the database and removes any that no longer belong to a thread.
