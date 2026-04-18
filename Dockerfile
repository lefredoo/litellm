# Base image for building
ARG LITELLM_BUILD_IMAGE=cgr.dev/chainguard/wolfi-base

# Runtime image
ARG LITELLM_RUNTIME_IMAGE=cgr.dev/chainguard/wolfi-base

# =========================
# BUILDER STAGE
# =========================
FROM $LITELLM_BUILD_IMAGE AS builder

WORKDIR /app
USER root

RUN apk add --no-cache bash gcc py3-pip python3 python3-dev openssl openssl-dev

RUN python -m pip install build

COPY . .

RUN sed -i 's/\r$//' docker/build_admin_ui.sh && chmod +x docker/build_admin_ui.sh && ./docker/build_admin_ui.sh

RUN rm -rf dist/* && python -m build

RUN pip install dist/*.whl

RUN pip wheel --no-cache-dir --wheel-dir=/wheels/ -r requirements.txt

RUN pip uninstall jwt -y || true
RUN pip uninstall PyJWT -y || true
RUN pip install PyJWT==2.12.0 --no-cache-dir


# =========================
# RUNTIME STAGE
# =========================
FROM $LITELLM_RUNTIME_IMAGE AS runtime

USER root

RUN apk add --no-cache \
    bash \
    openssl \
    tzdata \
    nodejs \
    npm \
    python3 \
    py3-pip \
    libsndfile \
    curl && \
    npm install -g npm@latest tar@7.5.11 glob@11.1.0 @isaacs/brace-expansion@5.0.1 minimatch@10.2.4 diff@8.0.3 && \
    npm cache clean --force

WORKDIR /app

COPY . .

COPY --from=builder /app/dist/*.whl .
COPY --from=builder /wheels/ /wheels/

RUN pip install *.whl /wheels/* --no-index --find-links=/wheels/ && \
    rm -f *.whl && rm -rf /wheels


# =========================
# CLOUD RUN FIX (IMPORTANT)
# =========================

# Cloud Run injecte PORT dynamiquement
ENV PORT=8080

EXPOSE 8080

# IMPORTANT: bind sur 0.0.0.0 + port dynamique
ENTRYPOINT ["sh", "-c"]

CMD ["litellm --host 0.0.0.0 --port $PORT"]


# =========================
# HARDENING / CLEANUP
# =========================

RUN find /usr/lib -type f -path "*/tornado/test/*" -delete || true
