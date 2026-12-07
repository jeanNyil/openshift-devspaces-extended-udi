# Extended Universal Developer Image (UDI) for OpenShift DevSpaces

This repository builds a custom Universal Developer Image for Red Hat OpenShift DevSpaces, based on the official UDI and extended for Apache Camel and Quarkus workspaces.

## What this image provides

- Base image: [`registry.redhat.io/devspaces/udi-rhel9:3.31`](https://catalog.redhat.com/software/containers/devspaces/udi-rhel9)
- [JBang](https://www.jbang.dev/) `0.144.0`
- [Gortex](https://github.com/zzet/gortex) `0.64.12` in `/home/tooling/.local/bin` (code-intelligence graph for Codex CLI / desktop app / VS Code extension + OpenCode/Cursor; `~/.codex/config.toml` covers CLI + desktop app)
- [`CamelJBang.java`](./CamelJBang.java) in `/home/tooling` (Camel JBang `4.22.2`, kamelets `4.22.2`)
- Default workspace JDK **Java 21** via `USE_JAVA21=true` (UDI entrypoint sets `JAVA_HOME=/home/user/.java/current`; UDI default without this is Java 17)
- Component `JAVA_TOOL_OPTIONS` with `-Djava.net.useSystemProxies=true` and `-Duser.home=/home/user` so every JVM (JBang, Camel, Maven) uses a writable home when the pod runs as userns uid 0 (JVM would otherwise pick `/root`)
- Three Devfile `postStart` commands (see [`devfile.yaml`](./devfile.yaml) for full `commandLine` bodies and `postStart` failure-semantics comments):
  - `install-camel-cli-and-k8s-plugin` — installs the Camel JBang CLI and Kubernetes plugin via absolute `/home/tooling/.local/bin/jbang` with `|| exit 1` handlers (fail-fast; pod never reaches RUNNING if Camel tooling is broken). Symlinks `camel` into `${HOME}/.local/bin` (already on `PATH`).
  - `sync-agent-home` — clones/pulls private [`agent-home`](https://github.com/jeanNyil/agent-home) (OpenCode config, rules, skills) and runs `bootstrap.sh`; **warn-and-skip** (`|| WARN; exit 0`) so public cloners without GitHub access are not blocked.
  - `gortex-track` — `gortex daemon start --detach > /tmp/gortex-daemon-start.log 2>&1 || true; for i in 1 2 3 5 8; do gortex track ${PROJECT_SOURCE} --loading-wait 30s 2>&1 && break; echo "WARN: gortex track attempt $i failed" >&2; sleep $i; done || WARN; gortex status --loading-wait 10s | head; exit 0` — always `exit 0` (failsafe) with retry `1 2 3 5 8s` for cold-store `track_rejected` / `identity_pending` (SQLite WAL opening). The UDI `Containerfile` bakes `gortex` `v0.64.12` to `/home/tooling/.local/bin` (on `PATH`), so no `command -v` guard is needed.
- Recommended VS Code extensions from [`.vscode/extensions.json`](./.vscode/extensions.json):
  - `redhat.vscode-quarkus`
  - `redhat.apache-camel-extension-pack`

The [`Containerfile`](./Containerfile) installs JBang and Gortex into `/home/tooling/.local/bin` (on `PATH`) and copies `CamelJBang.java` with `--chown=10001:0`. The build stays non-root (inherits UDI `USER 10001`), so `podman build` works inside restricted Dev Spaces pods without `capset` / `USER 0` failures. Dev Spaces sets `runAsNonRoot: true` on workspace containers without an explicit `runAsUser`, so kubelet uses the image `USER` — do not leave the image as `USER 0` or `init-persistent-home` fails with `CreateContainerConfigError`. Workspace env vars, resource limits, and `postStart` lifecycle (Camel CLI, agent-home sync, Gortex tracking) live in [`devfile.yaml`](./devfile.yaml).

## Building the Image

Log in to `registry.redhat.io` if needed to pull the base UDI, then build and push to Quay.io (or your registry):

> **NOTE**: Use the appropriate image repository namespace according to your quay environment.

```
podman build -t quay.io/jnyilimbibi/devspaces-extended-udi:3.31 .
podman push quay.io/jnyilimbibi/devspaces-extended-udi:3.31
```

## Using the Image

To use this UDI in your own workspaces, set the `image` on the `tools` component of your **Devfile** (trimmed excerpt — see [`devfile.yaml`](./devfile.yaml) for full env/PATH and `commandLine` bodies with `postStart` failure-semantics comments):

```yaml
schemaVersion: 2.3.0
metadata:
  name: openshift-devspaces-extended-udi
  displayName: Extended UDI for OpenShift DevSpaces
  description: Custom Universal Developer Image with JBang, Apache Camel CLI, and Java 21 for OpenShift DevSpaces workspaces.
components:
  - name: tools
    container:
      image: quay.io/jnyilimbibi/devspaces-extended-udi:3.31
      env:
        - name: JAVA_TOOL_OPTIONS
          value: "-Djava.net.useSystemProxies=true -Duser.home=/home/user"
        - name: USE_JAVA21
          value: "true"
        - name: XDG_CONFIG_HOME
          value: /home/user/.config
        - name: XDG_DATA_HOME
          value: /home/user/.local/share
        - name: PATH
          value: "/home/tooling/.local/bin:/home/user/.local/bin:/home/user/.java/current/bin:/home/user/node_modules/.bin:/home/user/.npm-global/bin:/opt/app-root/src/.npm-global/bin:/usr/share/maven/bin:/home/user/go/bin:/home/tooling/.java/current/bin:/home/tooling/node_modules/.bin:/home/tooling/.npm-global/bin:/home/tooling/go/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
      memoryRequest: 8Gi
      memoryLimit: 8Gi
      cpuLimit: 4000m
      cpuRequest: 100m
      mountSources: true
      volumeMounts:
        - name: m2
          path: /home/user/.m2
  - name: m2
    volume:
      size: 3Gi
commands:
  - id: install-camel-cli-and-k8s-plugin
    exec:
      label: "Install Apache Camel JBang and Kubernetes plugin"
      component: tools
      workingDir: ${PROJECT_SOURCE}
      commandLine: |
        # Full body in ./devfile.yaml (absolute /home/tooling/.local/bin/jbang, || exit 1 handlers)
        /home/tooling/.local/bin/jbang trust add -o https://github.com/apache
        /home/tooling/.local/bin/jbang app install --verbose --name=camel /home/tooling/CamelJBang.java
        mkdir -p "${HOME}/.local/bin" && ln -sfn "${HOME}/.jbang/bin/camel" "${HOME}/.local/bin/camel"
        "${HOME}/.jbang/bin/camel" plugin add kubernetes
  - id: sync-agent-home
    exec:
      label: Sync agent-home (OpenCode config, rules, skills)
      component: tools
      workingDir: ${PROJECT_SOURCE}
      commandLine: |
        # Warn-and-skip in ./devfile.yaml — never blocks public cloners
        git clone https://github.com/jeanNyil/agent-home.git "$HOME/myGit/agent-home" || exit 0
        "$HOME/myGit/agent-home/bootstrap.sh"
  - id: gortex-track
    exec:
      label: Track workspace for Gortex
      component: tools
      workingDir: ${PROJECT_SOURCE}
      commandLine: |
        # Failsafe retry in ./devfile.yaml — daemon silenced, track retried 1 2 3 5 8s for cold-store/WAL
        gortex daemon start --detach > /tmp/gortex-daemon-start.log 2>&1 || true
        for i in 1 2 3 5 8; do gortex track ${PROJECT_SOURCE} --loading-wait 30s 2>&1 && break; echo "WARN: gortex track attempt $i failed, retrying in ${i}s" >&2; sleep $i; done || echo "WARN: gortex track failed, continuing" >&2
        gortex status --loading-wait 10s 2>&1 | head -n 20 || true
        exit 0
events:
  postStart:
    - install-camel-cli-and-k8s-plugin
    - sync-agent-home
    - gortex-track
```

When your workspace starts up, it will use the extended UDI image, Java 21, and the Camel CLI and Kubernetes plugin installed by the `postStart` commands. After recreate, verify with:

```bash
echo "$JAVA_HOME" "$JAVA_TOOL_OPTIONS"
java -version
which camel && camel --version
gortex status --loading-wait 10s | head -n 20
gortex repos
```
