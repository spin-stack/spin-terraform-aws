# The OpenSSH the fresh install's smoke runs (hack/fresh-install.sh openssh): spin-stack/spin's
# hack/openssh/Dockerfile as it is, copied because that repository is private and a run here reads
# nothing of it. Ubuntu's source package of the version a workspace's image carries
# (versions.yaml's openssh-source), built on resolute, the release ubuntu-latest is, whose own
# archive has 10.2p1 and no ssh-mldsa44-ed25519 key, the only kind a workspace takes.
ARG UBUNTU_IMAGE
FROM ${UBUNTU_IMAGE} AS build

ARG OPENSSH_SOURCE_VERSION
ARG OPENSSH_SOURCE_SHA256
# versions url openssh-source: the .dsc, on Launchpad beside the tarballs it names.
ARG OPENSSH_SOURCE_URL
ENV DEBIAN_FRONTEND=noninteractive \
    DEB_BUILD_PROFILES="noudeb pkg.openssh.nognome nocheck" \
    DEB_BUILD_OPTIONS="nodoc noautodbgsym nocheck"

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

WORKDIR /build
RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates curl dpkg-dev && \
    dsc="openssh_${OPENSSH_SOURCE_VERSION}.dsc" && \
    curl -fsSL -o "${dsc}" "${OPENSSH_SOURCE_URL}" && \
    echo "${OPENSSH_SOURCE_SHA256}  ${dsc}" | sha256sum -c - && \
    for f in $(sed -n '/^Files:/,/^[^ ]/s/^ [0-9a-f]* [0-9]* //p' "${dsc}"); do \
        curl -fsSL -o "${f}" "${OPENSSH_SOURCE_URL%/*}/${f}"; \
    done && \
    dpkg-source -x "${dsc}" src && \
    apt-get build-dep -y --build-profiles="${DEB_BUILD_PROFILES// /,}" ./src

WORKDIR /build/src
RUN dpkg-buildpackage -b -uc -us -j"$(nproc)"

RUN mkdir /debs && \
    for p in openssh-client openssh-server openssh-sftp-server openssh-common; do \
        cp "/build/${p}_${OPENSSH_SOURCE_VERSION}_amd64.deb" /debs/; \
    done

FROM scratch AS debs
COPY --from=build /debs/ /
