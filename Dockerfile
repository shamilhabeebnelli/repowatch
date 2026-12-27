FROM node:22-alpine

RUN apk add --no-cache git \
 && git clone https://github.com/shamilhabeebnelli/moss /opt/moss \
 && cd /opt/moss \
 && git checkout 46b3b420426b36b296798ec929c6d529e02f4d14

WORKDIR /app
COPY src ./src
COPY moss.manifest.moss ./

ENV STATE_PATH=/data/state.json
ENV NODE_ENV=production

CMD ["node", "/opt/moss/bin/moss.js", "/app/src/main.moss"]
