FROM base-env:latest

USER root

RUN npm init -y \
    && npm install playwright \
    && npx playwright install --with-deps chromium \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /workspace/screenshots

USER engineer

CMD ["/bin/bash"]
