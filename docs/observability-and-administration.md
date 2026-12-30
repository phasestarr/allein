# Observability and administration

How operators see what Allein is doing, and how administrators manage it. This layer comes last:

1. [Validation](../tests/canonical/README.md) of the SDK and other dependencies
2. Implementation
3. [Crash tests](../tests/crash-tests.md)
4. Finished product
5. Observability and administration

Until then, Allein has no administrator role, and [limits](limits.md) change only through deployment settings.

## Logs

Logs are the exception, because they are needed to understand failures from the first version on. Every component writes them to standard output, one JSON object per line, with the IDs of the run, thread and sandbox they belong to. They never contain messages, file contents or credentials.

## Telemetry

Allein's components send their telemetry with [OpenTelemetry](https://opentelemetry.io/), in its standard protocol (OTLP), to an address that the operator sets. Without an address, nothing is sent.

Everything behind that address belongs to the operator: collecting, storing and displaying the data. Allein includes no collector and no dashboard.

## Administration

How administrators change a user's limits or [delete a user](data-model.md#deleting-a-user) is open. It is either a page in Allein or a command-line tool.
