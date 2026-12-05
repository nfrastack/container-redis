# SPDX-FileCopyrightText: © 2026 Nfrastack <code@nfrastack.com>
#
# SPDX-License-Identifier: MIT

ARG BASE_IMAGE

FROM ${BASE_IMAGE}

LABEL \
        org.opencontainers.image.title="Redis" \
        org.opencontainers.image.description="In memory key value database" \
        org.opencontainers.image.url="https://hub.docker.com/r/nfrastack/redis" \
        org.opencontainers.image.documentation="https://github.com/nfrastack/container-redis/blob/main/README.md" \
        org.opencontainers.image.source="https://github.com/nfrastack/container-redis.git" \
        org.opencontainers.image.authors="Nfrastack <code@nfrastack.com>" \
        org.opencontainers.image.vendor="Nfrastack <https://www.nfrastack.com>" \
        org.opencontainers.image.licenses="MIT"

ARG \
    REDIS_VERSION="8.12.2" \
    REDIS_REPO_URL="https://github.com/redis/redis" \
    GIT_SHA

COPY CHANGELOG.md /usr/src/container/CHANGELOG.md
COPY LICENSE /usr/src/container/LICENSE
COPY README.md /usr/src/container/README.md

ENV \
    IMAGE_NAME="nfrastack/redis" \
    IMAGE_REPO_URL="https://github.com/nfrastack/container-redis/"

RUN echo "" && \
    set -a && \
    eval "$(nfx info)" && \
    BUILD_ENV=" \
                container/CONTAINER_ENABLE_SCHEDULING=TRUE \
                container/CONTAINER_ENABLE_LOGROTATE=TRUE \
            " && \
    nfx build log image && \
    REDIS_BUILD_DEPS_ALPINE=" \
                                coreutils \
                                curl \
                                g++ \
                                gcc \
                                linux-headers \
                                make \
                                musl-dev \
                                openssl-dev \
                                tar \
                                wget \
                            " \
                            && \
    \
    REDIS_MODULE_BUILD_DEPS_ALPINE=" \
                                		autoconf \
                                		automake \
                                		bash \
                                		bsd-compat-headers \
                                		build-base \
                                 		clang21 \
                                 		clang21-static \
                                 		clang21-libclang \
                                 		cmake \
                                 		curl \
                                 		g++ \
                                 		git \
                                 		lld21 \
                                 		libffi-dev \
                                 		libgcc \
                                 		libtool \
                                 		llvm21-dev \
                                		ncurses-dev \
                                		openssh \
                                		openssl  \
                                		py-virtualenv \
                                		py3-cryptography \
                                		py3-pip \
                                		py3-virtualenv \
                                		python3 \
                                		python3-dev \
                                		rsync \
                                		tar \
                                		unzip \
                                		which \
                                		xsimd \
                                		xz \
                                    " && \
    \
    REDIS_RUN_DEPS_ALPINE=" \
                            libcrypto3 \
                            libgcc \
                            libssl3 \
                            libstdc++ \
                          " \
                          && \
    \
    nfx user add --uid 6379 --gid 6379 --group redis --home /dev/null --shell /sbin/nologin redis && \
    nfx package update && \
    nfx package upgrade && \
    nfx package install \
                        REDIS_BUILD_DEPS \
                        REDIS_MODULE_BUILD_DEPS \
                        REDIS_RUN_DEPS \
                        && \
    \
    PIP_BREAK_SYSTEM_PACKAGES=1 pip install \
                                            -q \
                                                addict \
                                                jinja2 \
                                                ramp-packer \
                                                toml \
                                                && \
	nfx build repo clone "${REDIS_REPO_URL}" "${REDIS_VERSION}" /usr/src/redis && \
	cd /usr/src/redis && \
	PIP_BREAK_SYSTEM_PACKAGES=1 pip install -q --upgrade setuptools && PIP_BREAK_SYSTEM_PACKAGES=1 pip install -q --upgrade pip && PIP_BREAK_SYSTEM_PACKAGES=1 pip install -q addict toml jinja2 ramp-packer && \
	\
	grep -E '^ *createBoolConfig[(]"protected-mode",.*, *1 *,.*[)],$' src/config.c && \
	sed -ri 's!^( *createBoolConfig[(]"protected-mode",.*, *)1( *,.*[)],)$!\10\2!' src/config.c && \
	grep -E '^ *createBoolConfig[(]"protected-mode",.*, *0 *,.*[)],$' src/config.c && \
	\
	\
    BUILD_TLS=yes \
            BUILD_WITH_MODULES=no \
            INSTALL_RUST_TOOLCHAIN=no \
            DISABLE_WERRORS=yes \
	        PATH="/usr/lib/llvm21/bin:$PATH" \
            RUST_DYN_CRT=1 \
            && \
    \
    mkdir -p /usr/src/redis/src/cachedObjs && \
    ( cd /usr/src/redis/src && sh mkreleasehdr.sh ) && \
    ( make -j$(grep -c ^processor /proc/cpuinfo) MALLOC=libc redis-server redis-cli redis-benchmark || \
      make -j1 MALLOC=libc redis-server redis-cli redis-benchmark ) || exit 1; \
    ( cd /usr/src/redis && cp -f src/redis-server src/redis-cli src/redis-benchmark /usr/local/bin/ ) && \
    ln -sf redis-server /usr/local/bin/redis-check-rdb && \
    ln -sf redis-server /usr/local/bin/redis-check-aof && \
    ln -sf redis-server /usr/local/bin/redis-sentinel && \
    ls /usr/local/bin/redis-server >/dev/null || (echo "redis install failed: binaries missing" >&2; exit 1); \
    strip /usr/local/bin/redis-server /usr/local/bin/redis-cli /usr/local/bin/redis-benchmark && \
    if [ "${REDIS_BUILD_MODULES:-no}" = "yes" ] && [ -f /usr/src/redis/modules/modules.yaml ]; then \
        for _mod in /usr/src/redis/modules/*/; do \
            if [ -d "${_mod}src" ]; then \
                make -C "${_mod}" -f /usr/src/redis/modules/common.mk install || exit 1; \
            fi; \
        done; \
    fi && \
    mkdir -p /data && \
    make -C /usr/src/redis/modules clean_environment INSTALL_RUST_TOOLCHAIN=no || true; \
    if [ -x /usr/local/lib/rustlib/uninstall.sh ]; then /usr/local/lib/rustlib/uninstall.sh; fi; \
    rm -rf \
           /root/.cargo \
           /tmp/cargo* \
           /usr/src/redis/modules/rust-* \
           && \
    make -C /usr/src/redis distclean && \
    nfx file create-folder --owner redis:redis /data && \
    nfx build log add "Redis" "${REDIS_VERSION}" "${REDIS_REPO_URL}" && \
    nfx package install \
                        REDIS_RUN_DEPS \
                        && \
    nfx package remove \
                        REDIS_BUILD_DEPS \
                        REDIS_MODULE_BUILD_DEPS \
                        && \
    nfx package cleanup && \
    ls /usr/local/bin/redis-server && \
    nfx build sbom snapshot

EXPOSE 6379

COPY rootfs /
