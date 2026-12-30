# Versions are fixed here, in libraries.txt, sdk.txt and package-lock.json.
# Debian packages follow the Debian release of the base image.
ARG PYTHON=python:3.13.18-slim-trixie@sha256:8ecf205d1da0963036b80808e1d91b2a92c6eb305ecf9e663b5b4934e33d0f1f
ARG NODE=node:26.15.1-trixie-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e

# The SDK has its own environment, so the agent's libraries cannot conflict with it.
FROM $PYTHON AS sdk
COPY sdk.txt /tmp/
RUN python -m venv /opt/allein && /opt/allein/bin/pip install -q --no-cache-dir --only-binary :all: --require-hashes -r /tmp/sdk.txt

FROM $PYTHON AS libraries
COPY libraries.txt /tmp/
RUN pip install -q --no-cache-dir --only-binary :all: --require-hashes --prefix /install -r /tmp/libraries.txt

FROM $NODE AS node
WORKDIR /opt/node
COPY package.json package-lock.json ./
RUN npm ci --silent --no-fund --no-audit

FROM $PYTHON
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends \
      tini procps git ripgrep fd-find jq sqlite3 bc file tree zip unzip 7zip libarchive-tools zstd \
      libreoffice-writer-nogui libreoffice-calc-nogui libreoffice-impress-nogui \
      poppler-utils pandoc \
      fonts-nanum fonts-liberation fonts-crosextra-carlito fonts-crosextra-caladea \
      fonts-noto-cjk fonts-noto-color-emoji fonts-open-sans fonts-roboto-unhinted >/dev/null \
 && rm -rf /var/lib/apt/lists/* && ln -s /usr/bin/fdfind /usr/local/bin/fd
COPY fonts.conf /etc/fonts/local.conf
RUN fc-cache -f
COPY --from=node /usr/local/bin/node /usr/local/bin/
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
COPY --from=node /opt/node /opt/node
# Node looks for packages in every parent folder of a script, up to the root.
RUN ln -s /opt/node/node_modules /node_modules \
 && ln -s /opt/node/node_modules/.bin/tsc /usr/local/bin/tsc \
 && ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
COPY --from=libraries /install /usr/local
COPY --from=sdk /opt/allein /opt/allein
# The runtime must not be called python: the agent may run "pkill python".
RUN ln -s python /opt/allein/bin/allein-runtime
COPY instructions.txt /app/
COPY runtime /app/runtime
RUN useradd -u 1000 -m agent && mkdir -p /workspace /state && chown 1000 /workspace /state
# The default font of matplotlib has no Korean letters.
RUN echo "font.family: DejaVu Sans, NanumGothic" > /etc/matplotlibrc
ENV HOME=/tmp MPLCONFIGDIR=/tmp/matplotlib MATPLOTLIBRC=/etc/matplotlibrc
USER 1000
WORKDIR /workspace
ENTRYPOINT ["tini", "--"]
CMD ["/opt/allein/bin/allein-runtime", "/app/runtime"]
