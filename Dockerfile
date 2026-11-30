# ML Environment Dockerfile - Python 3.14
FROM python:3.14-slim

# Prevent interactive prompts during apt-get
ENV DEBIAN_FRONTEND=noninteractive
ENV PYTHONUNBUFFERED=1

# Install system dependencies for OpenCV, ONNX, and compilation
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    curl \
    libgl1 \
    libglib2.0-0 \
    libgomp1 \
    && rm -rf /var/lib/apt/lists/*

# Install UV for high-speed deterministic package management
COPY --from=ghcr.io/astral-sh/uv:latest /uv /bin/uv

# Set workspace directory
WORKDIR /workspace

# Install ML requirements using uv / python3.14 from single source of truth
COPY requirements.txt /tmp/requirements.txt
RUN uv pip install --system -r /tmp/requirements.txt && rm -f /tmp/requirements.txt

CMD ["python3.14"]
