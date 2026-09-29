FROM alpine:3.20

RUN apk add --no-cache \
    postfix \
    bash \
    ca-certificates \
    tzdata \
    envsubst

COPY ./static/entrypoint.sh /entrypoint.sh
COPY ./static/main.cf.template /etc/postfix/main.cf.template

RUN chmod +x /entrypoint.sh

EXPOSE 25

VOLUME ["/var/spool/postfix"]

ENTRYPOINT ["/entrypoint.sh"]
