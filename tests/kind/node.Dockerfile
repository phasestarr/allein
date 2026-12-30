# kind node with gVisor installed. Test use only.
FROM debian:13-slim AS gvisor
ARG GVISOR_VERSION=20261228.0
ADD https://storage.googleapis.com/gvisor/releases/release/${GVISOR_VERSION}/x86_64/gvisor.tar.zstd /tmp/
ADD https://storage.googleapis.com/gvisor/releases/release/${GVISOR_VERSION}/x86_64/gvisor.tar.zstd.sha512 /tmp/
RUN apt-get update -qq && apt-get install -y -qq zstd >/dev/null \
 && cd /tmp && sha512sum -c gvisor.tar.zstd.sha512 \
 && mkdir /out && tar --zstd -xf gvisor.tar.zstd -C /out

FROM kindest/node:v1.36.4@sha256:099e049362a1526b2db71494e1947aae99bd16290d7c895f2b7ea312e3cbfaed
COPY --from=gvisor /out/ /usr/local/bin/
