# Models and usage

## Default models

| Purpose | SDK default | Availability on Vertex AI |
|---|---|---|
| Text, tools, web search | `gemini-4-hydrogen` | `global`. Not in `asia-northeast3`. |
| Images | `gemini-3.1-flash-lite-image` ("Nano Banana 2 Lite") | `global`. Not in `asia-northeast3`. |

Allein uses both defaults. Nano Banana 3 is a different model, `gemini-nano-banana-3`. It also works through the harness.

## Thinking

`gemini-4-hydrogen` thinks at level `HIGH` [by default](https://docs.cloud.google.com/gemini-enterprise-agent-platform/models/thinking). The SDK asks for the reasoning text only when `thinking_level` is set. Setting it to `high` therefore keeps the model's default level and makes its reasoning visible.

Reasoning arrives as summaries, in English even for a Korean conversation. It also arrives earlier than anything else, which shortens silences.

## Images

| Property | Finding |
|---|---|
| Format | JPEG, without transparency |
| Size | 1024 × 1024 for `1:1`, 1376 × 768 for `16:9` |
| File size | 44 to 258 KB |
| Time | 3 to 6 seconds |
| Aspect ratios | `1:1`, `2:3`, `3:2`, `3:4`, `4:3`, `9:16`, `16:9` |
| Editing | Works with uploaded and with generated images, up to three at once |
| File name | `<name>_<timestamp>.jpg` in the artifact folder |
| Refusal | The model refused a violent request in words and did not call the image tool |

**Capacity is limited.** When three images were requested at once, usually only the first one or two succeeded. The others got status 429. This is [shared capacity](https://docs.cloud.google.com/vertex-ai/generative-ai/docs/error-code-429), not a project quota. The harness gave up within seconds, and one run ended without its third image.

When the gateway waited and retried instead, all three images arrived. The slowest needed 7 retries and 72 seconds, and the harness waited without a problem.

With the added instructions, the model copies a generated image to `/workspace` and embeds the copy in its answer. The same picture then exists twice under different names.

## Requests at the same time

Text requests of 9,000 words each, sent through the gateway at one moment:

| At once | Refused | First byte, median and slowest | Finished, median and slowest |
|---|---|---|---|
| 10 | 0 of 20 | 2 to 3 s, 18 s | 22 s, 32 s |
| 30 | 0 of 60 | 2 to 8 s, 37 s | 20 to 22 s, 88 s |

The text model has the same kind of shared capacity as the image model, so this can differ at other times.

## Web search

A search is a separate request to the text model and takes 13 to 63 seconds, usually about 27. Searches used more tokens for reasoning than for their result.

## Token counts

A run makes many model requests, and the provider reports usage **for each request**, not once per run. A data analysis that took 80 seconds made 7 requests, and its usage was known in 7 steps along the way. Input and output are separate, and there is **no price** in any response.

| Field | Meaning |
|---|---|
| `promptTokenCount` | All input, including the cached part |
| `cachedContentTokenCount` | Input that was read from the cache |
| `candidatesTokenCount` | Output, without reasoning |
| `thoughtsTokenCount` | Reasoning |
| `totalTokenCount` | Input + output + reasoning. This held for all 210 recorded responses. |
| `promptTokensDetails`, `candidatesTokensDetails`, `cacheTokensDetails` | The same numbers split by `TEXT` and `IMAGE` |

```
net tokens = promptTokenCount − cachedContentTokenCount + candidatesTokenCount + thoughtsTokenCount
```

- A generated image counts as 1,120 output tokens of type `IMAGE`.
- The harness also reports usage in the same format, but **without image generation and web search**. Only the gateway sees everything.
- Within a request, usage arrives **only in the last piece**. A request that is cut off earlier reports none. A cancelled run had made two requests: the finished one was counted, and the other had sent 79 pieces without any usage.

Net tokens in typical runs:

| Task | Net tokens |
|---|---|
| Summarize a one-page PDF | 11,000 |
| Three images | 21,000 |
| Data analysis with chart and Excel file, then one change | 115,000 |
| Report with web research | 84,000 to 127,000 |
| Nine-slide presentation with web research, checked by the agent as images | 480,000 |
| Four changes to that presentation | 120,000 |
