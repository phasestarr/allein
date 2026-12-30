# Files

## Uploads

1. When the user attaches a file, its size is checked first. A file that is over a [limit](limits.md#files-and-messages), or would bring the workspace over its [size](limits.md#runs-and-sandboxes), is refused and never uploaded.
2. The browser sends the file through the file gateway right away.
3. The file is stored in object storage and belongs to that user. An [interrupted upload](data-model.md#files) leaves nothing behind.
4. When the message is sent, the sizes are checked again, because a run may have changed the workspace in the meantime. The file then becomes an attachment of the message.
5. When the run starts, the file is copied to `/workspace/uploads`. If the new files do not fit into the sandbox's volume, the run fails before the agent starts, and the user is told. Images are also given to the model directly, reduced to at most 2048 pixels per side. The harness sends attached files again with every request, so large originals would be slow and expensive. The agent opens all other files itself.

During a [cleanup](run-lifecycle.md#cleaning-up-the-workspace), the workspace size is not checked, because space is about to be freed.

Files that are never sent are deleted after 24 hours, and so is anything left of an upload that never finished. If two files in a thread have the same name, the later one gets a number.

## Files in answers

The harness already instructs the model to mention files as Markdown links with absolute paths:

```markdown
See [report.xlsx](file:///workspace/report.xlsx).
![Sales by month](/workspace/chart.png)
```

Allein uses this convention instead of forcing the model to answer in a JSON schema. A forced schema would arrive as one finished block, so the answer could not stream as text. A short added instruction asks the agent to link the files it made for the user and to embed images this way.

When a run ends, the worker looks at every path that the agent linked during the run. A run can contain [several answers](run-lifecycle.md#when-a-run-ends), and the last one does not always repeat the files of the earlier ones.

- The path, after resolving symbolic links, must be a regular file under `/workspace`.
- The file must be within the size limit.
- A valid file is copied to object storage as an attachment of the answer. Each file is copied once per run, however often it is linked, and every link shows it as it was when the run ended.
- Everything else is [shown as text](user-interface.md#links-and-images): folders, missing files, other paths and web addresses.
- A line range at the end of a link, such as `#L4-L8`, is ignored.
- A link to one of the user's uploads points to the existing attachment.

Copying keeps old answers correct: if a later run changes `chart.png`, the earlier message still shows the original image. The contents are never judged.

The answer is stored as the agent wrote it, with a list of which link belongs to which attachment. The interface turns only the links in this list into downloads and previews.

### Generated images

Images made with `generate_image` follow a different path. The harness saves them in its artifact folder and tells the model **not** to mention their location, because it expects the interface to show them. Allein therefore does not wait for a link.

- The worker takes the file path from the tool's event and stores a copy as an attachment. The file must be in the artifact folder and within the size limit.
- The image appears in the conversation at the point where it was generated. [User interface](user-interface.md#generated-images) describes how.
- The agent usually copies the image to `/workspace` under a simpler name and embeds it in the answer. Within a thread, files with the same checksum are stored once.

### Display

| Type | Shown as |
|---|---|
| PNG, JPEG, WebP, GIF | Inline preview and a download link |
| Everything else | An icon with the file name; clicking downloads it |

SVG and HTML files can contain scripts, so they are never previewed. Downloads are always sent as attachments, with content-type guessing disabled.

A linked image is also previewed, once per answer, even if the agent only linked it. Uploads that the answer merely mentions are not previewed again.

## File gateway

The file gateway is a thin service between the web app and the API. It lets an organization apply its own policy to files, such as DRM or malware scanning. The rest of Allein does not know what the policy does.

By default, files pass through unchanged. An operator can configure an **adapter**, a separate HTTP service maintained by the organization:

```
Upload:    Web app → File gateway → adapter → File gateway → API
Download:  API → File gateway → adapter → File gateway → Web app
```

The gateway asks the API whether the user may access the file before it sends anything to the adapter.

| Adapter input | Adapter result |
|---|---|
| File stream | `200` with the file to use instead |
| Purpose: `upload` or `download` | `403` with a reason to show the user |
| File name and content type | Any other response, or a timeout, blocks the file |
| User identity | |

Rules:

- **Nothing bypasses the gateway.** The API serves files on a port of its own, and a network policy lets only the gateway connect to it. Presigned storage URLs are not used.
- **Previews skip the adapter by default**, because the browser may be unable to display what the adapter returns. Operators can send previews through it as well.
- **An adapter failure affects only that file.** Conversations continue to work.
- The adapter may change the file's size, so partial and resumed downloads are not supported.

Operators should know the limits of this approach. Files are unprotected inside Allein, because the agent must read them, and their contents are sent to the model provider. The gateway also cannot control text or previews that a user copies from the page.
