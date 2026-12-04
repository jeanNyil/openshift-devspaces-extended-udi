FROM registry.redhat.io/devspaces/udi-rhel9:3.31

ENV JBANG_VERSION=0.144.0
ENV GORTEX_VERSION=v0.64.12
ENV PATH="/home/tooling/.local/bin:${PATH}"

# Install JBang into a user-writable path (no USER 0 / capset needed).
RUN mkdir -p /home/tooling/.local/bin \
 && wget https://github.com/jbangdev/jbang/releases/download/v${JBANG_VERSION}/jbang.tar \
        -O - | tar -x --strip 2 -C /home/tooling/.local/bin jbang/bin/jbang \
 && jbang version

# Install Gortex into user-writable PATH (no USER 0 / capset needed).
# Pinned via ARG/ENV GORTEX_VERSION; tag stays 3.31 (tracks Dev Spaces base).
# Verifies SHA256 against checksums.txt; covers CLI + Codex desktop app (same ~/.codex/config.toml).
RUN set -e; \
    case "${TARGETARCH:-amd64}" in \
      amd64|x86_64) ARCH="amd64" ;; \
      arm64|aarch64) ARCH="arm64" ;; \
      *) echo "Unsupported architecture: ${TARGETARCH:-amd64}"; exit 1 ;; \
    esac; \
    curl -fsSL -o /tmp/gortex_linux_${ARCH}.tar.gz "https://github.com/zzet/gortex/releases/download/${GORTEX_VERSION}/gortex_linux_${ARCH}.tar.gz"; \
    curl -fsSL -o /tmp/checksums.txt "https://github.com/zzet/gortex/releases/download/${GORTEX_VERSION}/checksums.txt"; \
    (cd /tmp && sha256sum --check --ignore-missing checksums.txt); \
    tar -xzf /tmp/gortex_linux_${ARCH}.tar.gz -C /tmp; \
    mv /tmp/gortex /home/tooling/.local/bin/gortex; \
    chmod +x /home/tooling/.local/bin/gortex; \
    gortex version

# Copy CamelJBang.java; --chown keeps OpenShift arbitrary-UID (10001:0) without chgrp.
COPY --chown=10001:0 CamelJBang.java /home/tooling/

CMD tail -f /dev/null
