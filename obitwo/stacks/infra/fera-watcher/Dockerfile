FROM alpine:3.20

RUN apk add --no-cache git

RUN mkdir -p /repo /srv/fera && \
    chown -R 1000:1000 /repo /srv/fera

COPY --chown=1000:1000 entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

USER 1000:1000

ENTRYPOINT ["/entrypoint.sh"]
