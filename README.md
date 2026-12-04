# Extended Universal Developer Image (UDI) for OpenShift DevSpaces

This repository builds a custom Universal Developer Image for Red Hat OpenShift DevSpaces, based on the official UDI and extended for Apache Camel and Quarkus workspaces.

## What this image provides

- Base image: [`registry.redhat.io/devspaces/udi-rhel9:3.31`](https://catalog.redhat.com/software/containers/devspaces/udi-rhel9)
- [JBang](https://www.jbang.dev/) `0.144.0`
- [Gortex](https://github.com/zzet/gortex) `0.64.12` in `/home/tooling/.local/bin` (code-intelligence graph for Codex CLI / desktop app / VS Code extension + OpenCode/Cursor; `~/.codex/config.toml` covers CLI + desktop app)
- [`CamelJBang.java`](./CamelJBang.java) in `/home/tooling` (Camel JBang `4.22.2`, kamelets `4.22.2`)
- Default workspace JDK **Java 21** via `USE_JAVA21=true` (UDI entrypoint sets `JAVA_HOME=/home/user/.java/current`; UDI default without this is Java 17)
- Component `JAVA_TOOL_OPTIONS` with `-Djava.net.useSystemProxies=true` and `-Duser.home=/home/user` so every JVM (JBang, Camel, Maven) uses a writable home when the pod runs as userns uid 0 (JVM would otherwise pick `/root`)
- One Devfile `postStart` command (`install-camel-cli-and-k8s-plugin`) that installs the Camel CLI and Kubernetes plugin, then symlinks `camel` into `${HOME}/.local/bin` (already on the UDI `PATH`). postStart exports are not inherited by later terminals, so env and PATH fixes live on the component / symlink instead of `export` in the script
- Recommended VS Code extensions from [`.vscode/extensions.json`](./.vscode/extensions.json):
  - `redhat.vscode-quarkus`
  - `redhat.apache-camel-extension-pack`

The [`Containerfile`](./Containerfile) installs JBang and Gortex into `/home/tooling/.local/bin` (on `PATH`) and copies `CamelJBang.java` with `--chown=10001:0`. The build stays non-root (inherits UDI `USER 10001`), so `podman build` works inside restricted Dev Spaces pods without `capset` / `USER 0` failures. Dev Spaces sets `runAsNonRoot: true` on workspace containers without an explicit `runAsUser`, so kubelet uses the image `USER` — do not leave the image as `USER 0` or `init-persistent-home` fails with `CreateContainerConfigError`. Workspace env vars, resource limits, and Camel CLI setup live in [`devfile.yaml`](./devfile.yaml).

## Building the Image

Log in to `registry.redhat.io` if needed to pull the base UDI, then build and push to Quay.io (or your registry):

> **NOTE**: Use the appropriate image repository namespace according to your quay environment.

```
podman build -t quay.io/jnyilimbibi/devspaces-extended-udi:3.31 .
podman push quay.io/jnyilimbibi/devspaces-extended-udi:3.31
```

## Using the Image

To use this UDI in your own workspaces, set the `image` on the `tools` component of your **Devfile** (this matches [`devfile.yaml`](./devfile.yaml)):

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
        # Proxy + user.home for all JVMs (JBang/Camel/Maven). Nested-container
        # workspaces run as userns uid 0, so the JVM default user.home=/root
        # while HOME=/home/user; /root is not writable.
        # Reference: https://www.jbang.dev/documentation/guide/latest/configuration.html#proxy-configuration
        - name: JAVA_TOOL_OPTIONS
          value: "-Djava.net.useSystemProxies=true -Duser.home=/home/user"
        # UDI entrypoint selects the default JDK via env vars (first match wins):
        #   USE_JAVA8=true  -> Java 8
        #   USE_JAVA11=true -> Java 11
        #   USE_JAVA21=true -> Java 21
        #   (none set)      -> Java 17 (default)
        - name: USE_JAVA21
          value: "true"
      memoryRequest: 8Gi
      memoryLimit: 8Gi
      cpuLimit: 4000m
      cpuRequest: 100m
commands:
  - id: install-camel-cli-and-k8s-plugin
    exec:
      label: "Install Apache Camel JBang and Kubernetes plugin"
      component: tools
      workingDir: ${PROJECT_SOURCE}
      commandLine: |
        # Absolute path: the image ENV PATH includes /home/tooling/.local/bin,
        # but Dev Spaces / kubelet postStart exec may not inherit it.
        /home/tooling/.local/bin/jbang trust add -o https://github.com/apache
        /home/tooling/.local/bin/jbang app install --verbose --name=camel /home/tooling/CamelJBang.java
        mkdir -p "${HOME}/.local/bin"
        ln -sfn "${HOME}/.jbang/bin/camel" "${HOME}/.local/bin/camel"
        "${HOME}/.jbang/bin/camel" plugin add kubernetes
events:
  postStart:
    - install-camel-cli-and-k8s-plugin
```

When your workspace starts up, it will use the extended UDI image, Java 21, and the Camel CLI and Kubernetes plugin installed by the `postStart` command. After recreate, verify with:

```bash
echo "$JAVA_HOME" "$JAVA_TOOL_OPTIONS"
java -version
which camel && camel --version
```
