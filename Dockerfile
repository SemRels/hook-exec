# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 The semrel Authors

# ── build stage ────────────────────────────────────────────────────────────────
FROM --platform=$BUILDPLATFORM ghcr.io/jdx/mise:2026.12.16-debian@sha256:dec4e9f65533b5d5c5ade66799c8fdb88cc338e781d28cef3322f345b6925e9a AS build

COPY mise.toml ./
RUN --mount=type=cache,target=/mise/cache \
   mise trust && mise install

WORKDIR /src

COPY go.mod go.sum* ./
RUN --mount=type=cache,target=/root/go/pkg \
    go mod download -x

COPY . .

ARG TARGETOS
ARG TARGETARCH
ARG VERSION=dev

RUN GOOS=${TARGETOS} GOARCH=${TARGETARCH} \
    task build

# ── debian release image ───────────────────────────────────────────────────
FROM debian:13-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

RUN apt-get update && \
    apt-get -y --no-install-recommends install ca-certificates && \
    rm -rf /var/lib/apt/lists/* && \
    groupadd --system \
        --gid 65532 \
        nonroot && \
    useradd --system \
      --uid 65532 \
      --gid 65532 \
      --home-dir /home/nonroot \
      --create-home \
      --shell /usr/sbin/nologin \
      nonroot

COPY --from=build /src/bin/plugin /usr/local/bin/plugin
USER 65532:65532
WORKDIR /home/nonroot
ENTRYPOINT ["/usr/local/bin/plugin"]
