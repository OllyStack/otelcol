# Distroless, non-root image for the managed collector — self-building.
# Stage 1 compiles the curated distribution with OCB (so the binary matches the build
# platform's OS/arch — no stale host binary), stage 2 is a minimal runtime.
#
#   docker build -t managed-otelcol:0.166.0 .   (context = this repo root)
#
# Pins: otelcol_version is passed as a build-arg (must match manifest.yaml's otelcol_version).
# Go 1.26.12 REQUIRED (1.26.11 until 2026-12-20: 1.26.12 fixes five more standard-library advisories,
# GO-2026-7037 7039 7049 7051 7052; 1.26.5 until 2026-11-18; 1.26.6–1.26.11 fix 18 standard-library advisories the
# release gate now blocks, e.g. GO-2026-6859 net/http, GO-2026-6809 crypto/x509): filterprocessor hits a generics linker bug on go 1.23–1.25 (fixed in 1.26), and
# 1.26.5 also patches GO-2026-5856 (crypto/tls ECH leak) — the release workflow's govulncheck enforces
# this. Building on golang:1.25 fails to link; on 1.26.4 fails the vuln scan.

FROM golang:1.26.12-bookworm AS build
ARG OTELCOL_VERSION=0.166.0
ENV CGO_ENABLED=0
# FIPS 140-3 variant (opt-in): `--build-arg GOFIPS140=v1.0.0` compiles against the Go Cryptographic
# Module v1.0.0 (CMVP certificate #5247) and makes FIPS mode the binary's default (fips140=on). Pure
# Go, so CGO stays off and the runtime image is unchanged. Empty = the standard build: the binary is
# byte-for-byte what this file produces without these two lines (same hash, linux/arm64, 0.166.0,
# 2026-12-20).
# Pin the module version, never `latest`/`inprocess`: only a certified version counts, and
# `go version -m <binary>` must show which one was used. A FIPS collector refuses a client that
# offers only ChaCha20 or only X25519, and TLS 1.2 without extended master secret.
# The release workflow does not pass this argument: the published image is the standard build.
ARG GOFIPS140=
ENV GOFIPS140=${GOFIPS140}
WORKDIR /src
RUN go install go.opentelemetry.io/collector/cmd/builder@v${OTELCOL_VERSION}
COPY manifest.yaml /src/manifest.yaml
# Builds the co-tested superset into /src/_build/managed-otelcol (per manifest output_path).
RUN builder --config /src/manifest.yaml

FROM gcr.io/distroless/static-debian12:nonroot
# OTLP gRPC / HTTP, health_check
EXPOSE 4317 4318 13133
COPY --from=build /src/_build/managed-otelcol /usr/bin/managed-otelcol
USER 65532:65532
ENTRYPOINT ["/usr/bin/managed-otelcol"]
CMD ["--config", "/etc/otelcol/config.yaml"]
