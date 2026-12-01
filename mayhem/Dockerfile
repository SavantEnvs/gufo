# syntax=docker/dockerfile:1.7
#
# Commit image for gufo (C++20 + Rust). build.sh builds the Rust components (one staticlib,
# src/core/rust) with SanitizerCoverage, then the C++ wrappers + libFuzzer harnesses with ASan+UBSan.
FROM ghcr.io/savantenvs/base:20261023

ARG COMMIT
ARG REPO_URL
ARG SOURCE_DATE_EPOCH
ARG SANITIZER_FLAGS
ARG COVERAGE_FLAGS=
ARG MAYHEM_JOBS=

# Rust pinned to rust-toolchain.toml's channel; cargo registry cache at a fixed $HOME-independent path.
ARG RUST_CHANNEL=1.88.0
ENV RUSTUP_HOME=/opt/toolchains/rust/rustup \
    CARGO_HOME=/opt/toolchains/rust/cargo \
    PATH=/opt/toolchains/rust/cargo/bin:${PATH}

USER root
RUN [ -n "$SOURCE_DATE_EPOCH" ] && repro-sources-list.sh || true ; \
    apt-get update && apt-get install -yq --no-install-recommends \
        pkg-config libicu-dev libcurl4-openssl-dev libssl-dev libwebp-dev libopus-dev \
 && rm -rf /var/lib/apt/lists/*
RUN install -d /opt/toolchains/rust \
 && curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs -o /tmp/rustup-init.sh \
 && sh /tmp/rustup-init.sh -y --no-modify-path --profile minimal --default-toolchain "${RUST_CHANNEL}" \
 && rm -f /tmp/rustup-init.sh \
 && chown -R 2000:2000 /opt/toolchains/rust

USER mayhem
WORKDIR /mayhem
COPY --chown=2000:2000 . /mayhem
# Fill the cargo registry cache once (online); build.sh then builds with --locked from it, so the
# air-gapped re-run resolves every crate locally.
RUN cargo fetch --locked

RUN if [ -x /opt/mayhem/ccache/prefill ]; then /opt/mayhem/ccache/prefill bash mayhem/build.sh; \
    else bash mayhem/build.sh; fi
RUN if [ -f mayhem/test.sh ]; then bash mayhem/test.sh; else echo "no mayhem/test.sh"; fi

LABEL org.opencontainers.image.source="${REPO_URL}" \
      org.opencontainers.image.revision="${COMMIT}" \
      rlenv.tier="commit" \
      rlenv.source_date_epoch="${SOURCE_DATE_EPOCH}" \
      rlenv.user="mayhem"
USER mayhem
WORKDIR /mayhem
