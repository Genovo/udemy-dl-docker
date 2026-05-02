FROM python:3.12-slim-bookworm

# For Apple Silicon/Intel compatibility (multi-platform builds)
ARG TARGETPLATFORM
ENV DEBIAN_FRONTEND=noninteractive

# Install runtime deps
RUN apt-get update && apt-get install -y --no-install-recommends \
    ffmpeg \
    jq \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Set locale (avoids Unicode errors in subtitles)
RUN locale-gen en_US.UTF-8 && \
    update-locale LANG=en_US.UTF-8

WORKDIR /app

# Install udemy-dl
RUN pip install --no-cache-dir --upgrade udemy-dl

# Add a wrapper script (see below)
COPY wrapper.sh /usr/local/bin/wrapper
RUN chmod +x /usr/local/bin/wrapper

# Default entrypoint
CMD ["/usr/local/bin/wrapper"]