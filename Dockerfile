ARG ELIXIR_VERSION=1.20.5
ARG OTP_VERSION=29.1.3
ARG DEBIAN_VERSION=trixie-20261123-slim

FROM hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION} AS builder

RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential ca-certificates git \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app
ENV MIX_ENV=prod

RUN mix local.hex --force && mix local.rebar --force
COPY mix.exs mix.lock ./
RUN mix deps.get --only prod

COPY config/config.exs config/prod.exs config/
RUN mix deps.compile
RUN mix assets.setup

COPY lib lib
COPY priv priv
COPY assets assets
RUN mix compile --warnings-as-errors && mix assets.deploy

COPY config/runtime.exs config/
COPY rel rel
RUN mix release

FROM debian:${DEBIAN_VERSION} AS runtime

RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates curl libncurses6 libstdc++6 openssl \
  && rm -rf /var/lib/apt/lists/*

ENV LANG=C.UTF-8
WORKDIR /app
COPY --from=builder /app/_build/prod/rel/orchestr ./

USER nobody
EXPOSE 4000
CMD ["/app/bin/server"]
