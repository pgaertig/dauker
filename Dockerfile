FROM node:22-bookworm-slim

ARG HOST_USER=user
ARG HOST_UID=1000
ARG HOST_GID=1000
ARG HOST_HOME=/home/user

ENV DEBIAN_FRONTEND=noninteractive \
    PLAYWRIGHT_BROWSERS_PATH=/opt/ms-playwright \
    DAUKER=1 \
    LANG=C.UTF-8

RUN apt-get update && apt-get install -y --no-install-recommends \
      git ripgrep fd-find jq curl ca-certificates \
      xauth less procps openssh-client gosu \
      libatomic1 \
    && ln -s /usr/bin/fdfind /usr/local/bin/fd \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g @anthropic-ai/claude-code

RUN npm install -g playwright @playwright/mcp \
    && npx -y playwright install --with-deps chromium firefox \
    && chmod -R a+rX ${PLAYWRIGHT_BROWSERS_PATH}

RUN if getent group ${HOST_GID} >/dev/null; then \
      existing=$(getent group ${HOST_GID} | cut -d: -f1); \
      groupmod -n ${HOST_USER} "$existing"; \
    else \
      groupadd -g ${HOST_GID} ${HOST_USER}; \
    fi \
    && if getent passwd ${HOST_UID} >/dev/null; then \
      existing=$(getent passwd ${HOST_UID} | cut -d: -f1); \
      usermod -l ${HOST_USER} -d ${HOST_HOME} -m -s /bin/bash "$existing" || true; \
    else \
      useradd -m -u ${HOST_UID} -g ${HOST_GID} -d ${HOST_HOME} -s /bin/bash ${HOST_USER}; \
    fi \
    && mkdir -p ${HOST_HOME} \
       ${HOST_HOME}/.npm \
       ${HOST_HOME}/.local/share/dauker-history \
    && chown -R ${HOST_UID}:${HOST_GID} ${HOST_HOME} \
    && (groupadd -f video && usermod -aG video ${HOST_USER}) || true

COPY config/entrypoint.sh /usr/local/bin/dauker-entrypoint
COPY config/bashrc /etc/dauker.bashrc
RUN chmod +x /usr/local/bin/dauker-entrypoint

ENV HOME=${HOST_HOME}
USER ${HOST_UID}:${HOST_GID}
WORKDIR ${HOST_HOME}

ENTRYPOINT ["/usr/local/bin/dauker-entrypoint"]
CMD ["claude"]
