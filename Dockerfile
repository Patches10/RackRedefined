# Builds the app into a small production image (an Elixir "release").
# Fly.io runs this when you `fly deploy`; you don't need Docker installed
# yourself, because Fly builds it on their servers.
#
# Versions: https://hub.docker.com/r/hexpm/elixir/tags
ARG ELIXIR_VERSION=1.19.7
ARG OTP_VERSION=28.5.0.9
ARG DEBIAN_VERSION=bookworm-20261123-slim

ARG BUILDER_IMAGE="docker.io/hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="docker.io/debian:${DEBIAN_VERSION}"

# ---- 1. Build stage: compile the code and assets ----
FROM ${BUILDER_IMAGE} AS builder

# git is needed for the heroicons and daisyui dependencies
RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential git ca-certificates \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app
RUN mix local.hex --force && mix local.rebar --force
ENV MIX_ENV="prod"

# Dependencies first, so Docker can cache them between deploys
COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile
RUN mix assets.setup

COPY priv priv
COPY lib lib
RUN mix compile

COPY assets assets
RUN mix assets.deploy

# runtime.exs is read when the app starts, so changing it doesn't recompile
COPY config/runtime.exs config/
COPY rel rel
RUN mix release

# ---- 2. Run stage: just the release on a slim Debian ----
FROM ${RUNNER_IMAGE} AS final

RUN apt-get update \
  && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 locales ca-certificates \
  && rm -rf /var/lib/apt/lists/*

RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
ENV LANG=en_US.UTF-8 LANGUAGE=en_US:en LC_ALL=en_US.UTF-8

WORKDIR /app
ENV MIX_ENV="prod"
COPY --from=builder /app/_build/${MIX_ENV}/rel/rack_designs ./

# Runs as root so it can write uploaded images to the Fly volume at /data
# (Fly mounts volumes owned by root). Fine for a demo; for real use, add a
# step that hands /data to a non-root user.
CMD ["/app/bin/server"]
