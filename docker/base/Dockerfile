
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    git \
    curl \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Install Node.js 22 and npm
RUN curl -fsSL https://deb.nodesource.com/setup_22.x -o /tmp/nodesource.sh \
    && bash /tmp/nodesource.sh \
    && apt-get update \
    && apt-get install -y nodejs \
    && npm install -g @openai/codex \
    && rm -rf /var/lib/apt/lists/* /tmp/nodesource.sh

# Create the workspace
WORKDIR /workspace

# Create a non-root user
# Create a non-root user matching the host workspace ownership
RUN groupadd --gid 1000 engineer \
    && useradd --uid 1000 --gid 1000 --create-home --shell /bin/bash engineer \
    && chown -R engineer:engineer /workspace

USER engineer

CMD ["sleep","infinity"]
