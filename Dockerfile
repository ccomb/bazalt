# Built by build.docker.sh, which passes the versions written in versions.env.
ARG GHC_VERSION
FROM haskell:${GHC_VERSION} AS build
#########################

ARG ELM_VERSION
ARG ELM_FORMAT_VERSION
WORKDIR /srv
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        gettext-base \
        gzip \
        markdown \
        npm \
        rsync \
    && npm install -g elm@latest-${ELM_VERSION} elm-format@${ELM_FORMAT_VERSION} uglify-js

COPY update-hackage-index.sh /srv/
RUN ./update-hackage-index.sh

COPY cabal.project versions.env gen-cabal-config.sh /srv/
COPY message /srv/message
COPY rea /srv/rea
COPY store /srv/store
COPY ident /srv/ident
COPY dumb /srv/dumb
COPY rules /srv/rules
COPY studio /srv/studio
COPY gen-elm /srv/gen-elm
COPY gateway /srv/gateway
COPY tables /srv/tables

# The image ships: its binaries are built at the highest level.
RUN BAZALT_OPT_LEVEL=2 ./gen-cabal-config.sh
RUN cabal build all
RUN cabal install studio store ident dumb rules gateway tables --installdir=build --install-method=copy

RUN cd studio/front && ./build.sh -o
RUN tables/front/build.sh -o


FROM debian:bookworm-slim
####################

ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        gettext-base \
        libgmp10 \
        zlib1g \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /srv/studio/data /srv/store/data /srv/ident/data /srv/dumb/data /srv/rules/data
COPY --from=build /srv/studio/build /srv/studio
COPY --from=build /srv/build/studio /srv/studio/
COPY --from=build /srv/build/store /srv/store/
COPY --from=build /srv/build/ident /srv/ident/
COPY --from=build /srv/build/dumb /srv/dumb/
COPY --from=build /srv/build/rules /srv/rules/
COPY --from=build /srv/build/gateway /srv/gateway/
COPY --from=build /srv/tables/build /srv/tables
COPY --from=build /srv/build/tables /srv/tables/
COPY entrypoint.sh /srv/
WORKDIR /srv/
VOLUME /srv/store/data
VOLUME /srv/studio/data
VOLUME /srv/ident/data
VOLUME /srv/dumb/data
VOLUME /srv/rules/data
ENTRYPOINT ["/srv/entrypoint.sh"]
