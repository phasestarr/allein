# Sandbox

## gVisor

The harness and all enabled tools work in gVisor with these settings: non-root user, no capabilities, no privilege escalation, read-only root file system, default seccomp profile, and no service account token. The pod meets the Kubernetes `restricted` Pod Security Standard.

gVisor's default platform, `systrap`, did not start on the test PC. The reported error is a misleading `out of memory`. The real cause is in the debug log: `failed to install seccomp notify rules: device or resource busy`. WSL 2 with `networkingMode=mirrored` already uses that kernel feature for every process. The tests used the `ptrace` platform, which isolates in the same way but is slower.

## Isolation

| Attempt from inside the sandbox | Result |
|---|---|
| Connect to the model gateway | Works |
| Connect to the internet, the Kubernetes API, cluster DNS or the cloud metadata address | Blocked |
| Resolve a name | Fails at once. The gateway's name comes from the hosts file. |
| Connect to the sandbox from the worker | Works |
| Connect to the sandbox from another application pod or another sandbox | Blocked |
| Read the run token from the harness's memory, as the same user | Denied |
| Find the run token in files, environment variables or command lines | Not found |
| Read the control token from the runtime's memory, environment or command line, or attach to it as a debugger | Denied or not found. The same for a process that was left behind by its parent. |
| Use the runtime's port through `localhost` without the control token | 401 |
| Set a new control token | 409 |

`pkill python` and `killall python` ended a runtime whose process was called `python`. Started through a symbolic link with another name, it kept running.

## Speed

Measured with the slower `ptrace` platform, compared with a normal container:

| Operation | gVisor | Normal |
|---|---|---|
| Sandbox ready, image already on the node | 2.5 s | |
| Five sandboxes at once | 5.2 s | |
| Import the SDK in Python | 1.4 s | |
| Start the harness | 0.3 to 0.9 s | |
| Import pandas and matplotlib | 3.0 s | 1.6 s |
| List 20,000 files | 1.3 s | 0.04 s |
| Save 100 MB in 1,000 files | 2.4 s | 0.3 s |
| Save 480 MB in 2,500 files | 10.0 s | 1.2 s |
| Save 100 MB in 20,000 files | 11.3 s | 0.4 s |
| Restore 480 MB | 10.5 s | 1.1 s |
| Save 2 GB in 5,000 files, sent to the worker | 34.5 s | |
| Restore the same, sent by the worker | 26.6 s | |

- `tar` with large blocks (`-b2048`) made saving three times faster: 0.6 instead of 1.8 seconds for 100 MB.
- `/workspace` and `/state` are mount points owned by root. An archive must contain their contents, not the folders themselves, or restoring reports an error.

## Connection to the worker

Tested with a small runtime that serves HTTP with the SDK's own web server, and a stand-in for the worker in the application namespace.

- 1,500 events were read over 20 connections that were cut at random moments. Every event arrived once and in order. The median delay was 1 ms.
- A 2 GB save with Korean file names and a symbolic link had the same checksums after it was restored in another sandbox. The runtime needed about 100 MB of memory and kept answering other requests.
- If the worker disappears during a download, the packing process keeps waiting. The runtime has to end it.

## Memory

| State | Memory |
|---|---|
| Sandbox without a run | 13 MB |
| Short run with pandas | 200 MB |
| Real run with chart creation | 150 MB |
| Harness process alone, after many searches | 225 MB |

**A command that uses too much memory kills the whole sandbox.** In a normal container only that command would die. gVisor runs everything in one host process, so Kubernetes reports `OOMKilled` for the pod, and all unsaved work is lost.

| Protection | Result |
|---|---|
| Limit on data size (`ulimit -d`) | No effect in gVisor |
| Limit on address space (`ulimit -v`) | Works, but it counts reserved memory that is never used |
| Process that checks `MemAvailable` in `/proc/meminfo` every 50 ms and kills the largest command when less than 300 MB is free | Works, even for a single 3 GB allocation. The command fails and the sandbox survives. |

On a node with swap, a sandbox can exceed its memory limit without being stopped.

## Disk

Exceeding the size limit of the `emptyDir` volume evicted the pod after 10 to 30 seconds. All unsaved work is lost.

| Protection against a command that writes many files quickly | Result |
|---|---|
| Stop the command when the volume is 90% full, checked every second | The volume was over its size before the command had stopped, and the pod was evicted. |
| Also delete the newest files until the volume has room again | The pod kept running. Commands that read or deleted files still worked. |
| Limit on the size of one file (`ulimit -f`) | Works in gVisor. Python reports `File too large`, and other programs are ended. It does not limit many files together. |

- `df` shows the disk of the node, not the size of the volume.
- gVisor reports a sparse file at its full length, and `tar --sparse` writes it out in full.

**Size and times do not show every change to a file.** Files were changed without changing their size, then compared by size, modification time and change time:

| Change | Size and modification time | Also change time |
|---|---|---|
| Overwritten or replaced, with the modification time set back | Not noticed | Noticed |
| Written through a memory-mapped file | Not noticed | **Not noticed** |

## Software

The [image](../../sandbox/Dockerfile) takes 3.3 GB on the node and 835 MB as a download. Everything in it works together with SDK 0.1.24, with a read-only root file system and as a normal user.

- All 25 Python libraries load, and Node.js finds its packages from `/workspace` with both `import` and `require`.
- LibreOffice converts Word, Excel and PowerPoint files to PDF in 2 to 3 seconds each. Korean text is embedded with a Korean font, also when the document asks for a font that is not installed. At least 3.5 of 4 GB of memory stayed free.
- Documents that ask for Arial, Times New Roman, Courier New, Calibri or Cambria use a font with the same letter widths, and those that ask for Malgun Gothic, Gulim, Dotum or Batang use Nanum. Other Korean, Japanese and Chinese text uses the Korean variant of Noto CJK. This was checked in a normal container.
- **The default font of matplotlib has no Korean letters.** The image sets a second font for them. `seaborn.set_theme()` replaces this setting, so such charts still need a font chosen by the agent.

Without `python-pptx`, the model tried to install it, failed, and delivered a PDF instead of a PowerPoint file. Without LibreOffice, it looked for it several times to check its own documents.
