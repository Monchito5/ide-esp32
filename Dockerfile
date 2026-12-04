# Imagen portable multi-etapa para IDE ESP32 (Frontend Web + Backend FastAPI)
FROM ghcr.io/cirruslabs/flutter:stable AS frontend_builder

WORKDIR /workspace
COPY apps/ ./apps/
COPY core/frontend/ ./core/frontend/
COPY modules/ ./modules/
COPY shared/ ./shared/

WORKDIR /workspace/apps/ide
RUN flutter pub get && flutter build web --release

FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    API_HOST=0.0.0.0 \
    API_PORT=8765 \
    IDE_RELOAD=0 \
    IDE_STATIC_DIR=/app/dist/web

WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    usbutils \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt ./requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

COPY core/backend/ ./core/backend/
COPY modules/ ./modules/
COPY shared/ ./shared/
COPY sql/ ./sql/
COPY --from=frontend_builder /workspace/apps/ide/build/web ./dist/web

RUN for pkg in /app/core/backend /app/modules/*/backend; do \
        if [ -f "$pkg/pyproject.toml" ] || [ -f "$pkg/setup.py" ]; then \
            pip install --no-cache-dir --no-deps -e "$pkg"; \
        fi; \
    done && mkdir -p /app/datos

EXPOSE 8765

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8765/api/v1/salud || exit 1

WORKDIR /app/core/backend
CMD ["python", "-m", "ide_core.main"]
